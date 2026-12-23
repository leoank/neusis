# T3: the flake's own packages run inside a NixOS VM — the neusis CLI,
# gclb, and kalam (neovim headless with every plugin loaded).
{ self, ... }:
{
  perSystem =
    {
      pkgs,
      lib,
      vmTest,
      ...
    }:
    let
      p = self.packages.${pkgs.stdenv.hostPlatform.system};
    in
    {
      checks = lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
        vm-packages = vmTest {
          name = "vm-packages";

          nodes.machine = {
            environment.systemPackages = [
              p.neusis
              p.neusis-machine
              p.gclb
              p.kalam
            ];
          };

          testScript = ''
            machine.wait_for_unit("multi-user.target")

            with subtest("neusis CLI"):
                listing = machine.succeed("neusis")
                for group in ["neusis repo", "neusis machine"]:
                    assert group in listing, listing
                assert "init" in machine.succeed("neusis repo --help")
                assert "bootstrap" in machine.succeed("neusis machine --help")
                assert "no command" in machine.fail("neusis nothing 2>&1")

            with subtest("gclb is installed and runs"):
                machine.succeed("gclb --help")

            with subtest("kalam starts headless with its plugins"):
                out = machine.succeed("HOME=/root nvim --headless '+lua print(\"kalam-ok\")' +qa 2>&1")
                assert "kalam-ok" in out, out
                assert "Error" not in out, out
          '';
        };
      };
    };
}
