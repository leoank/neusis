# T2: neusis-update promote (promote.sh) against a local bare
# "origin", in the build sandbox. Groups of the lab one: canary (from main), fast (after
# canary, no soak) and stable (after canary, 24 h), which waits for box1's build, so canary
# does; and two/canary, of a lab whose machines CI does not build. Time is driven through
# NOW; the trusted key is the TEST-ONLY fixture key, and a second key made
# here plays an untrusted signer. Each commit lists the hosts it enrolls
# in a file `enrolled`, which a stub ENROLLED_CMD reads instead of
# evaluating the flake; canary's member is mac1.
#
#   c1 signed, gated          → canary and fast promoted, stable waiting
#   c2 signed, gates failed   → canary held
#   c3 unsigned               → canary held
#   c4 signed by another key  → canary held
#   c5 signed, gated          → canary and fast promoted (fast-forward over c2–c4)
#   no candidate (hourly run) → canary untouched
#   +24.5 h                   → stable promoted to c1 (c5 has not soaked yet)
#   +25 h                     → stable promoted to c5
#   c6 with canary in DEPLOY_HOLD → paused
#   c7 drops mac1's enrollment → held, would unenroll mac1
#   c8 enrolls mac1 again    → canary promoted
#   c9 without box1's build  → one/canary held, two/canary promoted
#   c10, no signer in two     → one/canary promoted, two/canary held
#   d branched off c1         → held, not a fast-forward
{ ... }:
{
  perSystem =
    { pkgs, config, ... }:
    {
      checks.run-neusis-update-promote =
        pkgs.runCommand "run-neusis-update-promote"
          {
            nativeBuildInputs = [
              config.packages.neusis-update
              pkgs.git
              pkgs.jq
              pkgs.openssh
            ];
            fixtures = ../../testing/_fixtures/vm;
          }
          ''
            set -euo pipefail
            export HOME=$TMPDIR/home
            mkdir -p $HOME
            git config --global init.defaultBranch main
            git config --global user.name ci
            git config --global user.email ci@example.com
            git config --global gpg.format ssh

            install -m 600 $fixtures/signing_key $TMPDIR/trusted
            ssh-keygen -q -t ed25519 -N "" -f $TMPDIR/untrusted
            echo "ci@example.com namespaces=\"git\" $(cut -d' ' -f1,2 $fixtures/signing_key.pub)" > $TMPDIR/allowed
            mkdir $TMPDIR/labs; cp $TMPDIR/allowed $TMPDIR/labs/one; cp $TMPDIR/allowed $TMPDIR/labs/two
            printf '#!/bin/sh\ncat %s/$2\n' $TMPDIR/labs > $TMPDIR/signers
            chmod +x $TMPDIR/signers
            export SIGNERS_CMD=$TMPDIR/signers
            cat > $TMPDIR/enrolled <<'EOF'
            #!/bin/sh
            if git show "$1:enrolled" 2>/dev/null | grep -qx "$3"; then echo true; else echo false; fi
            EOF
            chmod +x $TMPDIR/enrolled
            export ENROLLED_CMD=$TMPDIR/enrolled

            cat > $TMPDIR/groups.json <<'EOF'
            {
              "one/canary": { "lab": "one", "branch": "deploy/canary", "after": null, "soakHours": 0,
                              "members": [ { "host": "mac1", "kind": "darwin" } ],
                              "waitsFor": [ "mac1", "box1" ] },
              "one/fast": { "lab": "one", "branch": "deploy/fast", "after": "one/canary", "soakHours": 0 },
              "one/stable": { "lab": "one", "branch": "deploy/stable", "after": "one/canary", "soakHours": 24,
                              "waitsFor": [ "box1" ] },
              "two/canary": { "lab": "two", "branch": "deploy/two/canary", "after": null, "soakHours": 0,
                              "waitsFor": [ ] }
            }
            EOF

            git init -q --bare $TMPDIR/origin.git
            git clone -q $TMPDIR/origin.git $TMPDIR/work
            cd $TMPDIR/work

            T0=1800000000
            hosts=mac1
            commit() { # name key|-
              echo "$1" > state
              echo "$hosts" > enrolled
              git add state enrolled
              if [ "$2" = - ]; then
                git commit -q --no-gpg-sign -m "$1"
              else
                git -c user.signingkey="$2" commit -q -S -m "$1"
              fi
              git push -q origin HEAD:main
              git rev-parse HEAD
            }
            promote() { # now [args…] → report in $TMPDIR/r.json
              local now=$1
              shift
              NOW=$now neusis-update promote --groups $TMPDIR/groups.json --report $TMPDIR/r.json --push "$@"
            }
            action() { jq -r --arg g "$1" '.[] | select(.group == $g) | .action' $TMPDIR/r.json; }
            reason() { jq -r --arg g "$1" '.[] | select(.group == $g) | .reason' $TMPDIR/r.json; }
            at() { git ls-remote $TMPDIR/origin.git "refs/heads/deploy/$1" | cut -f1; }
            expect() { # what got want
              if [ "$2" != "$3" ]; then
                echo "FAIL: $1: got '$2', want '$3'" >&2
                cat $TMPDIR/r.json >&2
                exit 1
              fi
              echo "ok: $1"
            }

            c1=$(commit c1 $TMPDIR/trusted)
            promote $T0 --candidate $c1 --gated true --built "mac1 box1"
            expect "c1 canary" "$(action one/canary)" promoted
            expect "c1 fast" "$(action one/fast)" promoted
            expect "c1 stable" "$(action one/stable)" waiting
            expect "c1 canary ref" "$(at canary)" $c1
            expect "c1 fast ref" "$(at fast)" $c1
            expect "c1 stable ref" "$(at stable)" ""

            c2=$(commit c2 $TMPDIR/trusted)
            promote $((T0 + 600)) --candidate $c2 --gated false
            expect "c2 canary" "$(action one/canary)" held
            expect "c2 reason" "$(reason one/canary)" "the tests failed on $c2"
            expect "c2 canary ref" "$(at canary)" $c1

            c3=$(commit c3 -)
            promote $((T0 + 1200)) --candidate $c3 --gated true --built "mac1 box1"
            expect "c3 canary" "$(action one/canary)" held
            expect "c3 reason" "$(reason one/canary)" "$c3 is not signed by an allowed signer"

            c4=$(commit c4 $TMPDIR/untrusted)
            promote $((T0 + 1800)) --candidate $c4 --gated true --built "mac1 box1"
            expect "c4 canary" "$(action one/canary)" held
            expect "c4 canary ref" "$(at canary)" $c1

            c5=$(commit c5 $TMPDIR/trusted)
            promote $((T0 + 3600)) --candidate $c5 --gated true --built "mac1 box1"
            expect "c5 canary" "$(action one/canary)" promoted
            expect "c5 fast" "$(action one/fast)" promoted
            expect "c5 canary ref" "$(at canary)" $c5
            expect "c5 fast ref" "$(at fast)" $c5

            promote $((T0 + 7200))
            expect "hourly canary untouched" "$(action one/canary)" ""
            expect "hourly fast" "$(action one/fast)" unchanged
            expect "hourly stable" "$(action one/stable)" waiting

            promote $((T0 + 24 * 3600 + 1800))
            expect "+24.5h stable" "$(action one/stable)" promoted
            expect "+24.5h stable ref" "$(at stable)" $c1

            promote $((T0 + 25 * 3600))
            expect "+25h stable" "$(action one/stable)" promoted
            expect "+25h stable ref" "$(at stable)" $c5

            c6=$(commit c6 $TMPDIR/trusted)
            DEPLOY_HOLD="two/canary, one/canary" promote $((T0 + 26 * 3600)) --candidate $c6 --gated true --built "mac1 box1"
            expect "hold canary" "$(action one/canary)" paused
            expect "hold canary ref" "$(at canary)" $c5

            before=$(at canary)
            if DEPLOY_HOLD=canary promote $((T0 + 26 * 3600)) --candidate $c6 --gated true --built "mac1 box1" 2>err; then
              echo "FAIL: a hold on no group went unnoticed"; exit 1
            fi
            grep "DEPLOY_HOLD names canary, which is no group; there are: one/canary" err
            expect "an unknown hold moves nothing" "$(at canary)" $before

            hosts=""
            c7=$(commit c7 $TMPDIR/trusted)
            promote $((T0 + 26 * 3600 + 600)) --candidate $c7 --gated true --built "mac1 box1"
            expect "unenroll canary" "$(action one/canary)" held
            expect "unenroll reason" "$(reason one/canary)" "$c7 would unenroll mac1 (comin off or not on deploy/canary there); take a host out of the group before dropping comin"
            expect "unenroll canary ref" "$(at canary)" $c5

            hosts=mac1
            c8=$(commit c8 $TMPDIR/trusted)
            promote $((T0 + 26 * 3600 + 1200)) --candidate $c8 --gated true --built "mac1 box1"
            expect "re-enroll canary" "$(action one/canary)" promoted
            expect "re-enroll canary ref" "$(at canary)" $c8

            # The lab two has a group of the same name, no builds to wait for, and signers of its own.
            expect "two/canary moved with the tests" "$(at two/canary)" $c8
            expect "the notes tell the labs apart" \
              "$(git notes --ref=refs/notes/neusis-deploy show $c8 | grep canary | cut -d' ' -f1 | sort | paste -sd, -)" one/canary,two/canary

            c9=$(commit c9 $TMPDIR/trusted)
            promote $((T0 + 26 * 3600 + 1800)) --candidate $c9 --gated true --built mac1
            expect "box1 not built holds canary, which stable trails" "$(action one/canary)" held
            expect "box1 reason" "$(reason one/canary)" "CI did not build box1 at $c9"
            expect "and not the other lab" "$(action two/canary)" promoted
            expect "two/canary ref" "$(at two/canary)" $c9
            expect "one/canary ref" "$(at canary)" $c8

            promote $((T0 + 26 * 3600 + 2400)) --candidate $c9 --gated true --built "mac1x box1"
            expect "a host is matched whole" "$(reason one/canary)" "CI did not build mac1 at $c9"

            : > $TMPDIR/labs/two
            c10=$(commit c10 $TMPDIR/trusted)
            promote $((T0 + 26 * 3600 + 3000)) --candidate $c10 --gated false --built "mac1 box1"
            expect "failed tests hold the ungated lab too" "$(reason two/canary)" "the tests failed on $c10"
            promote $((T0 + 26 * 3600 + 3000)) --candidate $c10 --gated true --built "mac1 box1"
            expect "one trusts the signer" "$(action one/canary)" promoted
            expect "two does not" "$(reason two/canary)" "$c10 is not signed by an allowed signer"

            git checkout -q -b side $c1
            d=$(echo d > state && git add state && git -c user.signingkey=$TMPDIR/trusted commit -q -S -m d && git rev-parse HEAD)
            promote $((T0 + 27 * 3600)) --candidate $d --gated true --built "mac1 box1"
            expect "side canary" "$(action one/canary)" held
            expect "side reason" "$(reason one/canary)" "deploy/canary does not fast-forward from $c10 to $d"

            touch $out
          '';
    };
}
