# Tests for the access model (_access.nix, accounts.nix; ADR-0042): the decisions over made-up
# labs, among them the cases EXP-20261222-s1waj4 found unhandled by roles (two bindings for one
# user on one machine, a forbid over a permit, a user permitted on one machine of a lab and not
# another), the accounts that come out of them, and what is refused.
{ ... }:
{
  tests =
    { t, lib, ... }:
    let
      f = t.fixtures;
      access = f.accessFleet.neusis.lib.access;
      machine = n: f.accessFleet.nixosConfigurations.${n}.config;

      labWith =
        change:
        t.eval.fleet {
          inherit (f) users;
          labs.lab = lib.recursiveUpdate f.lab change;
        };
      problems = change: (labWith { access = change; }).neusis.lib.labs.problems;
      failures = change: t.failedAssertions (labWith change).nixosConfigurations.fixture.config;
    in
    {
      # Who can do what where, whole. box and srv are of lab one, lone of lab two.
      test-matrix = {
        expr = access.matrix;
        expected = {
          box = {
            alice = [
              "login"
              "sudo"
              "containers"
            ];
            # guest on the lab and member on this machine: the union
            bob = [
              "login"
              "containers"
            ];
            # a member, but for `login`
            carol = [ "containers" ];
          };
          srv = {
            alice = [
              "login"
              "sudo"
              "containers"
            ];
            bob = [ "login" ];
            carol = [ "containers" ];
          };
          lone = {
            bob = [
              "login"
              "sudo"
            ];
            # a guest whose login is taken there: an account, and nothing it may do
            carol = [ ];
          };
        };
      };

      test-explain-names-the-statements = {
        expr = {
          carol = lib.mapAttrs (_: v: if lib.isList v then builtins.length v else v) (
            access.explain "carol" "login" "box"
          );
          nobody = access.decide "alice" "login" "lone";
        };
        expected = {
          carol = {
            allowed = false;
            permits = 1;
            forbids = 1;
          };
          nobody = false;
        };
      };

      # Groups follow the permissions, and only groups the machine has: `containers` names
      # podman and docker, and box has podman.
      test-accounts-have-the-groups-the-machine-has = {
        expr = lib.genAttrs [ "alice" "bob" "carol" ] (u: (machine "box").users.users.${u}.extraGroups);
        expected = {
          alice = [
            "wheel"
            "podman"
          ];
          bob = [ "podman" ];
          carol = [ "podman" ];
        };
      };

      test-no-account-without-a-binding = {
        expr = (machine "lone").users.users ? alice;
        expected = false;
      };

      # A forbidden login closes the account and keeps it.
      test-a-forbidden-login-closes-the-account = {
        expr =
          let
            u = (machine "box").users.users.carol;
          in
          {
            shell = lib.hasSuffix "/bin/nologin" (toString u.shell);
            inherit (u)
              hashedPassword
              hashedPasswordFile
              isNormalUser
              expires
              ;
            # she has a key
            keys = u.openssh.authorizedKeys.keyFiles;
          };
        expected = {
          shell = true;
          hashedPassword = "!";
          hashedPasswordFile = null;
          isNormalUser = true;
          expires = "1970-01-02";
          keys = [ ];
        };
      };

      test-nix-trust-is-a-permission = {
        expr =
          (labWith {
            access.roles.admin = f.lab.access.roles.admin ++ [ "nix-trusted" ];
            machines.fixture.module = {
              imports = [ f.lab.machines.fixture.module ];
              neusis.nix.enable = true;
            };
          }).nixosConfigurations.fixture.config.nix.settings.trusted-users;
        expected = [
          "root"
          "alice"
        ];
      };

      # ---- what is refused

      test-unknown-names-are-refused = {
        expr = problems {
          bindings = [
            {
              users = [ "dave" ];
              role = "admin";
            }
            {
              users = [ "alice" ];
              role = "root";
              machines = [ "nowhere" ];
            }
          ];
          forbids = [
            {
              users = [ "bob" ];
              permission = "fly";
            }
          ];
        };
        expected = [
          "lab `lab`: a binding names the user `dave`, who is not in flake.neusis.users"
          "lab `lab`: a binding names the machine `nowhere`, which the lab does not have"
          "lab `lab`: a binding names the role `root`, which the lab does not have"
          "lab `lab`: a forbid names the permission `fly`, which no role of the lab has"
        ];
      };

      test-a-permission-no-module-declares-is-refused = {
        expr = failures { access.roles.admin = f.lab.access.roles.admin ++ [ "fly" ]; };
        expected = [ "neusis: lab `lab` gives permissions `fixture` knows nothing about: fly" ];
      };

      test-every-machine-needs-an-administrator = {
        expr = failures { access.roles.admin = [ "login" ]; };
        expected = [
          "neusis: nobody may both `login` and `sudo` on `fixture`: the access of lab `lab` leaves it without an administrator"
        ];
      };

      test-login-needs-a-way-in = {
        expr = failures { secrets.initialHashedPassword = null; };
        expected = [
          "neusis: `login` on `fixture` without a way in: alice, bob. Give them `sshKeys`, or the lab `lab` a `secrets.initialHashedPassword`"
        ];
      };

      # Another administrator is left: a warning. None is left: refused.
      test-an-administrator-locked-out-is-reported = {
        expr =
          let
            forbids = [
              {
                users = [ "alice" ];
                permission = "login";
              }
            ];
          in
          {
            warned =
              (labWith {
                access = {
                  inherit forbids;
                  bindings = f.lab.access.bindings ++ [
                    {
                      users = [ "bob" ];
                      role = "admin";
                    }
                  ];
                };
              }).nixosConfigurations.fixture.config.warnings;
            alone = failures { access = { inherit forbids; }; };
          };
        expected = {
          warned = [ "neusis: on `fixture` a forbid keeps an administrator from logging in: alice" ];
          alone = [
            "neusis: nobody may both `login` and `sudo` on `fixture`: the access of lab `lab` leaves it without an administrator"
          ];
        };
      };

      # With keys and no password a new machine lets the administrator in and never to root.
      test-sudo-needs-a-password-or-to-ask-for-none = {
        expr =
          let
            keysOnly = sudo: {
              secrets.initialHashedPassword = null;
              machines.fixture.module = {
                imports = [ f.lab.machines.fixture.module ];
                security.sudo.wheelNeedsPassword = sudo;
              };
            };
            withKeys =
              change:
              t.failedAssertions
                (t.eval.fleet {
                  users = lib.mapAttrs (_: u: u // { sshKeys = [ f.placeholder ]; }) f.users;
                  labs.lab = lib.recursiveUpdate f.lab change;
                }).nixosConfigurations.fixture.config;
          in
          {
            asks = withKeys (keysOnly true);
            askingNobody = withKeys (keysOnly false);
          };
        expected = {
          asks = [
            "neusis: `sudo` on `fixture` asks for a password, and no administrator has one: alice. Give the lab `lab` a `secrets.initialHashedPassword`, or set `security.sudo.wheelNeedsPassword = false` there"
          ];
          askingNobody = [ ];
        };
      };

      # Two users of one username would be one account: a forbid on one would close nothing.
      test-one-account-has-one-user = {
        expr =
          (t.eval.fleet {
            users = f.users // {
              guest = {
                fullName = "Guest";
                username = "alice";
              };
            };
            labs.lab = lib.recursiveUpdate f.lab {
              access.bindings = f.lab.access.bindings ++ [
                {
                  users = [ "guest" ];
                  role = "regular";
                }
              ];
            };
          }).neusis.lib.labs.problems;
        expected = [
          "lab `lab`: the users `alice` and `guest` are one account, `alice`, on `fixture`"
          "lab `lab`: the users `alice` and `guest` are one account, `alice`, on `fixture-darwin`"
        ];
      };
    };
}
