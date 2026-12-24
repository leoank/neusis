# Tests for flake.homeModules.auto-update (ADR-0031): a standalone home that follows a deploy
# branch like comin, from a systemd user timer; and `neusis update follow` (update/),
# the step it shares with a proot home's tick, run against a local repository with signed and
# unsigned commits.
{ self, ... }:
{
  tests =
    {
      t,
      lib,
      pkgs,
      ...
    }:
    let
      eval =
        extra:
        t.eval.home {
          modules = [
            self.homeModules.auto-update
            extra
          ];
        };
      signers = [
        {
          principal = "alice@example.org";
          key = "ssh-ed25519 AAAA";
        }
      ];
      on = eval {
        neusis.auto-update = {
          enable = true;
          configName = "alice@box1";
          branch = "deploy/canary";
          testingBranch = "testing-box1";
          url = "https://github.com/example/fleet.git";
          inherit signers;
        };
      };
      unit = on.systemd.user.services.neusis-home-update;
      timer = on.systemd.user.timers.neusis-home-update;
      script = builtins.unsafeDiscardStringContext on.neusis.auto-update.script.drvAttrs.text;
      has = s: lib.hasInfix s script;
    in
    {
      # A oneshot user service on a timer, not restarted by its own activation; the script
      # asks `neusis update follow` for the head (deploy branch, its testing branch, the signers),
      # builds this home at that commit, activates it and records how it went.
      test-timer-follows-and-switches = {
        expr = {
          type = unit.Service.Type;
          noRestart = unit.Unit.X-RestartIfChanged;
          nixOnPath = lib.any (lib.hasInfix "/run/current-system/sw/bin") unit.Service.Environment;
          every = timer.Timer.OnUnitInactiveSec;
          wanted = timer.Install.WantedBy;
          picks = has ''pick "$state" https://github.com/example/fleet.git deploy/canary testing-box1 /nix/store/'';
          signersFile = has (
            builtins.unsafeDiscardStringContext "${pkgs.writeText "neusis-allowed-signers" "alice@example.org ssh-ed25519 AAAA\n"}"
          );
          # from what it fetched itself: nix is not asked to read the repository
          fetches = has ''source "$state" https://github.com/example/fleet.git "$rev"'';
          builds = has ''"$flake#homeConfigurations.\"alice@box1\".activationPackage"'';
          noKey = !(has "GIT_SSH_COMMAND");
          activates = has ''"$g/activate"'';
          records = has ''done "$state" "$rev" ok'' && has ''done "$state" "$rev" failed'';
          state = lib.hasSuffix "/.local/state/neusis/home-update" on.neusis.auto-update.stateDir;
          failed = t.failedAssertions on;
        };
        expected = {
          type = "oneshot";
          noRestart = false;
          nixOnPath = true;
          every = "1min";
          wanted = [ "timers.target" ];
          picks = true;
          signersFile = true;
          fetches = true;
          builds = true;
          noKey = true;
          activates = true;
          records = true;
          state = true;
          failed = [ ];
        };
      };

      # A private repository's key is for the script's git alone. A variable in its path, as
      # agenix's default for a home has, is left for the shell git starts ssh with.
      test-private-repository = {
        expr =
          let
            script =
              (eval {
                neusis.auto-update = {
                  enable = true;
                  configName = "alice@box1";
                  branch = "deploy/canary";
                  url = "git@example.com:o/r.git";
                  deployKeyFile = "\${XDG_RUNTIME_DIR}/agenix/fleetDeployKey";
                  inherit signers;
                };
              }).neusis.auto-update.script.drvAttrs.text;
          in
          # set in the subshell that runs the follower, and nowhere else
          let
            parts = lib.splitString "GIT_SSH_COMMAND" (builtins.unsafeDiscardStringContext script);
            rest = lib.head (lib.splitString "\n)\n" (lib.last parts));
          in
          lib.length parts == 2
          && lib.hasSuffix "follow() (\n  export " (lib.head parts)
          && lib.hasInfix ''/bin/ssh -F /dev/null -i "''${XDG_RUNTIME_DIR}/agenix/fleetDeployKey" '' rest
          && lib.hasInfix ''neusis-update-follow "$@"'' rest;
        expected = true;
      };

      # Off by default: no unit.
      test-off-by-default = {
        expr = (eval { }).systemd.user.services ? neusis-home-update;
        expected = false;
      };

      # On a machine of a lab: the branch of its deploy group and the lab's repository.
      test-follows-the-deploy-group = {
        expr =
          let
            cfg =
              (eval {
                neusis.host = {
                  name = "box1";
                  deployGroup = "canary";
                };
                neusis.lab = {
                  repo = {
                    url = "https://github.com/example/fleet.git";
                    deployKeyFile = null;
                    knownHosts = "";
                  };
                  inherit signers;
                  deployGroups.canary.branch = "deploy/home/canary";
                };
                neusis.auto-update.enable = true;
              }).neusis.auto-update;
          in
          {
            inherit (cfg)
              branch
              url
              configName
              deployKeyFile
              ;
          };
        expected = {
          branch = "deploy/home/canary";
          url = "https://github.com/example/fleet.git";
          configName = "alice@box1";
          deployKeyFile = null;
        };
      };

      test-needs-signers = {
        expr = t.failedAssertions (eval {
          neusis.auto-update = {
            enable = true;
            configName = "alice@box1";
            branch = "deploy/canary";
            signers = [ ];
          };
        });
        expectedError = {
          type = "ThrownError";
          msg = "neusis.auto-update: needs at least one signer";
        };
      };
    };
}
