# Who may do what where: `flake.neusis.lib.access`, over each lab's `access` (ADR-0042).
#
# The model is Cedar's. A principal is a user, an action a permission, a resource a machine in a
# lab. A binding permits the users it names the permissions of a role, on machines or the whole
# lab; a forbid wins over every binding; nothing is permitted otherwise. Nothing goes in here
# that Cedar cannot express: `cedar` exports the same model, and a check compares the two
# (access-cedar.test.nix).
{ ... }:
{ self, lib, ... }:
let
  cfg = self.neusis;
  access = self.neusis.lib.access;
  accessOf = lab: cfg.labs.${lab}.access;

  covers = statement: machine: statement.machines == "*" || lib.elem machine statement.machines;
in
{
  flake.neusis.lib.access = {
    # Why a user may or may not do something on a machine: the bindings that permit it and the
    # forbids that take it away. Allowed: some of the first and none of the second.
    explain =
      user: permission: machine:
      let
        a = accessOf (self.neusis.lib.labs.machine machine).lab;
        permits = lib.filter (
          b: lib.elem user b.users && covers b machine && lib.elem permission a.roles.${b.role}
        ) a.bindings;
        forbids = lib.filter (
          f: lib.elem user f.users && covers f machine && f.permission == permission
        ) a.forbids;
      in
      {
        allowed = permits != [ ] && forbids == [ ];
        inherit permits forbids;
      };

    decide =
      user: permission: machine:
      (access.explain user permission machine).allowed;

    # The permissions of a lab: every one a role has.
    permissionsOf = lab: lib.unique (lib.concatLists (lib.attrValues (accessOf lab).roles));

    # The accounts of a machine: the users some binding names there, even when a forbid takes
    # everything away (an account kept, with its data, but closed), each with what it may do.
    accountsOn =
      machine:
      let
        lab = (self.neusis.lib.labs.machine machine).lab;
        named = lib.unique (
          lib.concatMap (b: b.users) (lib.filter (b: covers b machine) (accessOf lab).bindings)
        );
      in
      map (name: {
        inherit name;
        user = cfg.users.${name};
        permissions = lib.filter (p: access.decide name p machine) (access.permissionsOf lab);
      }) named;

    # { <machine> = { <user> = [ <permission> … ]; }; } over every machine of every lab.
    matrix = lib.mapAttrs (
      machine: _:
      lib.listToAttrs (map (a: lib.nameValuePair a.name a.permissions) (access.accountsOn machine))
    ) cfg.machines;

    # Everything `neusis access` shows, as data: every user of the fleet on every machine, whether
    # there is an account, and `explain` for each permission of the lab. On a machine of which only
    # the homes are managed (`manage`), the system decides for itself, and on nix-darwin only keys and
    # `nix-trusted` have an effect (accounts.nix).
    report.machines = lib.mapAttrs (machine: m: {
      inherit (m) lab manage system;
      users = lib.mapAttrs (user: _: {
        account = lib.any (a: a.name == user) (access.accountsOn machine);
        permissions = lib.genAttrs (access.permissionsOf m.lab) (
          p:
          let
            why = access.explain user p machine;
          in
          {
            inherit (why) allowed;
            permits = map (b: { inherit (b) role machines; }) why.permits;
            forbids = map (f: { inherit (f) machines; }) why.forbids;
          }
        );
      }) cfg.users;
    }) cfg.machines;

    # What is wrong with a lab's access, as messages.
    problems =
      lab:
      let
        a = accessOf lab;
        machines = lib.attrNames cfg.labs.${lab}.machines;
        statement =
          what: s:
          map (u: "${what} names the user `${u}`, who is not in flake.neusis.users") (
            lib.filter (u: !(cfg.users ? ${u})) s.users
          )
          ++ map (m: "${what} names the machine `${m}`, which the lab does not have") (
            lib.optionals (s.machines != "*") (lib.subtractLists machines s.machines)
          );
        # Two users with one username are one account, where a forbid on one would mean nothing.
        sharedAccounts =
          machine:
          let
            named = lib.unique (lib.concatMap (b: b.users) (lib.filter (b: covers b machine) a.bindings));
            byAccount = lib.groupBy (u: cfg.users.${u}.username) (lib.filter (u: cfg.users ? ${u}) named);
          in
          lib.mapAttrsToList (
            account: users:
            "the users ${
              lib.concatMapStringsSep " and " (u: "`${u}`") users
            } are one account, `${account}`, on `${machine}`"
          ) (lib.filterAttrs (_: users: lib.length users > 1) byAccount);
      in
      lib.concatMap sharedAccounts machines
      ++ lib.concatMap (
        b:
        statement "a binding" b
        ++ lib.optional (
          !(a.roles ? ${b.role})
        ) "a binding names the role `${b.role}`, which the lab does not have"
      ) a.bindings
      ++ lib.concatMap (
        f:
        statement "a forbid" f
        ++ lib.optional (
          !(lib.elem f.permission (access.permissionsOf lab))
        ) "a forbid names the permission `${f.permission}`, which no role of the lab has"
      ) a.forbids;

    # The same model for the `cedar` CLI: `policies` and `schema` as Cedar text, `entities` as
    # its JSON.
    cedar =
      let
        q = s: "\"${s}\"";
        list = f: xs: "[${lib.concatMapStringsSep ", " f xs}]";
        uid = type: id: { inherit type id; };
        entity = type: parents: id: {
          uid = uid type id;
          attrs = { };
          inherit parents;
        };
        # one policy per user and machine named: Cedar's scope takes one resource or its parent
        policies =
          effect: lab: action: s:
          lib.concatMapStrings (
            u:
            lib.concatMapStrings (
              resource: "${effect} (principal == User::${q u}, action ${action}, resource ${resource});\n"
            ) (if s.machines == "*" then [ "in Lab::${q lab}" ] else map (m: "== Machine::${q m}") s.machines)
          ) s.users;
        labs = lib.attrNames cfg.labs;
        actions = lib.unique (lib.concatMap access.permissionsOf labs);
      in
      {
        policies = lib.concatMapStrings (
          lab:
          let
            a = accessOf lab;
          in
          lib.concatMapStrings (
            b: policies "permit" lab "in ${list (p: "Action::${q p}") a.roles.${b.role}}" b
          ) a.bindings
          + lib.concatMapStrings (f: policies "forbid" lab "== Action::${q f.permission}" f) a.forbids
        ) labs;
        entities =
          map (entity "User" [ ]) (lib.attrNames cfg.users)
          ++ map (entity "Lab" [ ]) labs
          ++ map (m: entity "Machine" [ (uid "Lab" m.lab) ] m.name) (lib.attrValues cfg.machines);
        schema = ''
          entity User;
          entity Lab;
          entity Machine in [Lab];
          action ${
            lib.concatMapStringsSep ", " q actions
          } appliesTo { principal: [User], resource: [Machine] };
        '';
      };
  };
}
