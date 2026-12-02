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
  };
}
