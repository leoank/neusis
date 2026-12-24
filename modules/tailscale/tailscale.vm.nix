# T3: the agnostic tailscale module on NixOS. No tailnet is reachable from
# the VM, so the test checks the daemon runs, the autoconnect unit
# exists with the right shape and really executes our profile script, a login
# that can never finish here leaves the boot alone, and
# `neusis ts` lists and runs the profiles.
{ self, ... }:
{
  perSystem =
    {
      pkgs,
      lib,
      vmTest,
      ...
    }:
    {
      checks = lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
        vm-tailscale = vmTest {
          name = "vm-tailscale";

          nodes.machine = {
            imports = [ self.nixosModules.tailscale ];
            neusis.tailscale = {
              enable = true;
              defaultProfile = "lab";
              profiles.lab = {
                hostName = "fixture";
                extraUpFlags = [ "--ssh" ];
              };
              profiles.other = { };
            };
          };

          testScript = ''
            with subtest("a login that never ends does not hold up the boot"):
                machine.wait_for_unit("multi-user.target", timeout=120)
                machine.wait_for_unit("tailscaled.service")
                state = machine.succeed("systemctl show -p SubState neusis-tailscale-autoconnect")
                assert "running" in state, state

            with subtest("daemon answers the CLI"):
                machine.wait_until_succeeds("tailscale status --json 2>&1 | grep -Eq 'BackendState|Logged out|NeedsLogin'")

            with subtest("autoconnect unit has the documented shape"):
                unit = machine.succeed("systemctl cat neusis-tailscale-autoconnect.service")
                assert "Type=exec" in unit, unit
                assert "RemainAfterExit=true" in unit, unit
                assert "neusis-ts-lab" in unit, "ExecStart should run the default profile's script"
                assert "tailscaled.service" in unit, "must be ordered after tailscaled"

            with subtest("autoconnect actually ran the profile script"):
                machine.wait_until_succeeds(
                    "journalctl -u neusis-tailscale-autoconnect | grep -q 'creating/authenticating profile: lab'"
                )

            with subtest("neusis ts lists the profiles, and switches to one of them only"):
                machine.succeed("command -v tailscale")
                assert "neusis ts " in machine.succeed("neusis")
                assert "neusis ts switch <lab|other>" in machine.succeed("neusis ts --help")
                for wrong in ["", "nowhere", "../ts/lab", "lab --help"]:
                    machine.fail(f"neusis ts switch {wrong}")
                for name in ["lab", "other"]:
                    out = machine.execute(f"timeout 20 neusis ts switch {name} 2>&1")[1]
                    assert f"profile: {name}" in out, out
                assert "not installed here" in machine.fail("neusis ts routes lab router 2>&1")
          '';
        };
      };
    };
}
