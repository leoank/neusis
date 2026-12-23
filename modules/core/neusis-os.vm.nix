# T3: the fixture NixOS machine, booted as a VM from exactly the module
# list the builders assemble (`lib.modules.system`). Proves the whole
# chain works at runtime: accounts and groups per role, the agenix-seeded
# initial password, home-manager activation from `homes`.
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
      t = self.neusis.lib.tests;
      f = t.fixtures;
      fleet = t.eval.fleet {
        inherit (f) users;
        labs.lab = f.vmLab;
      };
    in
    {
      checks = lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
        vm-neusis-os = vmTest {
          name = "vm-neusis-os";

          # the platform comes from the test framework
          nodes.fixture.imports = fleet.neusis.lib.modules.system fleet.neusis.machines.fixture;

          testScript = ''
            fixture.wait_for_unit("multi-user.target")

            with subtest("accounts follow the lab's access"):
                fixture.succeed("getent passwd alice | grep -q '/home/alice:.*/zsh$'")
                fixture.succeed("getent passwd bob | grep -q '/home/bob:.*/bash$'")
                assert "wheel" in fixture.succeed("id -nG alice").split(), "alice (admin) should be in wheel"
                assert "wheel" not in fixture.succeed("id -nG bob").split(), "bob (regular) must not be in wheel"
                # (role groups like docker/libvirtd only apply where those groups exist)

            with subtest("agenix decrypts the initial password and seeds every login account"):
                secret = fixture.succeed("cat /run/agenix/commonInitialHashedPassword").strip()
                assert secret.startswith("$6$"), f"unexpected hash: {secret!r}"
                for user in ["alice", "bob"]:
                    shadow = fixture.succeed(f"getent shadow {user}").split(":")[1]
                    assert shadow == secret, f"{user}'s shadow entry is not the seeded hash"

            with subtest("an account without login lets nobody in, not even one that existed before"):
                fixture.succeed("ssh-keygen -q -t ed25519 -N ''' -f /root/key")
                for user in ["bob", "carol"]:
                    fixture.succeed(
                        f"install -d -m700 -o {user} -g users /home/{user}/.ssh",
                        f"install -m600 -o {user} -g users /root/key.pub /home/{user}/.ssh/authorized_keys",
                    )
                # as it would be if she could log in until now: open, with a password and a shell
                fixture.succeed("chage -E -1 carol", "echo carol:secret | chpasswd", "usermod -s /run/current-system/sw/bin/bash carol")
                # -n: the driver's shell has no stdin to give; -N asks for no shell, so nologin
                # would not stop it, and a tunnel that opens stays open until `timeout` (124)
                tunnel = "timeout 5 ssh -n -N -i /root/key -o BatchMode=yes -o StrictHostKeyChecking=no"
                assert fixture.execute(f"{tunnel} carol@localhost")[0] == 124, "carol's tunnel should open before"
                fixture.succeed("/run/current-system/activate")
                assert fixture.execute(f"{tunnel} bob@localhost")[0] == 124, "bob's tunnel should open"
                assert fixture.execute(f"{tunnel} carol@localhost")[0] == 255, "carol should be refused"

            with subtest("home-manager activates alice's bundles and nobody else's"):
                fixture.wait_for_unit("home-manager-alice.service")
                fixture.succeed("su - alice -c '/home/alice/.nix-profile/bin/hello' | grep -q 'Hello, world'")
                fixture.fail("systemctl cat home-manager-bob.service")

            with subtest("hostname comes from the machine"):
                assert fixture.succeed("hostname").strip() == "fixture"
          '';
        };
      };
    };
}
