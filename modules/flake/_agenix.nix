# agenix-rekey for a flake's machines: `agenix edit` and `agenix rekey` in its dev shell, over
# every NixOS and nix-darwin configuration. `neusis` is the library's flake, whose agenix-rekey
# the secrets modules are written against (ADR-0048).
{ neusis }:
{ self, ... }:
{
  imports = [ neusis.inputs.agenix-rekey.flakeModule ];

  perSystem.agenix-rekey = {
    nixosConfigurations = self.nixosConfigurations or { };
    darwinConfigurations = self.darwinConfigurations or { };
  };
}
