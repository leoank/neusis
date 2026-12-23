# Tests for flake.homeModules.auto-update (ADR-0031): a standalone home that follows a deploy
# branch like comin, from a systemd user timer; and neusis-follow (homeModules/_home-follow),
# the step it shares with the spark homes' tick, run against a local repository with signed and
# unsigned commits.
{ self, ... }:
{
  perSystem =
    { lib, pkgs, testPkgs, ... }:
    let
      t = self.neusis.lib.tests;
      eval =
        extra:
        t.evalHm {
          pkgs = testPkgs;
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
          url = "https://github.com/leoank/neusis.git";
          inherit signers;
        };
      };
      unit = on.systemd.user.services.neusis-home-update;
      timer = on.systemd.user.timers.neusis-home-update;
      script = builtins.unsafeDiscardStringContext on.neusis.auto-update.script.drvAttrs.text;
      has = s: lib.hasInfix s script;
    in
    {
      tests.hm-home-update = {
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
            picks = has ''pick "$state" https://github.com/leoank/neusis.git deploy/canary testing-box1 /nix/store/'';
            signersFile = has (
              builtins.unsafeDiscardStringContext "${testPkgs.writeText "neusis-allowed-signers" "alice@example.org ssh-ed25519 AAAA\n"}"
            );
            builds = has ''github:leoank/neusis"/$rev#homeConfigurations.\"alice@box1\".activationPackage"'';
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
      };

      # T2: neusis-follow against a local repository (file://), in the build sandbox:
      #   canary signed                                  → canary's head, then nothing once done
      #   testing on top of canary, signed               → testing's head
      #   testing not on top of canary                   → canary's head
      #   a head nobody trusted signed                   → nothing, and not tried again
      #   a failed switch                                → nothing for an hour
      checks.home-follow-cases =
        pkgs.runCommand "home-follow-cases"
          {
            nativeBuildInputs = [
              (pkgs.callPackage ../../homeModules/_home-follow { })
              pkgs.git
              pkgs.openssh
            ];
          }
          ''
            set -euo pipefail
            export HOME=$PWD GIT_AUTHOR_NAME=a GIT_AUTHOR_EMAIL=alice@example.org \
              GIT_COMMITTER_NAME=a GIT_COMMITTER_EMAIL=alice@example.org
            ssh-keygen -q -t ed25519 -N "" -f trusted
            ssh-keygen -q -t ed25519 -N "" -f stranger
            echo "alice@example.org $(cut -d' ' -f1,2 trusted.pub)" > signers

            git init -q -b main repo
            cd repo
            git config gpg.format ssh
            git config uploadpack.allowFilter true
            commit() { git -c user.signingkey="$HOME/$1" commit -q -S --allow-empty -m "$2"; git rev-parse HEAD; }
            base=$(commit trusted base)
            git branch deploy/canary
            ahead=$(commit trusted ahead)
            git branch testing-box1
            git checkout -q -b side "$base"
            side=$(commit trusted side)
            git branch -f testing-other
            git checkout -q -b forged "$base"
            forged=$(commit stranger forged)
            cd ..
            url=file://$PWD/repo
            pick() { neusis-follow pick "$1" "$url" "$2" "$3" "$HOME/signers" 2>/dev/null; }
            expect() { [ "$1" = "$2" ] || { echo "FAIL $3: got '$1', want '$2'"; exit 1; }; }

            expect "$(pick s1 deploy/canary "")" "$base" "canary"
            neusis-follow done s1 "$base" ok 2>/dev/null
            expect "$(pick s1 deploy/canary "")" "" "canary, once done"
            expect "$(pick s2 deploy/canary testing-box1)" "$ahead" "testing on top"
            # testing-other forks from base; testing-box1 (ahead) is not in it
            expect "$(pick s3 testing-box1 testing-other)" "$ahead" "testing not on top"
            expect "$(pick s4 forged "")" "" "forged"
            expect "$(cat s4/update.seen)" "$forged" "forged recorded"
            expect "$(pick s4 forged "")" "" "forged, again"
            expect "$(pick s5 deploy/canary "")" "$base" "before failing"
            neusis-follow done s5 "$base" failed 2>/dev/null
            expect "$(pick s5 deploy/canary "")" "" "failed, within the hour"
            echo "all cases passed"
            touch $out
          '';
    };
}
