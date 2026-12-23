# ank's homes: one for every machine his `homes` names, in any lab.
{ self, ... }:
{
  tests = {
    test-home-configurations = {
      expr = builtins.attrNames self.homeConfigurations;
      expected = [
        "ank@curiosity"
        "ank@ghost001"
        "ank@karkinos"
        "ank@lgspark1"
        "ank@lgspark3"
        "ank@lgspark4"
        "ank@lgspark5"
        "ank@oppy"
        "ank@rogue"
        "ank@spirit"
      ];
    };
  };
}
