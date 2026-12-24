# neusis-update follow (follow.sh), the step a home's timer and a proot home's tick share.
{ ... }:
{
  perSystem =
    { pkgs, config, ... }:
    {
      # T2: neusis-update follow against a local repository (file://), in the build sandbox:
      #   canary signed                                  → canary's head, then nothing once done
      #   testing on top of canary, signed               → testing's head
      #   testing not on top of canary                   → canary's head
      #   a head nobody trusted signed                   → nothing, and not tried again
      #   a failed switch                                → nothing for an hour
      checks.run-neusis-update-follow =
        pkgs.runCommand "run-neusis-update-follow"
          {
            nativeBuildInputs = [
              config.packages.neusis-update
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
            pick() { neusis-update follow pick "$1" "$url" "$2" "$3" "$HOME/signers" 2>/dev/null; }
            expect() { [ "$1" = "$2" ] || { echo "FAIL $3: got '$1', want '$2'"; exit 1; }; }

            expect "$(pick s1 deploy/canary "")" "$base" "canary"
            neusis-update follow done s1 "$base" ok 2>/dev/null
            expect "$(pick s1 deploy/canary "")" "" "canary, once done"
            expect "$(pick s2 deploy/canary testing-box1)" "$ahead" "testing on top"
            # testing-other forks from base; testing-box1 (ahead) is not in it
            expect "$(pick s3 testing-box1 testing-other)" "$ahead" "testing not on top"
            expect "$(pick s4 forged "")" "" "forged"
            expect "$(cat s4/update.seen)" "$forged" "forged recorded"
            expect "$(pick s4 forged "")" "" "forged, again"
            # heads that can be listed and not fetched, as when the connection drops in between
            mkdir s6; git init -q --bare s6/follow.git; chmod -R a-w s6/follow.git/objects
            expect "$(pick s6 deploy/canary "")" "" "not fetched"
            [ ! -e s6/update.seen ] || { echo "FAIL a failed fetch was recorded"; exit 1; }
            chmod -R u+w s6/follow.git/objects
            expect "$(pick s6 deploy/canary "")" "$base" "fetched the next time"
            expect "$(pick s5 deploy/canary "")" "$base" "before failing"
            neusis-update follow done s5 "$base" failed 2>/dev/null
            expect "$(pick s5 deploy/canary "")" "" "failed, within the hour"

            # the files of one commit, by its id and by a branch, over what an earlier one left
            source() { neusis-update follow source s1 "$url" "$1"; }
            expect "$(source "$ahead")" "git+file://$PWD/s1/source.git?rev=$ahead&shallow=1" "source of a commit"
            expect "$(source refs/heads/deploy/canary)" "git+file://$PWD/s1/source.git?rev=$base&shallow=1" "source of a branch"
            expect "$(git -C s1/source.git rev-list --all HEAD)" "$base" "one commit"
            echo "all cases passed"
            touch $out
          '';
    };
}
