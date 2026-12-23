# Tests for flake.homeModules.auto-update (ADR-0031): a standalone home that follows a deploy
# branch like comin, from a systemd user timer; and neusis-follow (_follow/),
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
      # asks neusis-follow for the head (deploy branch, its testing branch, the signers),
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
          builds = has ''github:example/fleet"/$rev#homeConfigurations.\"alice@box1\".activationPackage"'';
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
          builds = true;
          activates = true;
          records = true;
          state = true;
          failed = [ ];
        };
      };

      # Off by default: no unit.
      test-off-by-default = {
        expr = (eval { }).systemd.user.services ? neusis-home-update;
        expected = false;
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

      # comin-watch, for homes on machines comin updates, whether or not the home updates itself
      test-watch-installs-comin-watch = {
        expr =
          t.hasPkg "comin-watch"
            (t.eval.home {
              modules = [
                self.homeModules.auto-update
                { neusis.auto-update.watch.enable = true; }
              ];
            }).home.packages;
        expected = true;
      };
    };
}
