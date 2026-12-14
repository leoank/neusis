{ self, ... }:
{
  flake.neusis.registry.machines.anklab = {
    darwin = [
      self.neusis.machines.rogue
    ];
    nixos = [
      self.neusis.machines.ghost001
      self.neusis.machines.curiosity
    ];
    # ank's home only (no root): the LMB sparks (machines/lgspark.nix, ADR-0028)
    homes = [
      self.neusis.machines.lgspark1
      self.neusis.machines.lgspark3
      self.neusis.machines.lgspark4
      self.neusis.machines.lgspark5
      # the lab's servers, whose systems the lab manages (machines/cslab.nix)
      self.neusis.machines.oppy
      self.neusis.machines.spirit
      self.neusis.machines.karkinos
    ];
  };
}
