# Tests for flake.neusis.lib.autoUpdate (modules/lib/auto-update.nix):
# the deploy-group checks, group lookup and the allowed_signers render.
{ self, ... }:
{
  perSystem =
    { ... }:
    let
      au = self.neusis.lib.autoUpdate;

      # A group as the option type would complete it.
      group =
        hosts: extra:
        {
          machines = map (h: { hostname = h; }) hosts;
          after = null;
          soakHours = 0;
          pollPeriod = 60;
        }
        // extra;

      valid = {
        canary = group [ "a" ] { };
        stable =
          group
            [
              "b"
              "c"
            ]
            {
              after = "canary";
              soakHours = 24;
            };
      };
    in
    {
      tests.lib-auto-update = {
        test-valid-groups-have-no-problems = {
          expr = au.checkGroups valid;
          expected = [ ];
        };

        test-empty-groups-are-valid = {
          expr = au.checkGroups { };
          expected = [ ];
        };

        test-group-names-must-be-ref-safe = {
          expr = au.checkGroups {
            Canary = group [ ] { };
            "with/slash" = group [ ] { };
            ok-1 = group [ ] { };
          };
          expected = [
            "deploy group `Canary`: name must match [a-z0-9][a-z0-9-]*"
            "deploy group `with/slash`: name must match [a-z0-9][a-z0-9-]*"
          ];
        };

        test-a-machine-in-two-groups-is-rejected = {
          expr = au.checkGroups {
            one = group [ "a" ] { };
            two = group [
              "a"
              "b"
            ] { };
          };
          expected = [ "machine `a` is in more than one deploy group: one, two" ];
        };

        test-after-must-name-a-group = {
          expr = au.checkGroups { stable = group [ ] { after = "canary"; }; };
          expected = [ "deploy group `stable`: `after` names unknown group `canary`" ];
        };

        test-after-loops-are-rejected = {
          expr = au.checkGroups {
            a = group [ ] { after = "b"; };
            b = group [ ] { after = "a"; };
            self-loop = group [ ] { after = "self-loop"; };
          };
          expected = [
            "deploy group `a`: `after` chain loops back to itself"
            "deploy group `b`: `after` chain loops back to itself"
            "deploy group `self-loop`: `after` chain loops back to itself"
          ];
        };

        test-soak-needs-after = {
          expr = au.checkGroups { canary = group [ ] { soakHours = 6; }; };
          expected = [ "deploy group `canary`: `soakHours` needs `after`" ];
        };

        test-group-of-a-host = {
          expr = {
            a = au.groupOf valid "a";
            c = au.groupOf valid "c";
            none = au.groupOf valid "nobody";
          };
          expected = {
            a = "canary";
            c = "stable";
            none = null;
          };
        };

        test-ci-matrix-lists-system-and-home-checks = {
          expr = au.ciMatrix {
            groups = {
              canary = group [ ] { } // {
                machines = [
                  {
                    hostname = "a";
                    system = "x86_64-linux";
                  }
                ];
              };
              stable = group [ ] { } // {
                machines = [
                  {
                    hostname = "b";
                    system = "aarch64-darwin";
                  }
                ];
              };
            };
            checks = {
              x86_64-linux = {
                nixos-a = null;
                "home-alice@a" = null;
                "home-bob@ab" = null;
                pkg-x = null;
              };
              aarch64-darwin = {
                darwin-b = null;
                "home-alice@b" = null;
              };
            };
          };
          expected = [
            {
              host = "a";
              group = "canary";
              system = "x86_64-linux";
              checks = [
                "home-alice@a"
                "nixos-a"
              ];
            }
            {
              host = "b";
              group = "stable";
              system = "aarch64-darwin";
              checks = [
                "darwin-b"
                "home-alice@b"
              ];
            }
          ];
        };

        # A group with `ci = false` gets no matrix entry, and needs no checks.
        test-ci-matrix-skips-groups-out-of-ci = {
          expr = au.ciMatrix {
            groups = {
              canary = group [ ] { } // {
                machines = [
                  {
                    hostname = "a";
                    system = "x86_64-linux";
                  }
                ];
              };
              live = group [ ] { ci = false; } // {
                machines = [
                  {
                    hostname = "l";
                    system = "aarch64-linux";
                  }
                ];
              };
            };
            checks.x86_64-linux.nixos-a = null;
          };
          expected = [
            {
              host = "a";
              group = "canary";
              system = "x86_64-linux";
              checks = [ "nixos-a" ];
            }
          ];
        };

        test-not-in-ci-lists-hosts-of-ci-false-groups = {
          expr = au.notInCi {
            lab1 = {
              canary = group [ "a" ] { };
              live = group [ "l" ] { ci = false; };
            };
            lab2.other = group [
              "m"
              "n"
            ] { ci = false; };
          };
          expected = [
            "l"
            "m"
            "n"
          ];
        };

        # `notInCi` drops one member from the matrix; the group keeps the rest.
        test-ci-matrix-skips-members-not-in-ci = {
          expr = au.ciMatrix {
            groups.canary = group [ ] { } // {
              machines = [
                {
                  hostname = "a";
                  system = "x86_64-linux";
                }
                {
                  hostname = "l";
                  system = "aarch64-linux";
                }
              ];
              notInCi = [ { hostname = "l"; } ];
            };
            checks.x86_64-linux.nixos-a = null;
          };
          expected = [
            {
              host = "a";
              group = "canary";
              system = "x86_64-linux";
              checks = [ "nixos-a" ];
            }
          ];
        };

        test-not-in-ci-lists-not-in-ci-members = {
          expr = au.notInCi {
            lab1.canary = group [
              "a"
              "l"
            ] { notInCi = [ { hostname = "l"; } ]; };
          };
          expected = [ "l" ];
        };

        test-not-in-ci-must-name-a-member = {
          expr = au.checkGroups {
            canary = group [ "a" ] { notInCi = [ { hostname = "x"; } ]; };
          };
          expected = [ "deploy group `canary`: `notInCi` names `x`, which is not in its machines" ];
        };

        # A member without a system check would silently skip its gate.
        test-ci-matrix-needs-the-system-check = {
          expr = au.ciMatrix {
            groups.canary = group [ ] { } // {
              machines = [
                {
                  hostname = "a";
                  system = "x86_64-linux";
                }
              ];
            };
            checks.x86_64-linux = { };
          };
          expectedError.type = "ThrownError";
        };

        test-allowed-signers-render = {
          expr = au.allowedSigners [
            {
              principal = "alice@example.com";
              key = "ssh-ed25519 AAAA1";
            }
            {
              principal = "bot@example.com";
              key = "ssh-ed25519 AAAA2";
            }
          ];
          expected = ''
            alice@example.com namespaces="git" ssh-ed25519 AAAA1
            bot@example.com namespaces="git" ssh-ed25519 AAAA2
          '';
        };
      };
    };
}
