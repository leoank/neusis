# What ank's machines share (fleet/labs/anklab/machines/_common.nix): the binary caches, each with its key.
{ self, ... }:
{
  perSystem =
    { lib, ... }:
    let
      machines = self.nixosConfigurations // self.darwinConfigurations;
    in
    {
      tests.machines-common.test-every-machine-has-the-caches-and-their-keys = {
        expr = lib.mapAttrs (
          _: m:
          let
            s = m.config.nix.settings;
          in
          {
            missing = lib.subtractLists s.substituters [
              "https://cache.flox.dev"
              "https://nix-community.cachix.org"
              "https://devenv.cachix.org"
              "https://nix-gaming.cachix.org"
              "https://ai.cachix.org"
              "https://numtide.cachix.org"
              "https://cache.numtide.com"
            ];
            keyEach = builtins.length s.trusted-public-keys >= builtins.length s.substituters;
          }
        ) machines;
        expected = lib.mapAttrs (_: _: {
          missing = [ ];
          keyEach = true;
        }) machines;
      };
    };
}
