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
      ./schema.nix
      ../auto-update/lib.nix
      (import ./_labs.nix { neusis = self; })
      (import ./_access.nix { neusis = self; })
      (import ./_doctor.nix { neusis = self; })
      (import ./_modules.nix { neusis = self; })
      (import ./_build.nix { neusis = self; })
    ];

    # `agenix edit` and `agenix rekey` for the flake's machines.
    agenix.imports = [ (import ../flake/_agenix.nix { neusis = self; }) ];

    # terranix stacks with the neusis defaults (OpenTofu, pinned providers, repo-root guard,
    # secrets env file).
    terranix.imports = [ (import ../cloud/_terranix.nix { neusis = self; }) ];

    # The test harness: the `tests` option, `t`, `packages.neusis-test`, and the inert case for
    # what the flake lists in `flake.neusis.modules`.
    testing.imports = [ (import ../testing/_harness.nix { neusis = self; }) ];
  };
}
