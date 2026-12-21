{
  self,
  ...
}:
{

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
        outputs,
        ...
      }:
      {
        imports = [
          self.neusis.features.darwin.defaults
          self.neusis.features.darwin.setup-keyboard
          # agenix + neusis secrets (provides the remoteBuildKey the
          # distributed-builds feature consumes).
          inputs.agenix.darwinModules.default
          inputs.agenix-rekey.darwinModules.default
          self.darwinModules.secrets
          self.neusis.features.agnostic.distributed-builds
          # tailscale mesh: the agnostic tailscale module (nix-darwin's
          # tailscaled + autoconnect) with anklab's profiles (cslab default,
          # leoank switchable). Replaces the Tailscale app, which must not
          # run beside it.
          self.darwinModules.tailscale
          self.neusis.features.agnostic.anklab_mesh
          ./_homebrew.nix
          # auto-updates: comin follows rogue's deploy group (canary),
          # deploys signed heads only, and emails failures
          # (docs/auto-update-spec.md).
          inputs.comin.darwinModules.comin
          self.darwinModules.auto-update
          self.neusis.features.agnostic.auto-update
          # anvesana's monitoring daemon on :9478, scraped by ghost001's metrics hub.
          inputs.anvesana.darwinModules.anvesana-monitor
          self.neusis.features.agnostic.anvesana-monitor
          # the lab's Ceph share through its SMB gateway (EXP-20261202-mvs0hr)
          self.darwinModules.smb-mount
          # sandhi's root helper for ank's sandhi: a utun for its TUN and leoank's domain
          # routed to its DNS (users/ank/services/sandhi.nix, sandhi ADR-0010).
          inputs.sandhi.darwinModules.sandhi
          self.neusis.features.darwin.sandhi
        ];
        # ank's sandhi is on runxi too here (hosts/rogue.nix): its own names for runxi's peers
        # go to sandhi, runxi's domain stays with tailscaled (sandhi ADR-0003, ADR-0012).
        networking.sandhi.domains = [
          "runxi.internal"
          # and on anklab-iroh, the iroh backend (users/ank/services/sandhi.nix)
          "anklab-iroh.internal"
        ];
        # Probe for RUN-20261221-gcg58n: a deploy that adds an /etc file; removed by the next commit.
        environment.etc."neusis-race-probe".text = "RUN-20261221-gcg58n\n";
        age.secrets.autoUpdateNotify.rekeyFile = ../secrets/common/auto-update-notify.age;
        neusis.services.auto-update.notify.environmentFile = config.age.secrets.autoUpdateNotify.path;
        # The system's programs that hold a grant run copies signed with
        # neusis-codesign-system, so the grants survive rebuilds (ADR-0022, ADR-0033,
        # docs/darwin-signing.md). The key is root-only; one job signs them all.
        age.secrets.neusisCodesignSystem.rekeyFile = ../secrets/common/neusisCodesignSystem.age;
        neusis.signing = {
          keyFile = config.age.secrets.neusisCodesignSystem.path;
          certFile = ../secrets/common/neusisCodesignSystem.crt;
        };
        # kanata, for Input Monitoring.
        neusis.services.kanata.darwin.signing.enable = true;
        # comin: home-manager's app copies need App Management, which its root daemon lacks,
        # so a deploy that updated an app macOS had locked failed (2026-12-08). Granted once
        # to the signed copy, it survives comin rebuilds (EXP-20261209-0daxns).
        neusis.services.auto-update.darwin.signing.enable = true;
        # LMB Ceph: macOS mounts it under /Volumes; /Volumes/lmb/cephfs links there. The password
        # is the LMB account's, the mail bundle's home secret (no copy in the keychain). Mounted
        # on demand (`smb-lmb-cephfs mount` / `umount`): kept mounted, every network change that
        # dropped it raised a macOS "connection interrupted" notification.
        neusis.services.smb-mount.mounts.lmb-cephfs = {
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
        neusis.services.smb-mount.mounts.lmb-cephfs2 = {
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
        neusis.services.smb-mount.mounts.lmb-teraraid = {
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
        neusis.services.smb-mount.mounts.lmb-istore = {
          server = "istore.lmb.internal";
          share = "science-data-home";
          user = "kumar";
          owner = "ank";
          passwordFile = config.home-manager.users.ank.age.secrets.mailMrclmb.path;
          mountPoint = "/Volumes/lmb/istore";
          onDemand = true;
        };
        programs.zsh.enable = true;
        neusis.services.secrets = {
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
