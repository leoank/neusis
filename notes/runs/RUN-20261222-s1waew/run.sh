#!/usr/bin/env bash
# RUN-20261222-s1waew: what today's roles grant on the real machines, and what two roles for
# one user on one machine give. Eval only.
# Run from the repo root: nix develop -c notes/runs/RUN-20261222-s1waew/run.sh
set -euo pipefail
root=$(git rev-parse --show-toplevel)
out=${YAJNA_RUN_DIR:-$(cd "$(dirname "$0")" && pwd)}
pre="let f = builtins.getFlake \"git+file://$root\"; lib = f.inputs.nixpkgs.lib; t = f.neusis.lib.tests; in"
{
for h in ghost001 curiosity; do
  echo "== $h (NixOS)"
  nix eval --impure --json --expr "$pre
    let c = f.nixosConfigurations.$h.config; want = c.users.users.ank.extraGroups; have = builtins.attrNames c.users.groups; in {
      roleGroups = want;
      declaredOnMachine = lib.intersectLists want have;
      notDeclared = lib.subtractLists have want;
    }" | python3 -m json.tool --compact
done
echo "== rogue (darwin)"
nix eval --impure --json --expr "$pre
  let c = f.darwinConfigurations.rogue.config; u = c.users.users.ank; in {
    home = u.home; description = u.description;
    managedByNixDarwin = builtins.elem \"ank\" c.users.knownUsers;
    knownUsers = c.users.knownUsers;
    groupsNamingAnk = lib.attrNames (lib.filterAttrs (_: g: builtins.elem \"ank\" (g.members or [ ])) c.users.groups);
    trustedUsers = c.nix.settings.trusted-users;
  }" | python3 -m json.tool --compact
echo "== one user with two roles on the fixture machine"
two() { # registry keys, attribute of the account to show
  nix eval --impure --json --expr "$pre
    let
      u = { username = \"alice\"; fullName = \"Alice\"; shell = \"bash\"; sshKeys = [ ]; machineToBundlesMap = { }; };
      reg = role: { admins = [ ]; regulars = [ ]; guests = [ ]; locked = [ ]; } // { \${role} = [ u ]; };
      a = (t.evalNixos { modules = [ t.fixtures.loginServices ] ++ f.neusis.lib.neusisOS.mkNeusisOSModules {
        machineName = \"box\"; userModule = { };
        userRegistries = map reg [ \"$1\" \"$2\" ];
        initialHashedPassword = f.outPath + \"/modules/tests/_fixtures/placeholder.age\";
      }; }).users.users.alice;
    in $3" 2>&1 | grep -v "^warning" | grep -E "^\[|^\"|^\{|error:" | tail -1 | cut -c1-300
}
printf 'admin + guest   extraGroups     '; two admins guests 'lib.unique a.extraGroups'
printf 'admin + locked  extraGroups     '; two admins locked 'lib.unique a.extraGroups'
printf 'admin + locked  hashedPassword  '; two admins locked 'a.hashedPassword'
printf 'admin + locked  shell           '; two admins locked 'toString a.shell'
} 2>&1 | grep -v "^warning: Git tree" | tee "$out/result.txt"
