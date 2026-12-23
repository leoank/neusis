# The rules for the library's modules that a test can hold (ADR-0040): one name for a capability,
# and nothing of any fleet's in the library.
{
  self,
  inputs,
  lib,
  ...
}:
let
  exports = {
    nixos = self.nixosModules;
    darwin = self.darwinModules;
    homeManager = self.homeModules;
  };

  # What core declares is the schema's, about the machine and its lab rather than a capability.
  schema = [
    "access"
    "host"
    "lab"
  ];

  # Exports with no options of their own name: what each is instead.
  without = [
    "accounts" # the schema's `neusis.access`
    "context" # the schema's `neusis.host` and `neusis.lab`
    "mac-app-util" # an upstream module, imported by name
    "oci-guest" # a hardware profile, imported by name
  ];

  # The `neusis` options of every module of a class, without a system.
  options =
    class: modules:
    (lib.evalModules {
      inherit class;
      specialArgs.modulesPath = "${inputs.nixpkgs}/nixos/modules";
      modules = lib.attrValues (removeAttrs modules [ "default" ]) ++ [ { _module.check = false; } ];
    }).options.neusis;
in
{
  tests = {
    # M1: a capability has one name, its directory's, its export's and its options'. So an option
    # `neusis.<name>` is declared by a file in modules/<name>/, `<name>` is exported, and an export
    # has such options.
    test-a-capability-has-one-name = {
      expr = lib.concatLists (
        lib.mapAttrsToList (
          class: modules:
          map (name: "${class}: ${name} has no options `neusis.${name}`") (
            lib.subtractLists (lib.attrNames (options class modules) ++ without ++ [ "default" ]) (
              lib.attrNames modules
            )
          )
          ++ lib.concatLists (
            lib.mapAttrsToList (
              name: declared:
              lib.optional (!(modules ? ${name})) "${class}: neusis.${name} has no export"
              ++ map (o: "${class}: ${lib.showOption o.loc} is declared outside modules/${name}/") (
                lib.filter (o: !(lib.all (lib.hasPrefix "${self}/modules/${name}/") o.declarations)) (
                  lib.collect lib.isOption declared
                )
              )
            ) (removeAttrs (options class modules) schema)
          )
        ) exports
      );
      expected = [ ];
    };

    # M6: no lab, host, person or repository of a fleet's. The names are those of the fleet this
    # library grew in. An input's own URL (`url = "github:leoank/…"`) is where its code is, and
    # core/cli.nix has the CLI's Go module path.
    test-the-library-names-no-fleet =
      let
        names = [
          "anklab"
          "ank@"
          "/ank/"
          "\"ank\""
          "users.ank"
          "bbaum"
          "cslab"
          "curiosity"
          "ghost001"
          "karkinos"
          "kumar"
          "leoank"
          "lgspark"
          "oppy"
          "rebelfleet"
          "rogue"
          "runxi"
          "shntnu"
          "spirit"
        ];
        upstream =
          f:
          [
            "url = \"github:leoank/"
          ]
          ++ lib.optionals (f == "core/cli.nix") [
            "`nix run github:leoank/neusis#neusis`"
            "github.com/leoank/neusis/cli/cmd.version"
          ];
        # Files installed as they are, whose text is part of the machines: phase 6 of the cleanup,
        # which changes the programs, empties this list.
        later = [
          "auto-update/promote/neusis-promote.sh"
          "hammerspoon/hammerspoon.nix"
          "kanata/custom.kbd"
          "proot-home/_files/launcher.sh"
        ];
        isText =
          f:
          lib.any (e: lib.hasSuffix e f) [
            ".nix"
            ".sh"
            ".py"
            ".md"
            ".kbd"
            ".lua"
            ".json"
          ];
        root = "${self}/modules/";
        files = lib.filter (f: isText f && f != "core/rules.test.nix" && !(lib.elem f later)) (
          map (f: lib.removePrefix root (toString f)) (lib.filesystem.listFilesRecursive "${self}/modules")
        );
        # replaceStrings, not a regex: some of the files are too long for one
        cut = strings: lib.replaceStrings strings (map (_: "") strings);
        found =
          f:
          let
            text = cut (upstream f) (builtins.readFile (root + f));
          in
          map (n: "${f}: ${n}") (lib.filter (n: cut [ n ] text != text) names);
      in
      {
        expr = lib.concatMap found files;
        expected = [ ];
      };
  };
}
