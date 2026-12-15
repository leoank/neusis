# Which machine one of ank's homes is on, for the bundles that are the same everywhere but
# for a name, a key or a path (services/saarthi.nix, services/sandhi.nix, services/nitya.nix).
# Home-manager is not told the host's name (neither inside a system nor standalone), so each
# machine's host bundle (hosts/<host>.nix) sets it here, with what else differs.
{ ... }:
{
  flake.neusis.users.ank.hmBundles.host =
    { lib, ... }:
    {
      options.ank.host = {
        name = lib.mkOption {
          type = lib.types.str;
          example = "rogue";
          description = ''
            The machine's name. The services take their identities from it:
            `saarthi-<name>`, `sandhi-<name>`, `nitya-node-<name>` on leoank, and the
            saarthi tokens `saarthi<Name>NodeToken` and `saarthi<Name>ClientToken`.
          '';
        };
        secrets = lib.mkOption {
          type = lib.types.enum [
            "home"
            "system"
          ];
          default = "home";
          description = ''
            Where the services' keys and tokens come from. `home`: home-manager agenix
            secrets (the `secrets` bundle), decrypted by ank's key or the machine's user key.
            `system`: the machine's own agenix secrets, owned by ank, at /run/agenix/<name>
            (a server without ank's key: ghost001).
          '';
        };
        saarthiCtl = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = ''
            `saarthi ctl` and `saarthi tui` on this machine: their config and the client token
            `saarthi<Name>ClientToken`. Off where ctl cannot reach the hub anyway (a machine
            off the tailnet, such as the LMB sparks), which then need no client token.
          '';
        };
        sandhiTun = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = ''
            sandhi's TUN front end here: every port of every leoank peer by its real name,
            for any program. The machine must import sandhi's system module and the
            `sandhi` feature (users/ank/services/sandhi.nix), which make the device on
            Linux or run the root helper on darwin.
          '';
        };
        sandhiRunxi = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = ''
            A second sandhi backend here, runxi (the system tailnet), as `sandhi-<host>`, so
            `sandhi peers` lists runxi's peers beside leoank's. Nothing is published there
            (tailscaled already is) and only `runxi.internal` is sandhi's: tailscaled answers
            runxi's own domain (sandhi ADR-0003, ADR-0012). Needs the home secret
            `sandhiRunxiTsAuthKey` rekeyed for this home.
          '';
        };
        sandhiIroh = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = ''
            sandhi on anklab-iroh here, the iroh backend (sandhi ADR-0014), as `<name>` in
            its roster (services/sandhi.nix). Needs the secret `<name>SandhiIrohKey`: a home
            secret rekeyed for this home, or on ghost001 a system secret.
          '';
        };
        yajnaHubLink = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = ''
            This machine's yajna node holds a link to the yajna hub on ghost001 (yajna
            ADR-0050; dev/yajna.nix). Needs the token the hub issued for it
            (`yajna hub token new node <name>` on ghost001) as the home secret
            `yajna<Name>HubToken`, and its browser's client token as `yajna<Name>HubClientToken`.
          '';
        };
        runsSaarthiHub = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = ''
            The saarthi hub runs on this machine: its node reaches the hub on 127.0.0.1
            instead of through its own leoank identity.
          '';
        };
      };
    };
}
