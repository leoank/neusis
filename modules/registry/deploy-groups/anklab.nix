# Auto-update deploy groups for anklab (docs/auto-update-spec.md §4).
#
# A group's machines follow `deploy/<group>`, which CI fast-forwards to a
# commit on main once the shared gates and the group's own builds pass.
# `stable` only receives commits `canary` has run for `soakHours`.
# rogue, the machine watched most closely, is the canary; the server
# ghost001 only gets what rogue has run for a day. curiosity follows canary
# too, but CI neither builds nor gates it.
# Membership here does not enroll a host: the machine also imports the
# auto-update feature, which looks its group up in this registry.
{ self, ... }:
let
  m = self.neusis.machines;
in
{
  flake.neusis.registry.deployGroups.anklab = {
    # curiosity rides with rogue but out of CI (`notInCi`, ADR-0029): its build compiles the N1X
    # kernel, which CI must not do, and a slow or failing build must not hold back canary or
    # stable. It builds each canary commit itself.
    canary = {
      machines = [
        m.rogue
        m.curiosity
      ];
      notInCi = [ m.curiosity ];
    };
    stable = {
      machines = [ m.ghost001 ];
      after = "canary";
      soakHours = 24;
    };
  };
}
