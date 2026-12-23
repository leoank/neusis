# Spotlight and Launchpad entries for the apps nix installs in a home (mac-app-util's
# trampolines). It acts on import, so it is not in `homeModules.default`: a home on a Mac
# imports it by name.
{ inputs, ... }:
{
  flake-file.inputs.mac-app-util.url = "github:hraban/mac-app-util";

  flake.homeModules.mac-app-util.imports = [ inputs.mac-app-util.homeManagerModules.default ];
}
