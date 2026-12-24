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
      on = eval {
        neusis.host.name = "box1";
        neusis.lab.repo.url = "ssh://git@github.com/example/fleet.git";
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
          neusis.lab.repo.url = url;
        }).neusis.runner.url;
    in
    {
      # As many services as jobs at a time, kept up, each running its own runner with the settings
      # of this generation; and nothing that a switch would end a job by, where that can be said.
      test-a-service-for-each-runner = {
        expr =
          if isDarwin then
            lib.mapAttrs (_: a: {
              inherit (a) enable;
              serves = lib.drop 1 a.config.ProgramArguments;
              keptUp = a.config.KeepAlive && a.config.RunAtLoad;
              nix = nixOn a.config.EnvironmentVariables.PATH;
            }) (lib.filterAttrs (n: _: lib.hasPrefix "neusis-runner" n) on.launchd.agents)
          else
            lib.mapAttrs (_: u: {
              enable = u.Install.WantedBy == [ "default.target" ] && u.Unit.X-RestartIfChanged == false;
              serves = lib.drop 1 (lib.splitString " " (toString u.Service.ExecStart));
              keptUp = u.Service.Restart == "always";
              nix = lib.any nixOn u.Service.Environment;
            }) (lib.filterAttrs (n: _: lib.hasPrefix "neusis-runner" n) on.systemd.user.services);
        expected =
          lib.mapAttrs
            (_: n: {
              enable = true;
              serves = [
                "serve"
                n
              ];
              keptUp = true;
              nix = true;
            })
            {
              neusis-runner = "1";
              neusis-runner-2 = "2";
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
                     while :; do sleep 0.1; done ;;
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
            neusis-runner serve 1 2>/dev/null & serve=$!
            # what runs on would keep a failed build from ending
            trap 'kill "$serve" 2>/dev/null || true' EXIT
            sleep 0.5; kill -0 "$serve" || fail "serve did not wait"
            [ ! -s "$CALLS" ] || fail "called unregistered"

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
