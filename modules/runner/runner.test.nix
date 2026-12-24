# Tests for flake.homeModules.runner: GitHub's runners as services of an account, on Linux and on a
# Mac; and `neusis runner` against a runner's program that only says what it was asked.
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
            self.homeModules.runner
            extra
          ];
        };
      inherit (pkgs.stdenv.hostPlatform) isDarwin system;
      lab = {
        repo = {
          url = "ssh://git@github.com/example/fleet.git";
          deployKeyFile = null;
          knownHosts = "";
        };
        signers = [
          {
            principal = "alice@example.org";
            key = "ssh-ed25519 AAAA";
          }
        ];
      };
      serveOf =
        cfg:
        builtins.unsafeDiscardStringContext cfg.xdg.configFile."neusis/runner-serve".source.drvAttrs.text;
      on = eval {
        neusis.host.name = "box1";
        neusis.lab = lab;
        neusis.runner = {
          enable = true;
          count = 2;
        };
      };
      settings =
        builtins.unsafeDiscardStringContext
          on.xdg.configFile."neusis/runner".source.drvAttrs.text;
      # the machine's nix first, and one of the module's own for a machine without
      nixOn =
        path:
        builtins.match ".*:/run/current-system/sw/bin:.*:/nix/store/[^:]*-nix-[^:]*/bin:/usr/bin:.*" (
          builtins.unsafeDiscardStringContext path
        ) != null;
      urlOf =
        url:
        (eval {
          neusis.host.name = "box1";
          neusis.lab = lib.recursiveUpdate lab { repo.url = url; };
        }).neusis.runner.url;
    in
    {
      # As many services as jobs at a time, kept up. Each runs by a path that is the same after every
      # switch, so that no switch ends a job.
      test-a-service-for-each-runner = {
        expr =
          if isDarwin then
            lib.mapAttrs (_: a: {
              runs = lib.concatStringsSep " " a.config.ProgramArguments;
              keptUp = a.enable && a.config.KeepAlive && a.config.RunAtLoad;
            }) (lib.filterAttrs (n: _: lib.hasPrefix "neusis-runner" n) on.launchd.agents)
          else
            lib.mapAttrs (_: u: {
              runs = toString u.Service.ExecStart;
              keptUp = u.Install.WantedBy == [ "default.target" ] && u.Service.Restart == "always";
            }) (lib.filterAttrs (n: _: lib.hasPrefix "neusis-runner" n) on.systemd.user.services);
        expected =
          lib.mapAttrs
            (_: n: {
              runs = "${on.home.homeDirectory}/.config/neusis/runner-serve ${n}";
              keptUp = true;
            })
            {
              neusis-runner = "1";
              neusis-runner-2 = "2";
            };
      };

      # What that path is: the runner with the settings of this generation, a nix to be found, and for
      # the lab's repository a look at who signed the commit first, with the lab's key.
      test-what-a-service-runs = {
        expr = {
          nix = nixOn (serveOf on);
          signed = lib.hasInfix "ACTIONS_RUNNER_HOOK_JOB_STARTED=/nix/store/" (serveOf on);
          elsewhere = lib.hasInfix "ACTIONS_RUNNER_HOOK" (
            serveOf (eval {
              neusis.host.name = "box1";
              neusis.lab = lab;
              neusis.runner = {
                enable = true;
                url = "https://github.com/example/other";
              };
            })
          );
        };
        expected = {
          nix = true;
          signed = true;
          elsewhere = false;
        };
      };

      test-the-lab-says-whose-jobs = {
        expr = {
          inherit (on.neusis.runner) services;
          settings = lib.filter (l: !(lib.hasPrefix "LISTENER=" l)) (lib.splitString "\n" settings);
          command = t.hasPkg "neusis-runner" on.home.packages && on.neusis.cli.enable;
          failed = t.failedAssertions on;
        };
        expected = {
          services = [
            "neusis-runner"
            "neusis-runner-2"
          ];
          settings = [
            "COUNT=2"
            "LABELS=${system}"
            "NAME=box1"
            "STATE=${on.home.homeDirectory}/.local/state/neusis/runner"
            "URL=https://github.com/example/fleet"
            ""
          ];
          command = true;
          failed = [ ];
        };
      };

      test-a-repository-however-its-url-is-written = {
        expr = map urlOf [
          "https://github.com/example/fleet.git"
          "git@github.com:example/fleet.git"
          "ssh://git@github.com/example/fleet"
        ];
        expected = lib.genList (_: "https://github.com/example/fleet") 3;
      };

      test-a-repository-elsewhere-needs-a-url = {
        expr = urlOf "https://git.example.com/fleet.git";
        expectedError.msg = "neusis.runner.url: not set, and there is no lab with a repository on GitHub";
      };

      test-off-by-default = {
        expr =
          let
            off = eval { };
          in
          off.systemd.user.services ? neusis-runner || off.launchd.agents ? neusis-runner;
        expected = false;
      };
    }
    // lib.optionalAttrs (!isDarwin) {
      # dinit, which starts a proot home's services, translates the units as they are
      test-runs-where-there-is-no-systemd = {
        expr =
          (import ../proot-home/_files/dinit.nix {
            inherit lib pkgs;
            units = on.systemd.user.services;
            names = on.neusis.runner.services;
            home = "/home/alice";
            user = "alice";
            logDir = "/tmp";
          }).problems;
        expected = { };
      };
    };

  # T2: `neusis runner` with a stand-in for GitHub's program, which writes down how it was called,
  # and ends as the real one does, on SIGINT.
  perSystem =
    { config, pkgs, ... }:
    {
      # T2: job-started.sh against a repository with signed and unsigned commits
      checks.run-neusis-runner-job-started =
        pkgs.runCommand "run-neusis-runner-job-started"
          {
            nativeBuildInputs = [
              pkgs.git
              pkgs.jq
              pkgs.openssh
              pkgs.unixtools.ps
            ];
          }
          ''
            set -euo pipefail
            export HOME=$PWD GIT_AUTHOR_NAME=a GIT_AUTHOR_EMAIL=alice@example.org \
              GIT_COMMITTER_NAME=a GIT_COMMITTER_EMAIL=alice@example.org
            ssh-keygen -q -t ed25519 -N "" -f trusted
            ssh-keygen -q -t ed25519 -N "" -f stranger
            echo "alice@example.org namespaces=\"git\" $(cut -d' ' -f1,2 trusted.pub)" > signers
            git init -q -b main repo
            git -C repo config gpg.format ssh
            git -C repo config uploadpack.allowAnySHA1InWant true
            commit() { git -C repo "$@" --allow-empty -m x >&2; git -C repo rev-parse HEAD; }
            signed=$(commit -c user.signingkey="$PWD/trusted" commit -q -S)
            other=$(commit -c user.signingkey="$PWD/stranger" commit -q -S)
            unsigned=$(commit commit -q)
            export URL=file://$PWD/repo SIGNERS=$PWD/signers
            export REFUSE_WAIT=0
            # below a process with the name of the runner's, which goes on after the hook as that does
            started() {
              rm -f went-on
              GITHUB_SHA=$1 GITHUB_WORKFLOW_SHA=$2 ${pkgs.runtimeShell} -c \
                '${pkgs.runtimeShell} ${./job-started.sh}; touch went-on' Runner.Worker || true
              [ -e went-on ]
            }
            export GITHUB_EVENT_PATH=$PWD/event.json
            echo '{ "inputs": null }' > event.json
            started "$signed" "$signed" || { echo "FAIL: a signed commit was refused" >&2; exit 1; }
            for pair in "$unsigned $unsigned" "$other $other" "$signed $unsigned" "0123456789012345678901234567890123456789 $signed"; do
              if started $pair; then echo "FAIL: the job went on after $pair" >&2; exit 1; fi
            done
            echo '{ "inputs": { "inputs": "nixpkgs" } }' > event.json
            started "$signed" "$signed" || { echo "FAIL: a job started by hand was refused" >&2; exit 1; }
            echo '{ "inputs": { "ref": "main" } }' > event.json
            if started "$signed" "$signed"; then echo "FAIL: started by hand for a commit" >&2; exit 1; fi
            touch $out
          '';

      checks.run-neusis-runner =
        pkgs.runCommand "run-neusis-runner"
          {
            nativeBuildInputs = [ config.packages.neusis-runner ];
            listener = pkgs.writeShellScript "listener" ''
              echo "$(basename "$RUNNER_ROOT") home=$(basename "$HOME") token=''${ACTIONS_RUNNER_INPUT_TOKEN-} $*" >>"$CALLS"
              case $1 in
                configure) [ "$ACTIONS_RUNNER_INPUT_TOKEN" != wrong ] || exit 1
                           touch "$RUNNER_ROOT/.runner" "$RUNNER_ROOT/.credentials" ;;
                remove) rm "$RUNNER_ROOT/.runner" "$RUNNER_ROOT/.credentials" ;;
                run) trap 'echo "$(basename "$RUNNER_ROOT") ended by SIGINT" >>"$CALLS"; exit 0' INT
                     # a job, while there is a file called `job`
                     while :; do
                       if [ -e "$RUNNER_ROOT/job" ]; then ${pkgs.runtimeShell} -c 'while [ -e "$1" ]; do sleep 0.1; done' Runner.Worker "$RUNNER_ROOT/job"; fi
                       sleep 0.1
                     done ;;
              esac
            '';
          }
          ''
            set -euo pipefail
            export HOME=$PWD/account CALLS=$PWD/calls NEUSIS_RUNNER_WAIT=0.2 NEUSIS_RUNNER_CONFIG=$PWD/config
            mkdir "$HOME"; touch "$CALLS"
            cat >config <<EOF
            URL=https://github.com/example/fleet
            NAME=box1
            LABELS=x86_64-linux,kvm
            COUNT=2
            STATE=$PWD/state
            LISTENER=$listener
            EOF
            fail() { echo "FAIL: $*" >&2; cat "$CALLS" >&2; exit 1; }
            has() { grep -qF -- "$2" <<<"$1" || fail "no '$2' in: $1"; }
            within() { for _ in $(seq 100); do eval "$1" && return; sleep 0.1; done; fail "never: $1"; }

            has "$(neusis-runner --help)" "neusis runner register"
            if neusis-runner nonsense 2>/dev/null; then fail "an unknown command"; fi
            has "$(neusis-runner status)" "box1-2  not registered"

            # a service that is up before anyone has registered it waits
            export NEUSIS_RUNNER_SERVED=$PWD/served NEUSIS_RUNNER_CHECK=0.5
            ln -s /old served
            neusis-runner serve 1 2>/dev/null & serve=$!
            # what runs on would keep a failed build from ending
            trap 'kill "$serve" 2>/dev/null || true' EXIT
            sleep 0.5; kill -0 "$serve" || fail "serve did not wait"
            [ ! -s "$CALLS" ] || fail "called unregistered"

            # nor does it wait on as what a switch has replaced
            ln -sfn /newer served
            wait "$serve" || fail "a waiting serve ended with $?"
            neusis-runner serve 1 2>/dev/null & serve=$!

            if neusis-runner register </dev/null 2>/dev/null; then fail "registered without a token"; fi
            if echo wrong | neusis-runner register 2>/dev/null >&2; then fail "a refused registration passed"; fi
            : >"$CALLS"
            echo secret | neusis-runner register >/dev/null
            # each with a home of its own; the token is in the environment and in no argument
            has "$(cat "$CALLS")" "1 home=home token=secret configure --unattended --disableupdate --replace --url https://github.com/example/fleet --name box1 --labels x86_64-linux,kvm --work $PWD/state/1/work"
            has "$(cat "$CALLS")" "2 home=home token=secret configure --unattended --disableupdate --replace --url https://github.com/example/fleet --name box1-2 "
            [ "$(stat -c %a state/1)" = 700 ] || fail "others can read the credentials"

            # and then the one that waited takes jobs, without the token
            within '[[ "$(neusis-runner status)" == "box1  running  "* ]]'
            has "$(cat "$CALLS")" "1 home=home token= run --startuptype service"
            has "$(neusis-runner status)" "box1-2  registered, not running"

            # registering again leaves the one that runs alone, and renews the other
            : >"$CALLS"
            again=$(echo secret | neusis-runner register)
            has "$again" "box1: registered and running already"
            has "$again" "box1-2: registered; "
            if grep -q '^1 ' "$CALLS"; then fail "a running runner was registered again"; fi

            # a switch in the middle of a job: the job ends first, then the runner
            if neusis-runner busy; then fail "busy without a job"; fi
            touch state/1/job
            within 'neusis-runner busy'
            ln -sfn /new served
            sleep 1.5
            kill -0 "$serve" || fail "a switch ended a job"
            rm state/1/job
            wait "$serve" || fail "serve ended with $?"
            has "$(cat "$CALLS")" "1 ended by SIGINT"
            neusis-runner serve 1 2>/dev/null & serve=$!
            within '[[ "$(neusis-runner status)" == "box1  running  "* ]]'
            sleep 1.5; kill -0 "$serve" || fail "it ends without a switch"
            : >"$CALLS"

            # stopped as a service is
            kill -TERM "$serve"; wait "$serve" || fail "serve ended with $?"
            has "$(cat "$CALLS")" "1 ended by SIGINT"
            has "$(neusis-runner status)" "box1  registered, not running"

            echo secret | neusis-runner remove >/dev/null
            has "$(neusis-runner status)" "box1  not registered"
            touch $out
          '';
    };
}
