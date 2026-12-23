# T2: the access model stays inside what Cedar can express, so that a later phase can move to
# Cedar policies without changing what the model means (ADR-0042). The fixtures' labs and this
# flake's own are exported as Cedar policies, entities and schema; `cedar validate` accepts
# them, and `cedar authorize` agrees with the Nix resolver on every user, permission and machine.
{ self, ... }:
{
  perSystem =
    { pkgs, lib, ... }:
    let
      caseOf =
        flake:
        let
          access = flake.neusis.lib.access;
        in
        access.cedar
        // {
          matrix = lib.concatMap (
            user:
            lib.concatMap (
              permission:
              map (machine: {
                inherit user permission machine;
                allow = access.decide user permission machine;
              }) (lib.attrNames flake.neusis.machines)
            ) (lib.unique (lib.concatMap access.permissionsOf (lib.attrNames flake.neusis.labs)))
          ) (lib.attrNames flake.neusis.users);
        };
      cases = {
        fixtures = caseOf self.neusis.lib.tests.fixtures.accessFleet;
      }
      // lib.optionalAttrs (self.neusis.labs != { }) { this-flake = caseOf self; };
    in
    {
      checks.run-access-cedar =
        pkgs.runCommand "run-access-cedar"
          {
            nativeBuildInputs = [
              pkgs.cedar
              pkgs.python3
            ];
            cases = builtins.toJSON cases;
            passAsFile = [ "cases" ];
          }
          ''
            python3 ${pkgs.writeText "access-cedar.py" ''
              import json, subprocess, sys

              failed = False
              for name, c in json.load(open(sys.argv[1])).items():
                  for file, text in (("policies", c["policies"]), ("schema", c["schema"]), ("entities", json.dumps(c["entities"]))):
                      open(file, "w").write(text)
                  subprocess.run(["cedar", "validate", "--schema", "schema", "--policies", "policies"], check=True)
                  allowed = wrong = 0
                  for row in c["matrix"]:
                      p = subprocess.run(
                          ["cedar", "authorize", "-p", "policies", "--entities", "entities", "-s", "schema",
                           "-l", f'User::"{row["user"]}"', "-a", f'Action::"{row["permission"]}"',
                           "-r", f'Machine::"{row["machine"]}"'],
                          capture_output=True, text=True)
                      word = (p.stdout.split() or ["ERROR " + p.stderr])[0]
                      allowed += row["allow"]
                      if word != ("ALLOW" if row["allow"] else "DENY"):
                          wrong += 1
                          print(f"{name}: {row}, cedar says {word}")
                  print(f"{name}: {len(c['matrix'])} decisions, {allowed} allowed, {wrong} disagree")
                  failed |= wrong > 0 or not c["matrix"]
              sys.exit(failed)
            ''} "$casesPath" | tee "$out"
          '';
    };
}
