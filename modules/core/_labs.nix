# Queries: data from `flake.neusis`, the first layer of the lib (ADR-0043). Nothing here
# evaluates a machine.
{ ... }:
{ self, lib, ... }:
let
  cfg = self.neusis;
  labs = self.neusis.lib.labs;
in
{
  flake.neusis.lib.labs = {
    # One machine's entry, with its `name` and `lab`.
    machine = name: cfg.machines.${name} or (throw "neusis: there is no machine `${name}` in any lab");

    # The lab as its machines see it: its entry, its name and the builders they may use.
    lab =
      name:
      cfg.labs.${name}
      // {
        inherit name;
        builders = labs.builders name;
      };

    # The builders of the labs in `builds.from`, in the order a client lists them.
    builders =
      lab:
      map
        (m: {
          inherit (m.builder)
            hostName
            sshUser
            systems
            maxJobs
            speedFactor
            supportedFeatures
            mandatoryFeatures
            clients
            ;
          inherit (m) hostPubkey name;
        })
        (
          lib.sortOn (m: m.builder.order) (
            lib.filter (m: m.builder != null && lib.elem m.lab cfg.labs.${lab}.builds.from) (
              lib.attrValues cfg.machines
            )
          )
        );

    # A lab's users with a role, or with any (`null`), as entries of `flake.neusis.users`.
    users =
      lab: role:
      let
        by = cfg.labs.${lab}.users;
        names =
          if role != null then
            by.${role}
          else
            lib.concatMap (r: by.${r}) [
              "admins"
              "regulars"
              "guests"
              "locked"
            ];
      in
      map (
        n:
        cfg.users.${n}
          or (throw "neusis: lab `${lab}` gives access to `${n}`, who is not in flake.neusis.users")
      ) names;

    # A lab's deploy groups with the machines that follow each: `machines`, and of those the
    # ones CI leaves out, `notInCi`.
    deployGroups =
      lab:
      lib.mapAttrs (
        group: g:
        let
          members = lib.filter (m: m.lab == lab && m.deployGroup == group) (lib.attrValues cfg.machines);
        in
        g
        // {
          machines = members;
          notInCi = lib.filter (m: !(g.ci && m.ci)) members;
        }
      ) cfg.labs.${lab}.deployGroups;

    # Whether CI builds a machine and what is on it.
    inCi =
      m: m.ci && (m.deployGroup == null || (cfg.labs.${m.lab}.deployGroups.${m.deployGroup}.ci or true));

    # What CI builds before the deploy groups may move (`lib.autoUpdate.ciMatrix`), over every
    # lab. `checks` is the flake's `checks` output; only its names are read.
    ciMatrix =
      checks:
      lib.concatMap (
        lab:
        self.neusis.lib.autoUpdate.ciMatrix {
          groups = labs.deployGroups lab;
          inherit checks;
        }
      ) (lib.attrNames cfg.labs);

    # What `neusis-promote` moves, over every lab: each deploy group's branch, what it trails and
    # its members. It knows a group by its bare name, so two labs may not share one yet.
    promotionPlan =
      let
        kindOf = m: if lib.hasSuffix "darwin" m.system then "darwin" else "nixos";
        groups = lib.concatMap (
          lab:
          lib.mapAttrsToList (
            name: g:
            lib.nameValuePair name {
              inherit (g) branch after soakHours;
              members = map (m: {
                host = m.name;
                kind = kindOf m;
              }) g.machines;
            }
          ) (labs.deployGroups lab)
        ) (lib.attrNames cfg.labs);
        names = map (g: g.name) groups;
      in
      if lib.allUnique names then
        lib.listToAttrs groups
      else
        throw "neusis: two labs have a deploy group of the same name, which neusis-promote cannot tell apart";

    # What is wrong with the labs, as messages: checked before anything is built from them.
    problems = lib.concatLists (
      lib.mapAttrsToList (
        name: l:
        map (p: "lab `${name}`: ${p}") (
          self.neusis.lib.autoUpdate.checkGroups (labs.deployGroups name)
          ++ map (o: "`builds.from` names `${o}`, which is no lab") (
            lib.filter (o: !(cfg.labs ? ${o})) l.builds.from
          )
          ++ map (u: "`users` names `${u}`, who is not in flake.neusis.users") (
            lib.filter (u: !(cfg.users ? ${u})) (lib.concatLists (lib.attrValues l.users))
          )
          ++ lib.concatLists (
            lib.mapAttrsToList (
              host: m:
              lib.optional (
                m.deployGroup != null && !(l.deployGroups ? ${m.deployGroup})
              ) "machine `${host}` follows the deploy group `${m.deployGroup}`, which the lab does not have"
            ) l.machines
          )
          ++ lib.optional (
            lib.count (t: t.default) (lib.attrValues l.tailnets) > 1
          ) "more than one tailnet is the default"
        )
      ) cfg.labs
    );
  };
}
