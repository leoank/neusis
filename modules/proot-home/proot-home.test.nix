# Tests for flake.homeModules.proot-home: a home behind a swapped $HOME in proot (ADR-0028).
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
            self.homeModules.proot-home
            extra
          ];
        };
      on = {
        neusis.proot-home = {
          enable = true;
          host = "box1";
          configName = "alice@box1";
          # in no lab, so where it updates from is said here
          autoUpdate.url = "https://github.com/example/fleet.git";
          storeDir = "/ssd/alice/store";
          proot = "/ssd/alice/bin/proot";
          nix = "/ssd/alice/bin/nix";
          stateDir = "/ssd/alice/state";
          nixCommandsDir = "/ssd/alice/nixcmds";
          bindBack = [
            ".ssh"
            ".config/nix"
          ];
          nixConfig = "substituters = https://cache.example";
          trustedPublicKeyFiles = [ "/home/alice/.config/nix/cache.pub" ];
        };
      };
      home = eval on;
      hd = home.home.homeDirectory; # /Users/alice on darwin, /home/alice elsewhere
      launcher = home.neusis.proot-home.launcherText;
      stub = home.neusis.proot-home.stubText;
      has = s: lib.hasInfix s launcher;
      unfilled = text: builtins.length (builtins.split "@[A-Za-z]+@" text) > 1;

      # the translator alone, on units shaped like home-manager's
      translate =
        names: units:
        import ./_files/dinit.nix {
          inherit
            lib
            names
            pkgs
            units
            ;
          home = "/home/alice";
          user = "alice";
          logDir = "/ssd/alice/state/log";
        };
      hmUnit = unit: service: {
        Unit = {
          Description = "x";
          Documentation = [ ];
          X-Restart-Triggers = [ ];
          X-SwitchMethod = null;
        }
        // unit;
        Service = {
          Environment = [ ];
        }
        // service;
        Install.WantedBy = [ "default.target" ];
      };
      # what a dinit service file says, without its comment and command (a store path)
      lines =
        text:
        lib.filter (l: l != "" && !(lib.hasPrefix "#" l) && !(lib.hasPrefix "command = " l)) (
          lib.splitString "\n" text
        );
    in
    {
      # Off, nothing is installed and activation is not guarded.
      test-disabled-changes-nothing = {
        expr =
          let
            off = eval { };
          in
          {
            launcher = off.home.activation ? neusisProotHomeLauncher;
            guard = off.home.activation ? neusisProotHomeGuard;
          };
        expected = {
          launcher = false;
          guard = false;
        };
      };

      # The swap: the store on /nix, the machine's home over $HOME, the real home's non-dot
      # entries, bindBack and the root bound back in (EXP-20261204-fb3e1p).
      test-launcher-binds-the-swap = {
        expr = {
          store = has ''b=(-b "$R:/nix" -b "$H/home:$HOME")'';
          back = has ''for x in "$HOME"/* ${hd}/.ssh ${hd}/.config/nix "${hd}/.neusis"; do'';
          dirs = has "H=${hd}/.neusis/hosts/box1 R=/ssd/alice/store P=/ssd/alice/bin/proot N=/ssd/alice/bin/nix C=/ssd/alice/nixcmds";
          switch = has "flake=\${2:-github:example/fleet}" && has ''sh "$flake" "alice@box1"'';
          nixConfig = has "substituters = https://cache.example";
          keys = has "k=$(cat /home/alice/.config/nix/cache.pub /dev/null";
          unfilled = unfilled launcher || unfilled stub;
        };
        expected = {
          store = true;
          back = true;
          dirs = true;
          switch = true;
          nixConfig = true;
          keys = true;
          unfilled = false;
        };
      };

      # The stub only runs a machine's launcher where one exists and it is not disabled; when
      # the launcher ends the shell ends too, unless `launcher exit` left its marker.
      test-stub-execs-only-an-installed-launcher = {
        expr = {
          path = lib.hasInfix "__nl=${hd}/.neusis/hosts/$__nh/bin/launcher" stub;
          guarded = lib.hasInfix ''if [ -x "$__nl" ] && [ ! -e "${hd}/.neusis/hosts/$__nh/disable" ]; then'' stub;
          interactiveOnly = lib.hasInfix "case $- in *i*) ;; *) return 0 ;; esac" stub;
          exitToBash = lib.hasInfix ''if [ -e "${hd}/.neusis/hosts/$__nh/exit.$$" ]; then'' stub;
          logoutOtherwise = lib.hasInfix "exit $__nr" stub;
          launcherExit = has '': >"$H/exit.$NEUSIS_STUB_PID" && kill -HUP "$PPID"'';
        };
        expected = {
          path = true;
          guarded = true;
          interactiveOnly = true;
          exitToBash = true;
          logoutOtherwise = true;
          launcherExit = true;
        };
      };

      # Activation never reaches the machine's real systemd (EXP-20261204-fb3e1p), refuses to
      # run outside the launcher, and writes the launcher and stub as plain files.
      test-activation = {
        expr = {
          reload = home.home.activation.reloadSystemd.data;
          guard = lib.hasInfix ''"''${NEUSIS_PROOT_HOME-}" != ${hd}/.neusis/hosts/box1 '' home.home.activation.neusisProotHomeGuard.data;
          guardFirst = lib.elem "writeBoundary" home.home.activation.neusisProotHomeGuard.before;
          installs = lib.hasInfix "${hd}/.neusis/hosts/box1/bin/launcher" home.home.activation.neusisProotHomeLauncher.data;
          stub = lib.hasInfix "${hd}/.neusis/bashrc" home.home.activation.neusisProotHomeLauncher.data;
          failed = t.failedAssertions home;
        };
        expected = {
          reload = "";
          guard = true;
          guardFirst = true;
          installs = true;
          stub = true;
          failed = [ ];
        };
      };

      # saarthi-node's shape (EXP-20261207-k9yf4e): one command, restart on failure after 5 s,
      # after agenix, which the launcher mounts before dinit starts.
      test-dinit-translates-a-daemon = {
        expr =
          let
            d = translate [ "node" ] {
              node =
                hmUnit
                  {
                    After = [ "agenix.service" ];
                    Wants = [ "agenix.service" ];
                  }
                  {
                    ExecStart = [ "/bin/node --home %h --sock %t/node.sock" ];
                    Restart = "on-failure";
                    RestartSec = 5;
                  };
            };
          in
          {
            inherit (d) problems;
            node = lines d.texts.node;
            boot = lines d.texts.boot;
          };
        expected = {
          problems = { };
          node = [
            "type = process"
            "restart = on-failure"
            "restart-delay = 5"
            "logfile = /ssd/alice/state/log/node.log"
          ];
          boot = [
            "type = internal"
            "waits-for = node"
          ];
        };
      };

      # systemd expands ${VAR} in a command wherever it stands, inside quotes too, which bash
      # does not: agenix's secret paths are ${XDG_RUNTIME_DIR}/agenix/<name>, and saarthi-node's
      # command is a quoted `bash -c`. Such a line is expanded at start, then parsed; others
      # are left to bash as they are.
      test-dinit-expands-variables-as-systemd = {
        expr =
          let
            d = translate [ "node" "prep" ] {
              node = hmUnit { } {
                ExecStart = "/bin/bash -c '/bin/node --token-file \${XDG_RUNTIME_DIR}/agenix/t --sock %t/s'";
              };
              prep = hmUnit { } {
                Type = "oneshot";
                ExecStart = "/bin/prep $HOME";
              };
            };
            last = text: lib.last (lines text);
          in
          {
            node = last d.scripts.node;
            nodeExpands = lib.hasInfix "_sd() {" d.scripts.node;
            prep = last d.scripts.prep;
            prepExpands = lib.hasInfix "_sd() {" d.scripts.prep;
          };
        expected = {
          node = "eval \"exec $(_sd '/bin/bash -c '\\''/bin/node --token-file \${XDG_RUNTIME_DIR}/agenix/t --sock \${XDG_RUNTIME_DIR}/s'\\''')\"";
          nodeExpands = true;
          prep = "/bin/prep $HOME";
          prepExpands = false;
        };
      };

      # A oneshot becomes a scripted service; dependencies between translated services keep
      # their kind; targets are dropped.
      test-dinit-translates-dependencies = {
        expr =
          let
            d = translate [ "prep" "app" ] {
              prep = hmUnit { } {
                Type = "oneshot";
                ExecStart = [
                  "/bin/a"
                  "/bin/b"
                ];
              };
              app =
                hmUnit
                  {
                    Requires = [ "prep.service" ];
                    After = [
                      "prep.service"
                      "network-online.target"
                    ];
                  }
                  {
                    ExecStart = "/bin/app";
                    Restart = "always";
                  };
            };
          in
          {
            inherit (d) problems;
            prep = lines d.texts.prep;
            app = lines d.texts.app;
          };
        expected = {
          problems = { };
          prep = [
            "type = scripted"
            "logfile = /ssd/alice/state/log/prep.log"
          ];
          app = [
            "type = process"
            "depends-on = prep"
            "after = prep"
            "restart = yes"
            "logfile = /ssd/alice/state/log/app.log"
          ];
        };
      };

      # Whatever does not map faithfully is reported, never dropped: atuin's socket-activated
      # daemon, notify services, unknown specifiers, command prefixes, units not translated.
      test-dinit-reports-what-it-cannot-translate = {
        expr =
          (translate [ "atuin" "notify" "missing" ] {
            atuin = hmUnit {
              Requires = [ "atuin.socket" ];
              After = [ "agenix.service" ];
            } { ExecStart = "-/bin/atuin daemon --name %n"; };
            notify = hmUnit { } {
              Type = "notify";
              ExecStart = "/bin/x";
              RestartSteps = 3;
            };
          }).problems;
        expected = {
          atuin = [
            "command prefix in `-/bin/atuin daemon --name %n` is not translated"
            "specifier %n is not translated"
            "depends on atuin.socket, which neither dinit nor the launcher runs"
          ];
          notify = [
            "Service.RestartSteps is not translated"
            "Type=notify is not translated"
          ];
          missing = [ "is not a systemd.user.services entry" ];
        };
      };

      # In the module: the launcher gets the services' directory and dinit, a command to talk
      # to it, and an untranslatable unit fails the evaluation.
      test-services-in-the-module = {
        expr =
          let
            h = eval {
              imports = [ on ];
              systemd.user.services.node = hmUnit { } { ExecStart = "/bin/node"; };
              neusis.proot-home.services = [ "node" ];
            };
          in
          {
            names = builtins.attrNames h.neusis.proot-home.dinitServices;
            dinitDir =
              builtins.length (
                builtins.split "DD=/nix/store/[a-z0-9]+-neusis-dinit-services DI=/nix/store/[a-z0-9]+-dinit-" h.neusis.proot-home.launcherText
              ) > 1;
            command = lib.elem "neusis-services" (map lib.getName h.home.packages);
            none = lib.hasInfix "DD= DI=" launcher;
          };
        expected = {
          names = [
            "boot"
            "node"
          ];
          dinitDir = true;
          command = true;
          none = true;
        };
      };

      # direnv keeps each project's layout on the machine's local disk, never .direnv/ in a
      # project on the shared home (nix-direnv reuses a cached shell without checking its
      # store paths exist); null leaves direnv's default.
      test-direnv-layouts-per-machine = {
        expr = {
          option = home.neusis.proot-home.direnvLayoutDir;
          stdlib = lib.hasInfix "direnv_layout_dir() {\n  echo /ssd/alice/state/direnv/\"\${PWD##*/}-$(printf %s \"$PWD\" |" home.programs.direnv.stdlib;
          off =
            (eval {
              imports = [ on ];
              neusis.proot-home.direnvLayoutDir = null;
            }).programs.direnv.stdlib;
        };
        expected = {
          option = "/ssd/alice/state/direnv";
          stdlib = true;
          off = "";
        };
      };

      # With a shared cache, `neusis-cache-push` pushes closures signed and marks only the
      # given paths (the prune keeps what they depend on), and `launcher switch` pushes each
      # new generation after activating it (EXP-20261209-ep4v62); without one, no command.
      test-cache-push = {
        expr =
          let
            h = eval {
              imports = [ on ];
              neusis.proot-home.cache = {
                url = "file:///flash/alice/cache";
                secretKeyFile = "/home/alice/.config/nix/cache.sec";
              };
            };
            cmd = lib.findFirst (p: lib.getName p == "neusis-cache-push") null h.home.packages;
            text = cmd.drvAttrs.text or (builtins.readFile "${cmd}/bin/neusis-cache-push");
          in
          {
            none = lib.any (p: lib.getName p == "neusis-cache-push") home.home.packages;
            command = cmd != null;
            signs = lib.hasInfix "nix copy --to 'file:///flash/alice/cache?compression=zstd&secret-key=/home/alice/.config/nix/cache.sec'" text;
            marksRoots = lib.hasInfix ''touch /flash/alice/cache/"''${h%%-*}.narinfo"'' text;
            switchPushes = has ''[ ! -x "$c" ] || "$c" "$g" || echo "neusis: the generation was not pushed to the cache" >&2'';
          };
        expected = {
          none = false;
          command = true;
          signs = true;
          marksRoots = true;
          switchPushes = true;
        };
      };

      # `launcher help` lists the commands, before any check that could fall back to bash.
      test-launcher-help = {
        expr = {
          help = has "  help | -h | --help)";
          lists = has "launcher exit             from the zsh an ssh login opened";
        };
        expected = {
          help = true;
          lists = true;
        };
      };

      # `launcher` on PATH inside the home, pointing at this machine's launcher outside the
      # store; from inside, it runs without a second proot and never starts or stops dinit
      # (it would run under that shell's proot), it only says the next login will.
      test-launcher-on-path-inside = {
        expr = {
          command = lib.elem "launcher" (map lib.getName home.home.packages);
          inside = has "inside=\${NEUSIS_PROOT_HOME:+1}";
          # no proot under proot: it stops at the first fork
          direct = has ''swap() { "$@"; }'' && has ''[ -n "$inside" ] && exec "$z" -l "$@"'';
          # a switch from outside hands its services step to the new launcher as outside
          switchOutside = has ''[ -n "$inside" ] || unset NEUSIS_PROOT_HOME'';
          guard = has "restart at your next login to box1";
        };
        expected = {
          command = true;
          inside = true;
          direct = true;
          switchOutside = true;
          guard = true;
        };
      };

      # `launcher tick` from cron (EXP-20261209-jygrnc): the launcher keeps its marked crontab
      # line, restarts services that are down, and with autoUpdate asks neusis update follow (inside
      # the swap) for the branch's head, or its testing branch's when on top of it, once a
      # listed signer signed it, and switches to it from outside (ADR-0031); off, no line, and
      # no neusis update follow in the launcher.
      test-tick-and-auto-update = {
        expr =
          let
            h = eval {
              imports = [ on ];
              neusis.proot-home = {
                tick.schedule = "*/5 * * * *";
                autoUpdate = {
                  branch = "deploy/canary";
                  testingBranch = "testing-box1";
                  signers = [
                    {
                      principal = "alice@example.org";
                      key = "ssh-ed25519 AAAA";
                    }
                  ];
                };
              };
            };
            l = h.neusis.proot-home.launcherText;
            pick = builtins.match ''.*  swap (/nix/store/[^ ]+) "\$@".*head=\$\(follow pick "\$S" "https://github.com/example/fleet.git" "deploy/canary" "testing-box1" "(/nix/store/[a-z0-9]+-neusis-allowed-signers)"\).*'' l;
          in
          {
            cronLine = lib.hasInfix ''want="*/5 * * * * $H/bin/launcher tick >>$S/log/tick.log 2>&1 # neusis-tick"'' l;
            ticks = lib.hasInfix "  tick)" l && lib.hasInfix "[ -z \"deploy/canary\" ] || update" l;
            follows = pick != null && lib.hasSuffix "/bin/neusis-update-follow" (lib.elemAt pick 0);
            signers =
              pick != null
              &&
                lib.elemAt pick 1
                == "${pkgs.writeText "neusis-allowed-signers" "alice@example.org ssh-ed25519 AAAA\n"}";
            records =
              lib.hasInfix "@follow@" l == false
              && lib.hasInfix ''done "$S" "$head" ok'' l
              && lib.hasInfix ''done "$S" "$head" failed'' l;
            switchesOutside = lib.hasInfix ''NEUSIS_PROOT_HOME= "$H/bin/launcher" switch "$flake"'' l;
            # from what it fetched itself: nix is not asked to read the repository
            fetches = lib.hasInfix ''flake=$(follow source "$S" "https://github.com/example/fleet.git" "$head")'' l;
            user = lib.hasInfix "export USER=\${USER:-$(id -un)}" l;
            # dinit, started by a tick, must not inherit the tick's lock
            lockNotInherited = lib.hasInfix "</dev/null >/dev/null 2>&1 9>&- &" l;
            offNoLine = lib.hasInfix ''[ -z "" ] || want='' launcher;
            offNoUpdate =
              lib.hasInfix "[ -z \"\" ] || update" launcher
              && !(lib.hasInfix "-neusis-update-follow/bin" launcher);
          };
        expected = {
          cronLine = true;
          ticks = true;
          follows = true;
          signers = true;
          records = true;
          switchesOutside = true;
          fetches = true;
          user = true;
          lockNotInherited = true;
          offNoLine = true;
          offNoUpdate = true;
        };
      };

      # A builder for the fleet (EXP-20261211-htkkp0): `launcher daemon` runs nix's daemon on
      # stdio in the swap, trusting its clients, and activation writes the wrapper the fleet
      # key is forced to; off, neither.
      test-build-server = {
        expr =
          let
            h = eval {
              imports = [ on ];
              neusis.proot-home.buildServer.enable = true;
            };
            act = h.home.activation.neusisProotHomeLauncher.data;
          in
          {
            daemon = has ''exec "$P" "''${b[@]}" "$N" daemon --stdio --force-trusted'';
            trustOverride = has "extra-experimental-features = daemon-trust-override";
            # never the fallback bash: its prompt would corrupt the protocol
            fails = has "switch | services | exit | tick | daemon) fail()";
            wrapper = lib.hasInfix "/ssd/alice/state/bin/nix-daemon-build" act;
            off = lib.hasInfix "nix-daemon-build" home.home.activation.neusisProotHomeLauncher.data;
          };
        expected = {
          daemon = true;
          trustOverride = true;
          fails = true;
          wrapper = true;
          off = false;
        };
      };

      test-auto-update-needs-signers = {
        expr =
          (eval {
            imports = [ on ];
            neusis.proot-home = {
              tick.schedule = "* * * * *";
              autoUpdate.branch = "main";
            };
          }).home.activation.neusisProotHomeLauncher.data;
        expectedError = {
          type = "ThrownError";
          msg = "neusis.proot-home.autoUpdate: needs tick.schedule and at least one signer";
        };
      };

      test-untranslatable-service-fails = {
        expr =
          (eval {
            imports = [ on ];
            systemd.user.services.n = hmUnit { } {
              Type = "forking";
              ExecStart = "/bin/n";
            };
            neusis.proot-home.services = [ "n" ];
          }).home.activation.neusisProotHomeLauncher.data;
        expectedError = {
          type = "ThrownError";
          msg = "neusis.proot-home.services: n: Type=forking is not translated";
        };
      };

      test-bind-back-paths-must-be-relative = {
        expr =
          (eval {
            imports = [ on ];
            neusis.proot-home.bindBack = lib.mkForce [ "/etc" ];
          }).home.activation.neusisProotHomeLauncher.data;
        expectedError = {
          type = "ThrownError";
          msg = "paths are relative to the home directory";
        };
      };
    }
    # the runner is a systemd unit on Linux only, and proot homes are only there
    // lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
      # A switch leaves the services running while a CI job runs in one of them, and only then.
      test-services-wait-for-a-job = {
        expr =
          let
            text =
              (eval {
                imports = [
                  on
                  self.homeModules.runner
                ];
                neusis.runner = {
                  enable = true;
                  url = "https://github.com/example/fleet";
                  name = "box1";
                };
                neusis.proot-home.services = lib.mkForce [ "neusis-runner" ];
              }).neusis.proot-home.launcherText;
          in
          {
            waits = lib.hasInfix ''/bin/neusis-runner busy" ] && swap /bin/sh -c "/nix/store/'' text;
            without = lib.hasInfix ''if [ -n "" ] && swap /bin/sh -c "" '' launcher;
          };
        expected = {
          waits = true;
          without = true;
        };
      };
    };
}
