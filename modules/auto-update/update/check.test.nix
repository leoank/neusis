# T2: neusis-update check (check.sh) against a local repository (file://), in the build sandbox:
#
#   canary's head                           → allowed
#   an older commit of canary               → allowed
#   ahead of canary, in no other branch     → refused, and so is a commit never pushed
#   ahead of canary, in testing-mac1        → allowed
#   a dirty tree, or an empty revision      → allowed, warns
#   the repository out of reach             → allowed, warns
#   refused, with force-switch              → allowed once, flag removed
{ ... }:
{
  perSystem =
    { pkgs, config, ... }:
    {
      checks.run-neusis-update-check =
        pkgs.runCommand "run-neusis-update-check"
          {
            nativeBuildInputs = [
              config.packages.neusis-update
              pkgs.git
            ];
          }
          ''
            set -euo pipefail
            export HOME=$PWD GIT_AUTHOR_NAME=a GIT_AUTHOR_EMAIL=alice@example.org \
              GIT_COMMITTER_NAME=a GIT_COMMITTER_EMAIL=alice@example.org
            export NEUSIS_STATE_DIR=$PWD/state
            mkdir -p "$NEUSIS_STATE_DIR"

            git init -q -b main repo
            git -C repo config uploadpack.allowFilter true
            commit() { git -C repo commit -q --allow-empty -m "$1"; git -C repo rev-parse HEAD; }
            old=$(commit old)
            canary=$(commit canary); git -C repo branch deploy/canary
            testing=$(commit testing); git -C repo branch testing-mac1
            ahead=$(commit ahead)
            url=file://$PWD/repo

            check() { neusis-update check "$1" "$url" deploy/canary testing-mac1 2>err; }
            allowed() { # name rev
              check "$2" || { echo "FAIL: $1 was refused" >&2; cat err >&2; exit 1; }
              ! grep . err || { echo "FAIL: $1 warned" >&2; exit 1; }
              echo "ok: $1"
            }
            warned() { # name rev
              check "$2" || { echo "FAIL: $1 was refused" >&2; exit 1; }
              grep -q warning err || { echo "FAIL: $1 did not warn" >&2; exit 1; }
              echo "ok: $1 warns"
            }
            refused() { # name rev
              if check "$2"; then echo "FAIL: $1 was allowed" >&2; exit 1; fi
              grep -q "refusing to activate $2" err
              echo "ok: $1"
            }

            allowed "canary's head" "$canary"
            allowed "an older commit" "$old"
            allowed "testing" "$testing"
            refused "ahead" "$ahead"
            refused "never pushed" 0123456789012345678901234567890123456789
            warned "a dirty tree" "$ahead-dirty"
            warned "an unknown revision" ""
            url=file://$PWD/nowhere warned "out of reach" "$ahead"
            touch "$NEUSIS_STATE_DIR/force-switch"
            warned "force-switch" "$ahead"
            [ ! -e "$NEUSIS_STATE_DIR/force-switch" ]
            refused "ahead again" "$ahead"

            # a testing branch that does not exist is no reason to warn or to refuse
            neusis-update check "$canary" "$url" deploy/canary testing-none
            touch $out
          '';
    };
}
