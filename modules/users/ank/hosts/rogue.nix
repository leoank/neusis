# ank's home on rogue (his Mac): its name for the services (host.nix), and what
# only rogue runs yet.
{ self, ... }:
{
  flake.neusis.users.ank.hmBundles.host-rogue =
    {
      inputs,
      lib,
      pkgs,
      ...
    }:
    {
      imports = [ self.neusis.users.ank.hmBundles.host ];
      ank.host.name = "rogue";
      # sandhi's TUN (services/sandhi.nix): machines/rogue.nix runs the root helper.
      ank.host.sandhiTun = true;
      # rogue's yajna node links to the hub on ghost001 (dev/yajna.nix, yajna ADR-0050)
      ank.host.yajnaHubLink = true;
      # and sandhi on runxi too, rogue's system tailnet, as `sandhi-rogue` (services/sandhi.nix)
      ank.host.sandhiRunxi = true;
      # and anklab-iroh, the iroh backend (services/sandhi.nix)
      ank.host.sandhiIroh = true;

      # Every notebook in this Mac's yajna registry, reached from the phone through the hub
      # (saarthi ADR-0052, yajna ADR-0036): the node starts `yajna serve --socket` on the
      # first request and stops it after ten idle minutes.
      services.saarthi-node.services.yajna =
        let
          socket = "~/.local/state/yajna/serve.sock";
        in
        {
          inherit socket;
          start = [
            (lib.getExe inputs.yajna.packages.${pkgs.stdenv.hostPlatform.system}.yajna)
            "serve"
            "--socket"
            socket
          ];
          idle = "10m";
        };
    };
}
