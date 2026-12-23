{
  self,
  ...
}:
{

  # Homebrew taps beside core and cask (neusis.homebrew)
  flake-file.inputs = {
    deskflow-tap = {
      url = "github:deskflow/homebrew-tap";
      flake = false;
    };
    pumas-tap = {
      url = "github:graelo/homebrew-tap";
      flake = false;
    };
    whatcable-tap = {
      url = "github:darrylmorley/homebrew-whatcable";
      flake = false;
    };
  };

  flake.neusis.machines.rogue = {
    system = "aarch64-darwin";
    hostname = "rogue";
    computerName = "rogue";
    primaryUser = "ank";
    hostPubkey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBtQhksag38KPkx/EIXH2d5L6yoMrLfsmpMJHtjOXjw0";
    modulesSpecialArgs = { inherit (self) inputs outputs; };
    userRegistries = [ self.neusis.registry.users.anklab ];
    module =
      {
        config,
        inputs,
        pkgs,
        ...
      }:
      {
        imports = [
          ./_common.nix
          # agenix + neusis secrets (provides the remoteBuildKey the
          # distributed-builds feature consumes).
          self.darwinModules.secrets
          self.neusis.features.agnostic.distributed-builds
          # tailscale mesh: the agnostic tailscale module (nix-darwin's
          # tailscaled + autoconnect) with anklab's profiles (cslab default,
          # leoank switchable). Replaces the Tailscale app, which must not
          # run beside it.
          self.neusis.features.agnostic.anklab_mesh
          ./_homebrew.nix
          # auto-updates: comin follows rogue's deploy group (canary),
          # deploys signed heads only, and emails failures
          # (docs/auto-update-spec.md).
          self.neusis.features.agnostic.auto-update
          # anvesana's monitoring daemon on :9478, scraped by ghost001's metrics hub.
          inputs.anvesana.darwinModules.anvesana-monitor
          self.neusis.features.agnostic.anvesana-monitor
          # sandhi's root helper for ank's sandhi: a utun for its TUN and leoank's domain
          # routed to its DNS (users/ank/services/sandhi.nix, sandhi ADR-0010).
          inputs.sandhi.darwinModules.sandhi
          self.neusis.features.darwin.sandhi
        ];
        neusis.darwin-defaults.enable = true;
        neusis.remote-access.enable = true;
        neusis.homebrew.enable = true;
        nix-homebrew.taps = {
          "deskflow/homebrew-tap" = inputs.deskflow-tap;
          "graelo/homebrew-tap" = inputs.pumas-tap;
          "darrylmorley/homebrew-whatcable" = inputs.whatcable-tap;
        };
        fonts.packages = [ pkgs.nerd-fonts.iosevka ];
        # Caps Lock is Escape, and kanata's home-row mods on every keyboard.
        system.keyboard.enableKeyMapping = true;
        system.keyboard.remapCapsLockToEscape = true;
        neusis.kanata.enable = true;

        # ank's sandhi is on runxi too here (hosts/rogue.nix): its own names for runxi's peers
        # go to sandhi, runxi's domain stays with tailscaled (sandhi ADR-0003, ADR-0012).
        networking.sandhi.domains = [
          "runxi.internal"
          # and on anklab-iroh, the iroh backend (users/ank/services/sandhi.nix)
          "anklab-iroh.internal"
        ];
        age.secrets.autoUpdateNotify.rekeyFile = ../secrets/common/auto-update-notify.age;
        neusis.auto-update.notify.environmentFile = config.age.secrets.autoUpdateNotify.path;
        # The system's programs that hold a grant run copies signed with
        # neusis-codesign-system, so the grants survive rebuilds (ADR-0022, ADR-0033,
        # docs/darwin-signing.md). The key is root-only; one job signs them all.
        age.secrets.neusisCodesignSystem.rekeyFile = ../secrets/common/neusisCodesignSystem.age;
        neusis.signing = {
          keyFile = config.age.secrets.neusisCodesignSystem.path;
          certFile = ../secrets/common/neusisCodesignSystem.crt;
        };
        # kanata, for Input Monitoring.
        neusis.kanata.darwin.signing.enable = true;
        # comin: home-manager's app copies need App Management, which its root daemon lacks,
        # so a deploy that updated an app macOS had locked failed (2026-12-08). Granted once
        # to the signed copy, it survives comin rebuilds (EXP-20261209-0daxns).
        neusis.auto-update.darwin.signing.enable = true;
        # LMB Ceph: macOS mounts it under /Volumes; /Volumes/lmb/cephfs links there. The password
        # is the LMB account's, the mail bundle's home secret (no copy in the keychain). Mounted
        # on demand (`smb-lmb-cephfs mount` / `umount`): kept mounted, every network change that
        # dropped it raised a macOS "connection interrupted" notification.
        neusis.smb-mount.mounts.lmb-cephfs = {
          server = "cephfs.lmb.internal";
          share = "cephfs";
          path = "kumar";
          user = "kumar";
          owner = "ank";
          passwordFile = config.home-manager.users.ank.age.secrets.mailMrclmb.path;
          mountPoint = "/Volumes/lmb/cephfs";
          onDemand = true;
        };
        # the second Ceph filesystem, where new data goes (/cephfs is "very full"); its own
        # gateway, same login. macOS mounts it at /Volumes/kumar-1 beside cephfs's /Volumes/kumar
        # and the link follows (EXP-20261221-dh6e6d).
        neusis.smb-mount.mounts.lmb-cephfs2 = {
          server = "cephfs2.lmb.internal";
          share = "cephfs2";
          path = "kumar";
          user = "kumar";
          owner = "ank";
          passwordFile = config.home-manager.users.ank.age.secrets.mailMrclmb.path;
          mountPoint = "/Volumes/lmb/cephfs2";
          onDemand = true;
        };
        # teraraid, the nearline store for pre-publication data, through its NFS server's SMB;
        # teraraid3 by Ank's choice (teraraid4 was 97% full). Routed through bbaum-pc-5
        # (EXP-20261221-dh6e6d).
        neusis.smb-mount.mounts.lmb-teraraid = {
          server = "nfs1.lmb.internal";
          share = "teraraid3";
          path = "kumar";
          user = "kumar";
          owner = "ank";
          passwordFile = config.home-manager.users.ank.age.secrets.mailMrclmb.path;
          mountPoint = "/Volumes/lmb/teraraid";
          onDemand = true;
        };
        # Istore's science area, IT's cluster: `science-data-home` opens one's own folder
        # (/istore/kumar on hex). Its name rotates over three nodes, each routed through
        # bbaum-pc-5 (EXP-20261221-dh6e6d).
        neusis.smb-mount.mounts.lmb-istore = {
          server = "istore.lmb.internal";
          share = "science-data-home";
          user = "kumar";
          owner = "ank";
          passwordFile = config.home-manager.users.ank.age.secrets.mailMrclmb.path;
          mountPoint = "/Volumes/lmb/istore";
          onDemand = true;
        };
        programs.zsh.enable = true;
        system.stateVersion = 5;
        neusis.secrets = {
          enable = true;
          hostPubkey = self.neusis.machines.rogue.hostPubkey;
          storageBaseDir = ../secrets/rekeyed;
          masterIdentities = [
            {
              # STRING path → read at `agenix rekey` time, never copied
              # into the nix store.
              identity = "/Users/ank/.ssh/id_ed25519";
              pubkey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFH40XzfXPtcTwJ8FHxHXCaEteylFOwtuw5TaY5CZ5NS ank@leoank.me";
            }
          ];
        };
      };
  };
}
