# What a flake-parts flake imports from neusis (ADR-0048). A flakeModule is evaluated in the flake
# that imports it, so each file here that needs the library's own modules, packages or inputs
# takes neusis as an argument; everything else is reached as `inputs.neusis.<output>`.
#
# Only import files by path here, never through `self` or `config`.
{ self, ... }:
{
  flake.flakeModules = {
    # The schema (`flake.neusis.{users,labs}`), the lib and the configurations and checks built
    # from the labs. The flake brings its own nixpkgs, home-manager and nix-darwin.
    default.imports = [
      ./lib/neusis-options.nix
      ./lib/auto-update.nix
      (import ./core/_labs.nix { neusis = self; })
      (import ./core/_access.nix { neusis = self; })
      (import ./core/_modules.nix { neusis = self; })
      (import ./core/_build.nix { neusis = self; })
    ];

    agenix.imports = [ ./features/flake/agenix-rekey.nix ];

    # terranix input + flake-parts module + the neusis stack defaults
    # (OpenTofu, pinned providers, repo-root guard, secrets env file).
    terranix.imports = [ ./features/flake/terranix.nix ];
  };
}
