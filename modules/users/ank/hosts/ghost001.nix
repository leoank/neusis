# ank's home on ghost001 (the OCI server): its name for the services (host.nix). No home
# secrets there (ank's key is not on it): the services' keys are ghost001's own agenix
# secrets, owned by ank (machines/ghost001.nix). The saarthi hub runs here.
{ self, ... }:
{
  flake.neusis.users.ank.hmBundles.host-ghost001 = {
    imports = [ self.neusis.users.ank.hmBundles.host ];
    ank.host = {
      name = "ghost001";
      secrets = "system";
      runsSaarthiHub = true;
      # sandhi's TUN (services/sandhi.nix): machines/ghost001.nix makes sandhi0.
      sandhiTun = true;
      # and anklab-iroh, the iroh backend whose relay runs here (services/sandhi.nix)
      sandhiIroh = true;
    };
  };
}
