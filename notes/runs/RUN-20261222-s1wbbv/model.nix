# A sample access model in Cedar's terms, as Nix data: users (principals), actions, machines
# (resources) in labs, roles as sets of actions, bindings as permits, a closed account as a
# forbid. `decide` resolves it in pure Nix; the rest exports it for the cedar CLI.
{ lib }:
let
  labs = {
    anklab = [ "ghost001" "rogue" ];
    cslab = [ "oppy" ];
  };
  users = [ "ank" "amunoz" "shsingh" "ngogober" ];
  actions = [ "login" "sudo" "containers" "virt" "data" ];
  roles = {
    admin = actions;
    member = [ "login" "containers" "data" ];
    guest = [ "login" ];
  };
  # who has which role, on a lab or on one machine
  bindings = [
    { user = "ank"; role = "admin"; lab = "anklab"; }
    { user = "ank"; role = "admin"; lab = "cslab"; }
    { user = "amunoz"; role = "member"; machine = "oppy"; }
    { user = "shsingh"; role = "guest"; lab = "cslab"; }
    { user = "shsingh"; role = "member"; machine = "ghost001"; }
    { user = "ngogober"; role = "member"; lab = "cslab"; }
  ];
  # an account that is kept but closed: a forbid wins over every permit
  forbids = [ { user = "ngogober"; action = "login"; } ];

  machines = lib.concatLists (lib.attrValues labs);
  labOf = m: lib.head (lib.attrNames (lib.filterAttrs (_: ms: lib.elem m ms) labs));
  inScope = b: m: (b ? machine && b.machine == m) || (b ? lab && b.lab == labOf m);

  # The resolver: permitted by some binding, and forbidden by none.
  decide =
    user: action: machine:
    lib.any (b: b.user == user && lib.elem action roles.${b.role} && inScope b machine) bindings
    && !(lib.any (f: f.user == user && f.action == action) forbids);

  q = s: "\"${s}\"";
  uid = type: id: { inherit type id; };
in
{
  matrix = lib.concatMap (
    user:
    lib.concatMap (
      action: map (machine: { inherit user action machine; allow = decide user action machine; }) machines
    ) actions
  ) users;

  policies =
    lib.concatMapStrings (
      b:
      "permit (principal == User::${q b.user}, action in [${
        lib.concatMapStringsSep ", " (a: "Action::${q a}") roles.${b.role}
      }], resource ${if b ? machine then "== Machine::${q b.machine}" else "in Lab::${q b.lab}"});\n"
    ) bindings
    + lib.concatMapStrings (
      f: "forbid (principal == User::${q f.user}, action == Action::${q f.action}, resource);\n"
    ) forbids;

  entities =
    map (u: { uid = uid "User" u; attrs = { }; parents = [ ]; }) users
    ++ map (l: { uid = uid "Lab" l; attrs = { }; parents = [ ]; }) (lib.attrNames labs)
    ++ map (m: { uid = uid "Machine" m; attrs = { }; parents = [ (uid "Lab" (labOf m)) ]; }) machines;

  schema = ''
    entity User;
    entity Lab;
    entity Machine in [Lab];
    action ${lib.concatStringsSep ", " actions} appliesTo { principal: [User], resource: [Machine] };
  '';
}
