{ inputs, lib, ... }:
{
  imports = [
    # Add support for dendritic pattern
    # This add all thing needed to configure flake file for dendritic pattern
    # look here for more info: https://github.com/denful/flake-file/tree/main/modules/dendritic
    inputs.flake-file.flakeModules.dendritic
  ];

  flake-file.inputs = {
    # Nixpkgs
    flake-parts.url = "github:hercules-ci/flake-parts";
    flake-file.url = lib.mkDefault "github:denful/flake-file";
  };

  # The two import roots: the library, and the fleet kept beside it until it has a repository of
  # its own (ADR-0038). Without fleet/ the flake is the library alone.
  flake-file.outputs = ''
    inputs:
    inputs.flake-parts.lib.mkFlake { inherit inputs; } {
      imports = map inputs.import-tree (
        [ ./modules ] ++ (if builtins.pathExists ./fleet then [ ./fleet ] else [ ])
      );
    }
  '';

}
