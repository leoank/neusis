# The harness for this flake's own tests, as `flakeModules.testing` gives it to a consumer.
{ self, ... }:
{
  imports = [ (import ./_harness.nix { neusis = self; }) ];
}
