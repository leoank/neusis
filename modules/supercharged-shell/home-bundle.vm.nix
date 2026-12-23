# T3: neusis home-manager modules at runtime. alice gets a bundle of
# supercharged-git / supercharged-shell / terminal-velocity tools through
# the normal homes path; the test checks the rendered files
# and that the tools run from her profile. Heavy closures (the shell
# umbrella's toolchains, GUI terminals, agent CLIs) are left out — their
# wiring is covered at eval level.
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

      bundle = {
        # zsh integrations only materialise when the shell is managed
        programs.zsh.enable = true;
        neusis.supercharged-git = {
          enable = true;
          userName = "Alice Fixture";
          userEmail = "alice@example.com";
          tools = {
            delta.enable = true;
            lazygit.enable = true;
            mergiraf.enable = true;
          };
        };
        neusis.supercharged-shell.tools = {
          direnv.enable = true;
          fzf.enable = true;
          zoxide.enable = true;
          yazi.enable = true;
        };
        neusis.terminal-velocity.enable = true;
        neusis.terminal-velocity.tools = {
          tmux.enable = true;
          sesh.enable = true;
        };
      };

      fleet = t.eval.fleet {
        users = f.users // {
          alice = f.users.alice // {
            homes.fixture = [ bundle ];
          };
        };
        labs.lab = f.vmLab;
      };
    in
    {
      checks = lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
        vm-home-bundle = vmTest {
          name = "vm-home-bundle";

          nodes.fixture.imports = fleet.neusis.lib.modules.system fleet.neusis.machines.fixture;

          testScript = ''
            fixture.wait_for_unit("multi-user.target")
            fixture.wait_for_unit("home-manager-alice.service")

            def alice(cmd):
                return fixture.succeed(f"su - alice -c {cmd!r}")

            bin = "/home/alice/.nix-profile/bin"

            with subtest("git identity, SSH signing and the integrations are rendered"):
                assert alice(f"{bin}/git config --get user.name").strip() == "Alice Fixture"
                assert alice(f"{bin}/git config --get commit.gpgsign").strip() == "true"
                assert alice(f"{bin}/git config --get gpg.format").strip() == "ssh"
                assert alice(f"{bin}/git config --get merge.mergiraf.name").strip() == "mergiraf"
                # home-manager wires delta via interactive.diffFilter + per-command pagers
                assert "delta" in alice(f"{bin}/git config --get interactive.diffFilter")
                assert "delta" in alice(f"{bin}/git config --get pager.diff")

            with subtest("shell integrations land in alice's zshrc"):
                zshrc = alice("cat ~/.zshrc")
                for needle in ["direnv hook zsh", "zoxide init", "fzf", "yy"]:
                    assert needle in zshrc, f"{needle!r} missing from .zshrc"

            with subtest("tmux config carries the neusis bindings"):
                alice("grep -q 'sesh last' ~/.config/tmux/tmux.conf")

            with subtest("the tools run from alice's profile"):
                for tool in ["gclb --help", "delta --version", "lazygit --version", "mergiraf --version",
                             "direnv --version", "fzf --version", "zoxide --version", "yazi --version",
                             "tmux -V", "sesh --version"]:
                    alice(f"{bin}/{tool}")
          '';
        };
      };
    };
}
