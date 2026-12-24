# Evaluators: configurations from module lists, the third layer of the lib (ADR-0043), and the
# flake's outputs, which are `fleet` over its labs. `inputs` are the consumer's: nixpkgs,
# home-manager and nix-darwin are the pins it owns (ADR-0048).
{ ... }:
{
  self,
  inputs,
  lib,
  ...
}:
let
  build = self.neusis.lib.build;
  modules = self.neusis.lib.modules;
  cfg = self.neusis;

  isDarwin = m: lib.hasSuffix "darwin" m.system;
  systems = lib.filterAttrs (_: m: m.manage == "system") cfg.machines;
  nixpkgsOf = m: if (m.nixpkgs or null) != null then m.nixpkgs else inputs.nixpkgs;

  # <user>@<machine> for every home of every user, on any machine of any lab
  homes = lib.listToAttrs (
    lib.concatLists (
      lib.mapAttrsToList (
        _: user:
        map (host: {
          name = "${user.username}@${host}";
          value = {
            inherit user;
            machine = self.neusis.lib.labs.machine host;
          };
        }) (lib.attrNames user.homes)
      ) cfg.users
    )
  );

  # Nothing is built from data that contradicts itself (_doctor.nix).
  checked =
    let
      errors = lib.filter (i: i.severity == "error") cfg.doctor;
    in
    value:
    if errors == [ ] then
      value
    else
      throw "neusis:\n${lib.concatMapStringsSep "\n" (i: "- ${i.where}: ${i.message}") errors}";
in
{
  # declares `flake.homeConfigurations` and, where there is one, `flake.darwinConfigurations`
  imports =
    lib.optional (inputs ? home-manager) inputs.home-manager.flakeModules.home-manager
    ++ lib.optional (inputs ? darwin) inputs.darwin.flakeModules.default;

  flake.neusis.lib.build = {
    # A machine's NixOS configuration.
    nixos =
      machine:
      (nixpkgsOf machine).lib.nixosSystem {
        specialArgs = machine.specialArgs or { };
        modules = modules.system machine ++ [ { nixpkgs.hostPlatform = lib.mkDefault machine.system; } ];
      };

    # A machine's nix-darwin configuration.
    darwin =
      machine:
      assert lib.assertMsg ((machine.nixpkgs or null) == null) ''
        neusis: machine `${machine.name}` sets `nixpkgs`, which nix-darwin cannot take: its nixpkgs is the
        `darwin` input's. Declare a second `darwin` input and build the machine with that.'';
      inputs.darwin.lib.darwinSystem {
        inherit (machine) system;
        specialArgs = machine.specialArgs or { };
        modules = modules.system machine;
      };

    # A user's home on a machine, standing alone.
    home =
      user: machine:
      inputs.home-manager.lib.homeManagerConfiguration {
        pkgs = import (nixpkgsOf machine) {
          inherit (machine) system;
          config.allowUnfree = true;
        };
        modules =
          modules.home machine
          ++ [
            # inside a system home-manager takes these from the account
            {
              home.username = lib.mkDefault user.username;
              home.homeDirectory = lib.mkDefault (
                (if isDarwin machine then "/Users/" else "/home/") + user.username
              );
            }
          ]
          ++ user.homes.${machine.name};
      };

    # Every configuration of this flake's labs.
    fleet = checked {
      nixosConfigurations = lib.mapAttrs (_: build.nixos) (lib.filterAttrs (_: m: !isDarwin m) systems);
      darwinConfigurations = lib.mapAttrs (_: build.darwin) (lib.filterAttrs (_: isDarwin) systems);
      homeConfigurations = lib.mapAttrs (_: h: build.home h.user h.machine) homes;
    };
  };

  flake = {
    inherit (build.fleet) nixosConfigurations darwinConfigurations homeConfigurations;
  };

  # Every machine and home CI builds is a check on the platform it is for: `nixos-<host>`,
  # `darwin-<host>`, `home-<user>@<host>`. The platform comes from the machine's entry, not from
  # the configuration's `pkgs`: that would apply a host's overlays (stylix needs
  # import-from-derivation) and make even `nix flake show` fail.
  perSystem =
    { system, ... }:
    let
      here = m: m.system == system && self.neusis.lib.labs.inCi m;
      named = prefix: lib.mapAttrs' (n: lib.nameValuePair "${prefix}-${n}");
      # a configuration the flake writes itself, of no lab, is no check
      of = output: lib.filterAttrs (n: _: cfg.machines ? ${n} && here cfg.machines.${n}) output;
    in
    {
      checks =
        named "darwin" (lib.mapAttrs (_: c: c.system) (of self.darwinConfigurations))
        // named "nixos" (lib.mapAttrs (_: c: c.config.system.build.toplevel) (of self.nixosConfigurations))
        // named "home" (
          lib.mapAttrs (n: _: self.homeConfigurations.${n}.activationPackage) (
            lib.filterAttrs (_: h: here h.machine) homes
          )
        );
    };
}
