# What a machine or a home is part of: `neusis.host`, its entry in the lab's machines, and
# `neusis.lab`, the lab's own entry, with its builders resolved (ADR-0045). The builders set
# them; a module's option defaults read them, so a machine in a lab gets the lab's tailnets,
# builders and update branch by enabling the capability. Both are null where no builder is
# involved, as in a test that evaluates one module alone.
#
# A module that reads them imports this one: `self.systemModules.context`,
# `self.homeModules.context`.
{ self, ... }:
let
  context =
    { lib, ... }:
    {
      options.neusis.host = lib.mkOption {
        type = lib.types.nullOr lib.types.raw;
        default = null;
        description = "This machine's entry in `flake.neusis.machines`. Set by the builders.";
      };
      options.neusis.lab = lib.mkOption {
        type = lib.types.nullOr lib.types.raw;
        default = null;
        description = "The machine's lab, with `name`, its `builders` and the machine's `accounts`. Set by the builders.";
      };
    };
in
{
  flake.systemModules.context = context;
  flake.homeModules.context = {
    key = "${self}#homeModules.context";
    imports = [ context ];
  };
}
