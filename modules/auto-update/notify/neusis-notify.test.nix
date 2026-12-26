# T2: the alert of a failed CI run, end to end in the build sandbox: .github/scripts/alert.sh, with
# `gh` and `nix run` as stubs, neusis-ci-mail and neusis-notify as they are, and _fixtures/server.py as
# GitHub's API, Postmark and ntfy. The logs are cut from real ones.
#
#   a plain call         → the request it always was
#   a settings file      → read, not run; a bad line skipped without showing it
#   a held group         → the failed jobs, the hosts and the commit in the mail, none of it in the issue
#   the logs' content    → escaped, without the line that holds a token
#   the same break again → the hash of DETAILS as before, no mail, whatever the run's jobs say
#   a new break          → mail
#   the API down, no neusis-ci-mail, an older neusis-notify → the mail all the same
{ ... }:
{
  perSystem =
    { pkgs, config, ... }:
    {
      checks.run-ci-alert =
        pkgs.runCommand "run-ci-alert"
          {
            nativeBuildInputs = [
              pkgs.curl
              pkgs.git
              pkgs.jq
              pkgs.python3
            ];
            __darwinAllowLocalNetworking = true;
            alert = ../../../.github/scripts/alert.sh;
            fixtures = ./_fixtures;
            notify = "${config.packages.neusis-notify}/bin/neusis-notify";
            ciMail = "${config.packages.neusis-ci-mail}/bin/neusis-ci-mail";
          }
          ''
            export HOME=$TMPDIR STUB=$TMPDIR/stub
            mkdir -p $STUB/api/blob $STUB/api/repos/one/fleet/{actions/runs/7,commits} bin
            python3 $fixtures/server.py 2>server.log &
            trap "kill $!" EXIT
            until [ -s $STUB/port ]; do sleep 0.1; done
            url=http://127.0.0.1:$(cat $STUB/port)

            fail() { echo "FAILED: $*" >&2; cat out.log server.log >&2; mail .TextBody >&2; exit 1; }
            posts() { grep -c . $STUB/posts || true; }
            # a field of the last mail
            mail() { tail -n1 $STUB/posts | jq -r '.body | fromjson | '"$1"; }
            has() { mail "$1" | grep -qF -- "$2" || fail "$1 of the mail has no: $2"; }
            hasNot() { if mail "$1" | grep -qF -- "$2"; then fail "$1 of the mail has: $2"; fi; }

            export POSTMARK_API_KEY=postmark-key ALERT_FROM=ci@example.com ALERT_TO="a@example.com, b@example.com"
            export POSTMARK_URL=$url/email

            # --- the notifier by itself, as hosts call it
            $notify --title "box1: disk" --priority high --tags warning $'/ is 91% full\n<b>'
            tail -n1 $STUB/posts | jq -r .body > plain
            cat > expected <<'EOF'
            {
              "From": "neusis <ci@example.com>",
              "To": "a@example.com, b@example.com",
              "Subject": "box1: disk",
              "TextBody": "/ is 91% full\n<b>",
              "MessageStream": "outbound"
            }
            EOF
            cmp plain expected
            NTFY_URL=$url NTFY_TOPIC=topic $notify --title T --email-subject S --email-text expected --email-html plain short
            [ "$(tail -n2 $STUB/posts | head -n1 | jq -c .)" = '{"path":"/topic","body":"short"}' ] || fail ntfy
            [ "$(mail .Subject)" = S ] && has .TextBody From && has .HtmlBody From
            if $notify --email-html nowhere x 2>/dev/null; then fail "a file that is not there"; fi

            # --- its settings from a file, which is read and never run
            cat > env <<'EOF'
            # a comment

            5ec7e7-bare
            POSTMARK_API_KEY=file-key
              export NTFY_TOPIC= "from-file" 
            UNUSED=$(touch ran)
            ALERT_TO=c@example.com, d@example.com
            EOF
            printf 'NTFY_URL=%s' $url >> env
            env -u POSTMARK_API_KEY $notify --env-file ./env --title T from-file 2> err || fail "a file with a bad line: $(cat err)"
            [ "$(cat err)" = "neusis notify: ./env: line 3 is not NAME=value, skipped" ] || fail "$(cat err)"
            [ ! -e ran ] || fail "a value was run"
            [ "$(tail -n2 $STUB/posts | head -n1 | jq -r .path)" = /from-file ] || fail "ntfy's topic from the file"
            [ "$(mail .To)" = "c@example.com, d@example.com" ] && has .TextBody from-file
            if env -u POSTMARK_API_KEY $notify --env-file ./nowhere x 2>/dev/null; then fail "no settings file"; fi

            # --- GitHub
            cat > bin/gh <<'EOF'
            #!/bin/sh
            # the issues are $STUB/issue: one at most, open while it is there
            verb="$1 $2"; shift 2
            while [ $# -gt 0 ]; do
              case $1 in
                --body) body=$2 ;; --title) title=$2 ;; --jq) filter=$2 ;;
              esac
              shift
            done
            case $verb in
              "issue list") [ -s $STUB/issue ] && jq '[{number: 12, title}]' $STUB/issue || echo '[]' ;;
              "issue view") jq -r "$filter" $STUB/issue ;;
              "issue create")
                jq -n --arg title "$title" --arg body "$body" '{$title, $body, comments: []}' > $STUB/issue
                echo https://github.com/one/fleet/issues/12 ;;
              "issue comment")
                jq --arg body "$body" '.comments += [{$body}]' $STUB/issue > $STUB/new
                mv -f $STUB/new $STUB/issue ;;
            esac
            EOF
            cat > bin/nix <<'EOF'
            #!/bin/sh
            while [ "$1" != -- ]; do case $1 in *"#"*) tool=''${1#*#} ;; esac; shift; done
            shift
            case $tool in
              neusis-ci-mail) [ "$STUB_MODE" != no-ci-mail ] && exec $ciMail "$@" ;;
              neusis-notify)
                case "$STUB_MODE $*" in old-notifier*--email-*) echo "unknown option" >&2; exit 2 ;; esac
                exec $notify "$@" ;;
            esac
            exit 1
            EOF
            patchShebangs bin; chmod +x bin/*
            export PATH=$PWD/bin:$PATH

            sha=abbf8cc07da7ebb0c6b2e7ad73b648ead98b5ea1 from=f34f9695354dd334c3e9f10950647f431af972ec
            api=$STUB/api/repos/one/fleet
            jobs() { # id name conclusion log, in fours
              while [ $# -gt 0 ]; do
                [ "$4" = - ] || cp -f $fixtures/$4.log $STUB/api/blob/$1
                jq -n --argjson id $1 --arg name "$2" --arg conclusion $3 '{$id, $name, $conclusion,
                  html_url: "https://github.com/one/fleet/actions/runs/7/job/\($id)",
                  steps: [{name: "Build it", $conclusion}]}'
                shift 4
              done | jq -s '{jobs: .}' > $api/actions/runs/7/jobs
            }
            jobs 1 "gates / T2 checks" failure check 2 "gates / T3 <VM>" failure download \
              3 "gates / system mac1" cancelled - 4 "gates / T0" success -
            jq -n '{commit: {message: "fix: <script>alert(1)</script> & \"more\"\n\nbody"}}' > $api/commits/$sha
            echo '{"one/canary": {"members": [{"host": "mac1"}, {"host": "box1"}]}}' > plan.json

            export GH_TOKEN=job-token GH_REPO=one/fleet GITHUB_RUN_ID=7 GITHUB_API_URL=$url
            run=https://github.com/one/fleet/actions/runs/7
            alert() { bash $alert "$@" >out.log 2>&1 || fail "alert.sh"; }
            export ALERT_JOBS=1

            # --- a held group
            body="deploy/one/canary stays at $from: the tests failed on $sha. $run"
            entry=$(jq -nc --arg from $from --arg to $sha \
              '{group: "one/canary", action: "held", $from, $to, reason: "the tests failed on \($to)"}')
            before=$(posts)
            ALERT_HELD=$entry ALERT_PLAN=plan.json alert failed "auto-update: one/canary held" "$body"
            [ $(($(posts) - before)) = 1 ] || fail "one mail"
            [ "$(mail .Subject)" = "[fleet] one/canary held: run-listing failed; git.example.org answered 504" ] || fail "$(mail .Subject)"
            has .TextBody "deploy/one/canary stays at f34f969: the tests failed on abbf8cc."
            has .TextBody "mac1 and box1 follow it. The branch did not move, so it changed nothing there."
            has .TextBody "T3 <VM> looks like a network fault, which a re-run may fix. T2 checks does not."
            has .TextBody "Completion ended with directive: Default"
            has .TextBody "Cancelled before the end: system mac1."
            has .TextBody 'Commit abbf8cc fix: <script>alert(1)</script> & "more"'
            has .TextBody https://github.com/one/fleet/issues/12
            has .HtmlBody "$run/job/1"
            has .HtmlBody "fix: &lt;script&gt;alert(1)&lt;/script&gt; &amp; &quot;more&quot;"
            has .HtmlBody "&lt;img src=&quot;https://evil.example/x.png&quot;&gt; &amp; more"
            has .HtmlBody "T3 &lt;VM&gt;"
            for part in .HtmlBody .TextBody; do
              for text in ghs_ job-token postmark-key "from the cleanup" NOT_OURS "system-path"; do hasNot $part "$text"; done
            done
            for text in "<script" "<img" "<VM"; do hasNot .HtmlBody "$text"; done
            [ "$(jq -r .body $STUB/issue)" = "$body" ] || fail "the issue has more than BODY"

            # held for its commit: the run's failures are not why
            rm -f $STUB/issue
            ALERT_HELD=$(jq -c '.reason = "\(.to) is not signed"' <<<"$entry") alert failed "auto-update: one/canary held" "$body"
            [ "$(mail .Subject)" = "[fleet] one/canary held: abbf8cc is not signed" ] || fail "$(mail .Subject)"
            hasNot .TextBody "T2 checks"

            # --- the verdict on a log: a network fault only when that is what failed
            verdict() { # expected, log
              jobs 9 "gates / T9" failure -
              { echo "2027-01-02T03:05:33.1000000Z ##[endgroup]"; printf "$2"; echo; echo "##[error]Process completed with exit code 1."; } > $STUB/api/blob/9
              rm -f $STUB/issue; alert failed t "$run"
              if mail .TextBody | grep -q "network fault"; then got=yes; else got=no; fi
              [ $got = $1 ] || fail "network fault: $got for $2"
            }
            build() { printf "error: Cannot build '/nix/store/1a8ly3h02l0lzg7dlx0ny46a1zaim9np-x.drv'.\n       Reason: builder failed with exit code 1.\n       Last 2 log lines:\n       > $1\n       > $2"; }
            verdict no "$(build "curl: (6) Could not resolve host: a.example.org" "gone")"
            verdict no "$(build "curl: (22) https://a.example.org The requested URL returned error: 503" "x.c:1: error: no such type")"
            verdict no "warning: unable to download 'https://a.example.org/x': HTTP error 503; retrying in 1 ms\nfatal: refusing to merge"
            verdict no "fatal: unable to access 'https://a.example.org/x': The requested URL returned error: 503\n--- FAIL: TestX"
            verdict yes "fatal: unable to access 'https://a.example.org/x': The requested URL returned error: 503\nfatal: early EOF"
            verdict yes "error: unable to download 'https://a.example.org/x': HTTP error 504\ncurl: (28) https://b.example.org timed out"
            has .Subject "a.example.org answered 504"
            verdict no "curl: (22) The requested URL returned error: 503\ncurl: (22) The requested URL returned error: 404"
            verdict yes "$(build "curl: (22) The requested URL returned error: 503\n       > Warning: Problem: HTTP error. Will retry in 1 second. 3 retries left.\n       > curl: (22) The requested URL returned error: 503" "error: cannot download a.tar.gz from any mirror")"
            verdict yes "warning: unable to download 'https://a.example.org/x': HTTP error 503; retrying in 1 ms\ncurl: (28) Connection timed out"
            hasNot .Subject a.example.org
            for text in "AWS_SECRET_ACCESS_KEY=abcdefgh1234" "private_key: abcdefgh1234" tskey-auth-abc glsa_abc sk-ant-abc; do
              verdict no "fatal: $text"
              hasNot .TextBody "$text"
            done

            # --- DETAILS and their hash, which the run's jobs do not enter
            rm -f $STUB/issue
            details=$'Failed: gates / T2 checks\n  error: x' title="auto-update: input update failing"
            export ALERT_COMMIT=$sha ALERT_EFFECT="Nothing landed on main."
            update() { alert failed "$title" "Input update $run: gates failure." "$1"; }
            update "$details"
            jq -r .body $STUB/issue > issue
            printf 'Input update %s: gates failure.\n\n```\n%s\n```\n<!-- alert-sig: %s -->\n' $run "$details" \
              "$(printf '%s' "$details" | git hash-object --stdin | cut -c1-12)" | cmp - issue
            has .TextBody "Input update: gates failure."
            has .TextBody "Nothing landed on main."
            jobs 5 "gates / T1" failure evaluation
            before=$(posts)
            update "$details"
            [ $(posts) = $before ] || fail "the same break mailed again"
            update "$details, and y"
            [ $(posts) = $((before + 1)) ] || fail "a new break did not mail"
            [ "$(mail .Subject)" = "[fleet] input update failing: attribute 'missing' missing" ] || fail "$(mail .Subject)"
            has .TextBody "in another way"
            hasNot .TextBody "network fault"

            # --- all of it the network's
            jobs 2 "gates / T3" failure download
            rm -f $STUB/issue; update "$details"
            has .TextBody "gh run rerun 7 --failed -R one/fleet"

            jobs $(for i in 1 2 3 4 5 6 7; do echo $i T$i failure download; done)
            rm -f $STUB/issue; update "$details"
            has .TextBody "1 more failed"
            hasNot .TextBody "gh run rerun"

            # --- the output of the job that alerts
            jobs
            printf 'moving\nfatal: no promotion today\n' > promote.log
            rm -f $STUB/issue
            ALERT_LOG=promote.log alert failed "auto-update: promotion failing" "The promote run failed: $run"
            [ "$(mail .Subject)" = "[fleet] promotion failing: no promotion today" ] || fail "$(mail .Subject)"

            # --- without its details
            touch $STUB/down
            rm -f $STUB/issue; update "$details"
            has .TextBody "The run's jobs could not be read"
            has .TextBody "error: x"
            rm -f $STUB/down
            for STUB_MODE in no-ci-mail old-notifier; do
              export STUB_MODE
              before=$(posts)
              rm -f $STUB/issue; update "$details"
              [ $(posts) = $((before + 1)) ] || fail "$STUB_MODE: one mail"
              [ "$(mail .Subject)" = "$title" ] || fail "$STUB_MODE: $(mail .Subject)"
              [ "$(mail .TextBody)" = "Input update $run: gates failure."$'\n\n'"$details" ] || fail "$STUB_MODE: the text"
              [ "$(mail .HtmlBody)" = null ] || fail "$STUB_MODE: html"
            done
            touch $out
          '';
    };
}
