# The accounts of a machine in a lab, from what the lab's `access` lets each user do there
# (ADR-0042), and the catalogue that says what a permission means on a machine.
#
# A capability that gives people something declares its permission in
# `neusis.access.permissions`; a role is a list of their names. A user has an account where a
# binding names them, with the groups of the permissions they hold, of those groups the ones the
# machine really has. On darwin an account is its description, home, keys and shell: nix-darwin
# manages no groups here.
{ self, ... }:
{
  flake.systemModules.accounts =
    {
      _class,
      config,
      options,
      lib,
      pkgs,
      ...
    }:
    let
      lab = config.neusis.lab;
      host = config.neusis.host;
      accounts = if lab == null then [ ] else lab.accounts;
      catalogue = config.neusis.access.permissions;

      may = permission: a: lib.elem permission a.permissions;
      password = if lab == null || lab.secrets == null then null else lab.secrets.initialHashedPassword;

      groupsOf =
        a:
        lib.filter (g: config.users.groups ? ${g}) (
          lib.concatMap (p: catalogue.${p}.groups or [ ]) a.permissions
        );

      unknown = lib.filter (p: !(catalogue ? ${p})) (
        lib.unique (lib.concatMap (a: a.permissions) accounts)
      );
      noWayIn = lib.filter (a: may "login" a && a.user.sshKeys == [ ] && password == null) accounts;
      # who a binding makes an administrator here and a forbid keeps from logging in
      lockedOut = lib.filter (a: may "sudo" a && !(may "login" a)) accounts;
      names = lib.concatMapStringsSep ", " (a: a.name);
    in
    {
      imports = [ self.systemModules.context ];

      options.neusis.access.permissions = lib.mkOption {
        default = { };
        description = ''
          What each permission a role can have means on this machine. A capability declares its
          own, whether or not it is enabled.
        '';
        type = lib.types.attrsOf (
          lib.types.submodule {
            options = {
              description = lib.mkOption {
                type = lib.types.str;
                description = "What holding it lets a user do.";
              };
              groups = lib.mkOption {
                type = lib.types.listOf lib.types.str;
                default = [ ];
                description = "Groups its holders are in, where the machine has them. NixOS only.";
              };
            };
          }
        );
      };

      config = lib.mkMerge [
        {
          neusis.access.permissions = {
            login.description = "log in; without it the account is closed, its data kept";
            sudo = {
              description = "administer the machine";
              groups = [ "wheel" ];
            };
            input = {
              description = "read input devices";
              groups = [ "input" ];
            };
            network = {
              description = "change the network settings";
              groups = [ "networkmanager" ];
            };
          };
        }

        (lib.mkIf (lab != null) {
          assertions = [
            {
              assertion = unknown == [ ];
              message = "neusis: lab `${lab.name}` gives permissions `${host.name}` knows nothing about: ${lib.concatStringsSep ", " unknown}";
            }
            {
              assertion = lib.any (may "sudo") accounts;
              message = "neusis: nobody may `sudo` on `${host.name}`: the access of lab `${lab.name}` leaves it without an administrator";
            }
            {
              assertion = _class == "darwin" || noWayIn == [ ];
              message = "neusis: `login` on `${host.name}` without a way in: ${names noWayIn}. Give them `sshKeys`, or the lab `${lab.name}` a `secrets.initialHashedPassword`";
            }
          ];
          warnings = lib.optional (
            lockedOut != [ ]
          ) "neusis: on `${host.name}` a forbid keeps an administrator from logging in: ${names lockedOut}";

          users.users = lib.listToAttrs (
            map (
              a:
              lib.nameValuePair a.user.username (
                {
                  description = a.user.fullName;
                  openssh.authorizedKeys.keyFiles = a.user.sshKeys;
                  shell =
                    if may "login" a then
                      pkgs.${a.user.shell}
                    else if _class == "darwin" then
                      "/usr/bin/false"
                    else
                      "${pkgs.shadow}/bin/nologin";
                }
                # nix-darwin gives `home` no default, and home-manager reads it
                // lib.optionalAttrs (_class == "darwin") { home = "/Users/${a.user.username}"; }
                // lib.optionalAttrs (_class == "nixos") (
                  {
                    isNormalUser = true;
                    extraGroups = groupsOf a;
                  }
                  // (
                    if !(may "login" a) then
                      { hashedPassword = "!"; }
                    else
                      lib.optionalAttrs (password != null) {
                        hashedPasswordFile = config.age.secrets.commonInitialHashedPassword.path;
                      }
                  )
                )
              )
            ) accounts
          );
        })

        (lib.optionalAttrs (_class == "nixos" && options ? age) (
          lib.mkIf (password != null && lib.any (may "login") accounts) {
            age.secrets.commonInitialHashedPassword.rekeyFile = password;
          }
        ))
      ];
    };
}
