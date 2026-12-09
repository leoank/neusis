# ank's home on the lab's servers (machines/cslab.nix): user ank in /home/ank on a NixOS
# system the lab manages. One host bundle per server, `host-<name>`, naming the machine.
# No home secrets yet (they need a user key on each server), so none of the services that
# need tokens: saarthi, sandhi.
{ self, lib, ... }:
{
  flake.neusis.users.ank.hmBundles = lib.listToAttrs (
    map (
      name:
      lib.nameValuePair "host-${name}" {
        imports = [ self.neusis.users.ank.hmBundles.host ];
        ank.host.name = name;
      }
    ) [ "oppy" "spirit" "karkinos" ]
  );
}
