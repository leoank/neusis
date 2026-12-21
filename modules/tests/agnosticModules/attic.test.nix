# Tests for flake.agnosticModules.attic: the cache as a substituter, and pushing with
# watch-store on NixOS and the post-build-hook on darwin (EXP-20261218-gj3pqx).
{ self, ... }:
{
  perSystem =
    { lib, ... }:
    let
      t = self.neusis.lib.tests;
      key = "neusis:GYg4amFnhei6QLAPrxwyiD3JDPehvSL8ankoWzoJiPw=";
      attic = push: {
        neusis.services.attic = {
          enable = true;
          endpoint = "http://spirit:8080";
          publicKey = key;
          push = {
            enable = push;
            tokenFile = "/run/agenix/atticToken";
          };
        };
      };
      darwinWith =
        push:
        t.evalDarwin {
          modules = [
            self.darwinModules.attic
            (attic push)
          ];
        };
      nixosWith =
        push:
        t.evalNixos {
          modules = [
            self.nixosModules.attic
            (attic push)
          ];
        };

      substituter = cfg: {
        cache = builtins.elem "http://spirit:8080/neusis" cfg.nix.settings.substituters;
        trusted = builtins.elem key cfg.nix.settings.trusted-public-keys;
        inherit (cfg.nix.settings) fallback connect-timeout;
        failed = t.failedAssertions cfg;
      };
      asSubstituter = {
        cache = true;
        trusted = true;
        fallback = true;
        connect-timeout = 5;
        failed = [ ];
      };
    in
    {
      tests.agnostic-attic = {
        test-substituter-on-both = {
          expr = {
            darwin = substituter (darwinWith false);
            nixos = substituter (nixosWith false);
          };
          expected = {
            darwin = asSubstituter;
            nixos = asSubstituter;
          };
        };

        test-no-push-by-default = {
          expr = {
            darwinHook = (darwinWith false).nix.settings ? post-build-hook;
            nixosWatch = (nixosWith false).systemd.services ? attic-watch-store;
          };
          expected = {
            darwinHook = false;
            nixosWatch = false;
          };
        };

        test-nixos-pushes-with-watch-store = {
          expr =
            let
              s = (nixosWith true).systemd.services.attic-watch-store;
            in
            {
              watches = lib.hasSuffix "/bin/attic watch-store neusis:neusis" s.serviceConfig.ExecStart;
              config = lib.hasSuffix "-config.toml" s.environment.XDG_CONFIG_HOME;
              wantedBy = s.wantedBy;
              hook = (nixosWith true).nix.settings ? post-build-hook;
            };
          expected = {
            watches = true;
            config = true;
            wantedBy = [ "multi-user.target" ];
            hook = false;
          };
        };

        test-darwin-pushes-with-the-post-build-hook = {
          expr =
            let
              cfg = darwinWith true;
            in
            {
              hook = lib.hasInfix "neusis-attic-push" cfg.nix.settings.post-build-hook;
              watch = cfg.launchd.daemons ? attic-watch-store;
            };
          expected = {
            hook = true;
            watch = false;
          };
        };

        test-disabled-sets-nothing = {
          expr =
            builtins.elem "http://spirit:8080/neusis"
              (t.evalDarwin { modules = [ self.darwinModules.attic ]; }).nix.settings.substituters;
          expected = false;
        };
      };
    };
}
