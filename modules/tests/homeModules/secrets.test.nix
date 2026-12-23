# Tests for flake.homeModules.secrets: agenix-rekey for a home, with the
# rekeyed store under secrets/rekeyed/hm/<username>.
{ self, ... }:
{
  perSystem =
    { lib, testPkgs, ... }:
    let
      t = self.neusis.lib.tests;
      f = t.fixtures;
      secrets =
        extra:
        t.evalHm {
          pkgs = testPkgs;
          modules = [
            self.homeModules.secrets
            {
              neusis.secrets = {
                enable = true;
                storageBaseDir = /tmp/consumer/secrets/rekeyed;
                userPubkey = f.hostPubkey;
                masterIdentities = [
                  {
                    identity = "/Users/alice/.ssh/id_ed25519";
                    pubkey = f.hostPubkey;
                  }
                ];
              }
              // extra;
            }
          ];
        };
      home = secrets { };
    in
    {
      tests.hm-secrets = {
        test-enable-wires-agenix-rekey-for-the-user = {
          expr = {
            hostPubkey = home.age.rekey.hostPubkey;
            masters = map (m: m.pubkey) home.age.rekey.masterIdentities;
            mode = home.age.rekey.storageMode;
            dir = lib.hasSuffix "/secrets/rekeyed/hm/alice" (toString home.age.rekey.localStorageDir);
            failed = t.failedAssertions home;
          };
          expected = {
            hostPubkey = f.hostPubkey;
            masters = [ f.hostPubkey ];
            mode = "local";
            dir = true;
            failed = [ ];
          };
        };

        test-secret-paths-resolve-under-agenix-runtime-dir = {
          expr =
            let
              cfg = secrets { } // { };
              withSecret = t.evalHm {
                pkgs = testPkgs;
                modules = [
                  self.homeModules.secrets
                  {
                    neusis.secrets = {
                      enable = true;
                      userPubkey = f.hostPubkey;
                      masterIdentities = [
                        {
                          identity = "/Users/alice/.ssh/id_ed25519";
                          pubkey = f.hostPubkey;
                        }
                      ];
                    };
                    age.secrets.token.rekeyFile = ../../testing/_fixtures/placeholder.age;
                  }
                ];
              };
            in
            {
              names = builtins.attrNames withSecret.age.secrets;
              path = lib.hasSuffix "/token" withSecret.age.secrets.token.path;
              unused = cfg.neusis.secrets.enable;
            };
          expected = {
            names = [ "token" ];
            path = true;
            unused = true;
          };
        };

        # On darwin agenix's agent restarts only on failure and clears
        # unfinished generations before its mount script runs
        # (EXP-20261124-g1ym5w); elsewhere it is left as agenix ships it.
        test-darwin-agenix-agent-runs-once-and-clears-unfinished-generations = {
          expr =
            let
              withSecret = t.evalHm {
                pkgs = testPkgs;
                modules = [
                  self.homeModules.secrets
                  {
                    neusis.secrets = {
                      enable = true;
                      storageBaseDir = /tmp/consumer/secrets/rekeyed;
                      userPubkey = f.hostPubkey;
                      masterIdentities = [
                        {
                          identity = "/Users/alice/.ssh/id_ed25519";
                          pubkey = f.hostPubkey;
                        }
                      ];
                    };
                    # A plain agenix file: a rekeyFile would need a rekeyed copy for alice.
                    age.secrets.token.file = ../../testing/_fixtures/placeholder.age;
                  }
                ];
              };
              agent = withSecret.launchd.agents.activate-agenix.config;
              args = agent.ProgramArguments;
            in
            {
              keepAlive = lib.filterAttrs (_: v: v != null) agent.KeepAlive;
              wrapped =
                builtins.length args == 4
                &&
                  lib.take 2 args == [
                    "/bin/sh"
                    "-c"
                  ];
              clears = lib.hasInfix ''rm -rf "$g"'' (lib.head (lib.drop 2 args ++ [ "" ]));
              thenScript = lib.hasSuffix "agenix-home-manager-mount-secrets" (lib.last args);
            };
          expected =
            if testPkgs.stdenv.hostPlatform.isDarwin then
              {
                keepAlive = {
                  SuccessfulExit = false;
                };
                wrapped = true;
                clears = true;
                thenScript = true;
              }
            else
              {
                keepAlive = {
                  Crashed = false;
                  SuccessfulExit = false;
                };
                wrapped = false;
                clears = false;
                thenScript = true;
              };
        };

        # On darwin the secrets live in ~/.config/agenix{,.d}, out of reach of macOS's
        # $TMPDIR cleaner (EXP-20261202-kw4ca5); on Linux agenix's $XDG_RUNTIME_DIR default stays.
        test-darwin-secrets-live-outside-tmpdir = {
          expr = {
            dir = home.age.secretsDir;
            mount = home.age.secretsMountPoint;
          };
          expected =
            if testPkgs.stdenv.hostPlatform.isDarwin then
              {
                dir = "${home.xdg.configHome}/agenix";
                mount = "${home.xdg.configHome}/agenix.d";
              }
            else
              {
                dir = "\${XDG_RUNTIME_DIR}/agenix";
                mount = "\${XDG_RUNTIME_DIR}/agenix.d";
              };
        };

        # agenix-rekey asserts a master identity once loaded, whatever `enable` says; given one
        # directly, the module itself sets nothing until it is enabled.
        test-disabled-sets-nothing = {
          expr =
            let
              cfg = t.evalHm {
                pkgs = testPkgs;
                modules = [
                  self.homeModules.secrets
                  { age.rekey.masterIdentities = [ "/Users/alice/.ssh/id_ed25519" ]; }
                ];
              };
            in
            {
              enable = cfg.neusis.secrets.enable;
              secrets = builtins.attrNames cfg.age.secrets;
            };
          expected = {
            enable = false;
            secrets = [ ];
          };
        };

        # No default storage dir: one would point into neusis's own source.
        test-storage-base-dir-has-no-default = {
          expr =
            toString
              (t.evalHm {
                pkgs = testPkgs;
                modules = [
                  self.homeModules.secrets
                  {
                    neusis.secrets = {
                      enable = true;
                      userPubkey = f.hostPubkey;
                      masterIdentities = [ "/Users/alice/.ssh/id_ed25519" ];
                    };
                  }
                ];
              }).age.rekey.localStorageDir;
          expectedError = {
            type = "ThrownError";
            msg = "storageBaseDir";
          };
        };
      };
    };
}
