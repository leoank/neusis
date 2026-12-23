# `neusis builders`: edits the builders file of a machine that has one
# (`neusis.builds.client.runtimeFile`). client.nix installs it.
{ ... }:
{
  perSystem =
    { pkgs, ... }:
    {
      packages.neusis-builders = import ../cli/_package.nix { inherit pkgs; } {
        program = "builders";
        name = "neusis-builders";
        description = "List, add and remove a machine's remote builders at runtime";
      };
    };
}
