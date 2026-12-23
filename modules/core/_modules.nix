# Module lists: what a machine or a home is made of, the second layer of the lib (ADR-0043).
# Each function returns `[ module … ]` for whoever evaluates it: the evaluators (_build.nix), a
# VM test node, an image. `neusis` is the library's own flake; `self` and `inputs` are those of
# the flake whose labs these are.
#
# A machine is an entry of `flake.neusis.machines`, or an attrset with at least `name` and
# `system` for a machine in no lab (an image).
{ neusis }:
{
  self,
  inputs,
  lib,
  ...
}:
let
  modules = self.neusis.lib.modules;
  labs = self.neusis.lib.labs;
  classOf = machine: if lib.hasSuffix "darwin" machine.system then "darwin" else "nixos";
  labOf =
    machine:
    if (machine.lab or null) == null then
      null
    else
      labs.lab machine.lab // { accounts = self.neusis.lib.access.accountsOn machine.name; };
in
{
  flake.neusis.lib.modules = {
    # `neusis.host` and `neusis.lab` (context.nix), for a system or a home.
    context = machine: [
      {
        neusis.host = machine;
        neusis.lab = labOf machine;
      }
    ];

    # home-manager, with the homes of the users who have an account here.
    homes =
      machine:
      let
        class = classOf machine;
        lab = labOf machine;
        users = lib.filter (u: u.homes ? ${machine.name}) (
          lib.optionals (lab != null) (map (a: a.user) lab.accounts)
        );
      in
      [ inputs.home-manager."${class}Modules".home-manager ]
      ++ lib.optional (users != [ ]) (
        { config, ... }:
        {
          home-manager = {
            useGlobalPkgs = lib.mkForce false;
            backupFileExtension = "bak";
            sharedModules = [
              { imports = modules.home machine; }
            ];
            users = lib.listToAttrs (
              map (u: lib.nameValuePair u.username { imports = u.homes.${machine.name}; }) users
            );
          }
          // lib.optionalAttrs (class == "darwin") { useUserPackages = true; };
        }
        # NixOS: each home-manager-<user> unit first makes the home's profile and XDG data
        # directories. On a fresh home (a new or reprovisioned machine, before the user ever
        # ran nix) activation stops at "Could not find suitable profile directory", and gh's
        # extension link at a missing ~/.local/share (seen on a new server, 2026-12-11). The unit runs
        # as the user, so this does too, inside their own home.
        // lib.optionalAttrs (class == "nixos") {
          systemd.services = lib.listToAttrs (
            map (
              u:
              lib.nameValuePair "home-manager-${u.username}" {
                preStart =
                  let
                    home = lib.escapeShellArg config.users.users.${u.username}.home;
                  in
                  ''
                    mkdir -p ${home}/.local/state/nix/profiles \
                      ${home}/.local/share
                  '';
              }
            ) users
          );
        }
      );

    # agenix, agenix-rekey and neusis's `secrets`, on, for a lab that has secrets.
    secrets =
      machine:
      let
        lab = labOf machine;
      in
      lib.optionals (lab != null && lab.secrets != null) [
        neusis."${classOf machine}Modules".secrets
        { neusis.secrets.enable = true; }
      ];

    # Everything a machine's system is made of but its platform, which the evaluator sets: every
    # neusis module and the flake's own, the machine's own, and the homes of who has an account there (accounts.nix).
    system =
      machine:
      let
        class = classOf machine;
      in
      [
        neusis."${class}Modules".default
        { imports = lib.attrValues self.neusis.modules.${class}; }
        # `self` would pin the flake to itself
        { neusis.nix.flakeInputs = removeAttrs inputs [ "self" ]; }
        (machine.module or { })
        {
          networking.hostName = lib.mkDefault machine.name;
          # the commit the system was built from, by the flake that builds it: what the update
          # check compares with the deploy branch, and a generation of its own per commit
          system.configurationRevision = lib.mkDefault (self.rev or self.dirtyRev or null);
        }
      ]
      ++ lib.optional (class == "darwin") (
        {
          networking.computerName = lib.mkDefault (machine.computerName or null);
        }
        // lib.optionalAttrs ((machine.primaryUser or null) != null) {
          system.primaryUser = lib.mkDefault machine.primaryUser;
        }
      )
      ++ modules.context machine
      ++ modules.secrets machine
      ++ modules.homes machine;

    # What every home on a machine is made of, before the user's own `homes.<machine>`.
    home =
      machine:
      let
        lab = labOf machine;
      in
      [
        neusis.homeModules.default
        { imports = lib.attrValues self.neusis.modules.home; }
      ]
      ++ modules.context machine
      ++ lib.optional (lab != null) { home.stateVersion = lib.mkDefault lab.homeStateVersion; };
  };
}
