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

    # What `neusis update promote` moves, over every lab, by `<lab>/<group>`: each deploy group's
    # branch, what it trails and its members. `waitsFor` is what CI must have built before the
    # group moves: its own machines and those of the groups that trail it, which later move to a
    # commit because it did. A lab with `ci = false` waits for the shared tests alone.
    promotionPlan =
      let
        kindOf = m: if lib.hasSuffix "darwin" m.system then "darwin" else "nixos";
        ofLab =
          lab:
          let
            groups = labs.deployGroups lab;
            leads =
              name: other:
              let
                inherit (groups.${other}) after;
              in
              other == name || (after != null && leads name after);
          in
          lib.mapAttrs' (
            name: g:
            lib.nameValuePair "${lab}/${name}" {
              inherit lab;
              inherit (g) branch soakHours;
              after = if g.after == null then null else "${lab}/${g.after}";
              members = map (m: {
                host = m.name;
                kind = kindOf m;
              }) g.machines;
              waitsFor = lib.concatMap (
                other: map (m: m.name) (lib.subtractLists groups.${other}.notInCi groups.${other}.machines)
              ) (lib.filter (leads name) (lib.attrNames groups));
            }
          ) groups;
        plan = lib.foldl' (a: b: a // b) { } (map ofLab (lib.attrNames cfg.labs));
        shared = lib.filterAttrs (_: gs: lib.length gs > 1) (
          lib.groupBy (g: plan.${g}.branch) (lib.attrNames plan)
        );
      in
      if shared == { } then
        plan
      else
        throw "neusis: deploy groups share a branch, so one would move the other's machines: ${
          lib.concatStringsSep "; " (
            lib.mapAttrsToList (b: gs: "${b}: ${lib.concatStringsSep ", " gs}") shared
          )
        }";

    # What is wrong with the labs, as messages: checked before anything is built from them.
    problems = lib.concatLists (
      lib.mapAttrsToList (
        name: l:
        map (p: "lab `${name}`: ${p}") (
          self.neusis.lib.autoUpdate.checkGroups (labs.deployGroups name)
          ++ map (o: "`builds.from` names `${o}`, which is no lab") (
            lib.filter (o: !(cfg.labs ? ${o})) l.builds.from
          )
          ++ self.neusis.lib.access.problems name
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
