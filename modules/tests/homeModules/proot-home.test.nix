# Tests for flake.homeModules.proot-home: a home behind a swapped $HOME in proot (ADR-0028).
{ self, ... }:
{
  perSystem =
    { lib, testPkgs, ... }:
    let
      t = self.neusis.lib.tests;
      eval =
        extra:
        t.evalHm {
          pkgs = testPkgs;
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
          storeDir = "/ssd/alice/store";
          proot = "/ssd/alice/bin/proot";
          nix = "/ssd/alice/bin/nix";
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
    in
    {
      tests.hm-proot-home = {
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
            switch = has ''sh "''${2:-github:leoank/neusis}" "alice@box1"'';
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

        # The stub only execs a machine's launcher where one exists and it is not disabled.
        test-stub-execs-only-an-installed-launcher = {
          expr = {
            path = lib.hasInfix "__nl=${hd}/.neusis/hosts/$__nh/bin/launcher" stub;
            guarded = lib.hasInfix ''if [ -x "$__nl" ] && [ ! -e "${hd}/.neusis/hosts/$__nh/disable" ]; then'' stub;
            interactiveOnly = lib.hasInfix "case $- in *i*) ;; *) return 0 ;; esac" stub;
          };
          expected = {
            path = true;
            guarded = true;
            interactiveOnly = true;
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
      };
    };
}
