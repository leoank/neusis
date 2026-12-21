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

      # Globus from the terminal: transfers in and out of the lab's endpoint, which serves only
      # /atg_import (docs/lmb/compute.md, "Getting data in and out"). `globus login` once.
      # From unstable: stable's 3.41.0 fails its runtime-deps check (pins jmespath 1.0.1,
      # nixpkgs has 1.1.0) on 2026-12-21.
      home.packages = [ pkgs.unstable.globus-cli ];

      # The lab's ssh gateway, for when bbaum-pc-5's routes are down: `ssh hex-atg` (hal, max)
      # jumps through atg. atg takes its own account's password and a TOTP code, never a key,
      # so one shared connection carries ten minutes of hops and copies after one login. The
      # hand-written ~/.ssh/config includes this file.
      home.file.".ssh/config.d/lmb-atg".text = ''
        Host atg
          HostName atg.mrc-lmb.cam.ac.uk
          User kumar
          ServerAliveInterval 120
          ControlMaster auto
          ControlPath ~/.ssh/cm-%C
          ControlPersist 10m
      ''
      + lib.concatMapStrings (h: ''

        Host ${h}-atg
          HostName ${h}
          User kumar
          ProxyJump atg
          ForwardAgent yes
      '') [ "hex" "hal" "max" ];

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
