# Stack `oci-anklab`: provision. The anklab network on OCI and the
# instances on it, each bound to a neusis machine. Boots the custom image
# baked by `oci-images` (looked up by name) and ignores later image
# changes, so re-baking never replaces a host (spec §5.3).
#
#   nix run .#oci-anklab.plan / .apply
#   nix run .#oci-anklab.terraform -- output -json    # IPs for bootstrap
#
# Working dir infra/oci-anklab (encrypted state committed there).
{ self, ... }:
{
  perSystem =
    {
      config,
      pkgs,
      lib,
      ...
    }:
    {
      checks.stack-oci-anklab = self.neusis.lib.cloud.mkValidateCheck {
        inherit pkgs;
        name = "oci-anklab";
        modules = config.terranix.terranixConfigurations.oci-anklab.modules;
      };

      terranix.terranixConfigurations.oci-anklab.modules = with self.terranixModules; [
        state-encryption
        oci-provider
        oci-network
        oci-instance
        {
          neusis.oci.network.anklab = {
            cidr = "10.42.0.0/16";
            # Decision §12.8: public SSH stays open after bootstrap; flip
            # to false for tailnet-only access.
            publicSsh = true;
            # ghost001's peer relay for leoank (fleet/fleet/leoank-peer-relay/leoank-peer-relay.nix,
            # EXP-20261211-kdyfte), and sandhi's iroh relay (fleet/users/ank/services/sandhi.nix):
            # HTTPS on 443, where Let's Encrypt's TLS-ALPN check also comes, and QUIC address
            # discovery on 7842. It serves only the anklab-iroh roster's ids.
            udpPorts = [
              40000
              7842
            ];
            tcpPorts = [ 443 ];
          };

          # Always Free A1 budget: 4 OCPUs / 24 GB and 200 GB of block
          # storage in total — 100 GB boot (the store; it filled at 50) +
          # 100 GB for app state on a separate volume that survives
          # reprovisioning.
          neusis.oci.instances.ghost001 = {
            machine = self.neusis.machines.ghost001;
            network = "anklab";
            image = "oci-base-aarch64";
            shape = {
              name = "VM.Standard.A1.Flex";
              ocpus = 4;
              memoryGb = 24;
            };
            # 50 → 100 on 2026-12-03 (EXP-20261203-ct89yt), an in-place resize; the root
            # partition grows with it (boot.growPartition, or growpart while running).
            bootVolumeGb = 100;
            # 100 since 2026-12-03 (EXP-20261203-ct89yt): a new volume, /srv copied onto it,
            # since OCI volumes only grow; the old 150 GB one was taken out of the state first.
            dataVolumeGb = 100;
            # No boot volume backups: ghost001 is rebuilt from git, its state is on /srv (not in
            # them), and bronze's monthly backups kept for a year would pass the free tier's five.
            backupPolicy = null;
            reservedIp = true;
            # Root on first boot (via instance metadata) — ank's keys from
            # flake.neusis.users.
            sshAuthorizedKeys = map (
              f: lib.removeSuffix "\n" (builtins.readFile f)
            ) self.neusis.users.ank.sshKeys;
          };
        }
      ];
    };
}
