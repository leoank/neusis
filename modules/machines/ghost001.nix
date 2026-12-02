# ghost001 — first cloud host: an Oracle Cloud Ampere A1 (aarch64-linux)
# NixOS machine for self-hosted apps, also a low-priority aarch64 builder.
# Provisioned by the `oci-anklab` terranix stack (modules/infra/) from the
# shared base image, then switched to this config by `neusis cloud
# bootstrap ghost001` — see docs/cloud-terranix-spec.md §5.
#
# The host key was generated ahead of time: the private half lives
# encrypted to the master identity under modules/secrets/bootstrap/ghost001/
# (pushed at bootstrap), the public half is `hostPubkey` here, so
# `agenix rekey` can prepare this host's secrets before it exists.
{ self, ... }:
{
  flake.neusis.machines.ghost001 = {
    system = "aarch64-linux";
    hostname = "ghost001";
    primaryUser = "ank";
    hostPubkey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMzyOInpVSdaUDBuBYYo1xATP3MshY+cl7qa1mIhq8mM";
    modulesSpecialArgs = { inherit (self) inputs outputs; };
    userRegistries = [ self.neusis.registry.users.anklab ];
    initialHashedPassword = ../secrets/common/hashedInitialPassword.age;
    module =
      {
        inputs,
        config,
        lib,
        ...
      }:
      {
        imports = [
          # OCI hardware profile — the same one the base image boots with.
          self.neusis.features.nixos.oci-guest
          self.neusis.features.agnostic.nix-settings
          self.neusis.features.agnostic.nix-pkgs
          # agenix + neusis secrets (remoteBuildKey for distributed
          # builds, the tailscale credentials via anklab_mesh).
          inputs.agenix.nixosModules.default
          inputs.agenix-rekey.nixosModules.default
          self.nixosModules.secrets
          self.neusis.features.agnostic.distributed-builds
          # anklab's tailnets (cslab default, leoank switchable): the one ank's machines
          # and their saarthi nodes use.
          self.nixosModules.tailscale
          self.neusis.features.agnostic.anklab_mesh
          # saarthi hub (the saarthi flake's module) + self-hosted ntfy,
          # reachable over the tailnet.
          inputs.saarthi.nixosModules.saarthi-hub
          self.neusis.features.nixos.saarthi-hub
          # nitya's token probe (nitya EXP-20261123-bhfz49): the nitya flake's module,
          # fed the age.secrets.nitya* below, every 6 hours.
          inputs.nitya.nixosModules.token-probe
          self.neusis.features.nixos.nitya-token-probe
          # nitya's server (nitya ADR-0016): `nitya` on leoank, fed the two secrets below.
          inputs.nitya.nixosModules.server
          self.neusis.features.nixos.nitya-server
          # Public hostnames under leoank.me (cloudflare-leoank stack).
          self.nixosModules.cloudflare-tunnel
          # auto-updates: comin follows ghost001's deploy group (stable,
          # a day behind rogue) and testing-ghost001, deploys signed heads
          # only, and emails failures (docs/auto-update-guide.md).
          inputs.comin.nixosModules.comin
          self.nixosModules.auto-update
          self.neusis.features.agnostic.auto-update
          self.nixosModules.disk-alert
          # The fleet's metrics hub (ADR-0026): anvesana's monitor on this host too, vmagent
          # scraping every node into VictoriaMetrics, Grafana on the tailnet, and a keep-list
          # forwarded to Grafana Cloud. Needs the secrets grafanaAdminPassword and
          # grafanaCloudPrometheusToken under modules/secrets/ank/ (see the features).
          inputs.anvesana.nixosModules.anvesana-monitor
          self.neusis.features.agnostic.anvesana-monitor
          self.neusis.features.nixos.metrics-hub
          self.neusis.features.nixos.metrics-hub-grafana-cloud
        ];

        age.secrets.autoUpdateNotify.rekeyFile = ../secrets/common/auto-update-notify.age;
        neusis.services.auto-update.notify.environmentFile = config.age.secrets.autoUpdateNotify.path;

        # Warn before a disk fills, through the same channels as deploy failures. /boot at
        # 60%: with one GRUB entry it holds one ~90 MB kernel (36%), and a switch to a new
        # kernel needs room for a second one, so past ~64% that switch would fail.
        neusis.services.disk-alert = {
          enable = true;
          mounts = {
            "/" = 85;
            "/boot" = 60;
            "/srv" = 85;
          };
          notify = {
            inherit (config.neusis.services.auto-update.notify)
              environmentFile
              ntfyUrl
              emailFrom
              emailTo
              ;
          };
        };

        programs.zsh.enable = true;

        # The root disk is 50 GB and holds the store, and this host also builds for others
        # (distributed-builds): collect garbage during a build when less than 5 GB is free,
        # up to 15 GB free, on top of the weekly collection in nix-settings.
        nix.settings = {
          min-free = 5 * 1024 * 1024 * 1024;
          max-free = 15 * 1024 * 1024 * 1024;
          # Builds (ghost001's own and other hosts') unpack and compile on the 150 GB data
          # volume rather than the root. If /srv is not mounted the directory is made on
          # the root and builds still run.
          build-dir = "/srv/nix-build";
        };
        systemd.services.nix-daemon = {
          after = [ "srv.mount" ];
          preStart = "mkdir -p -m 0755 /srv/nix-build";
        };
        # Collect daily, keeping 3 days rather than nix-settings' weekly 15: comin redeploys
        # from git, so an old generation is cheap to rebuild and costs GBs to keep here.
        nix.gc = {
          dates = lib.mkForce "daily";
          options = lib.mkForce "--delete-older-than 3d";
        };

        # saarthi node (ank's saarthi-node bundle, hosts/ghost001.nix): a systemd user service, kept
        # running with nobody logged in. Its hub token is a system secret owned by ank,
        # decrypted with the host key (no personal key on this host).
        users.users.ank.linger = true;
        # The node's spawn root: saarthi refuses to start when a spawn root is missing.
        systemd.tmpfiles.rules = [ "d /home/ank/workspace 0755 ank users -" ];
        age.secrets.saarthiGhost001NodeToken = {
          rekeyFile = ../secrets/ank/saarthiGhost001NodeToken.age;
          owner = "ank";
        };
        # ank's `saarthi ctl` and `saarthi tui` here: `ghost001-ctl` in the hub's client tokens.
        age.secrets.saarthiGhost001ClientToken = {
          rekeyFile = ../secrets/ank/saarthiGhost001ClientToken.age;
          owner = "ank";
        };
        # ank's sandhi on leoank (users/ank/services/sandhi.nix: sandhi-ghost001): anklab's leoank
        # key, for the dutavas's first join and if the tailnet logs it out.
        age.secrets.sandhiLeoankTsAuthKey = {
          rekeyFile = ../secrets/anklab/leoankTsAuthKey.age;
          owner = "ank";
        };

        # ank's atuin syncs with the key and session every machine shares (users/ank: the
        # home `secrets` bundle, which ghost001 does not get), linked where atuin looks.
        # Activation links them before ank's user services start.
        age.secrets.atuinKey = {
          rekeyFile = ../secrets/ank/atuinKey.age;
          path = "/home/ank/.local/share/atuin/key";
          owner = "ank";
        };
        age.secrets.atuinSession = {
          rekeyFile = ../secrets/ank/atuinSession.age;
          path = "/home/ank/.local/share/atuin/session";
          owner = "ank";
        };

        age.secrets.nityaMicrosoftToken = {
          rekeyFile = ../secrets/ank/nityaMicrosoftPersonalToken.age;
          owner = "ank";
        };
        age.secrets.nityaGoogleToken = {
          rekeyFile = ../secrets/ank/nityaGooglePersonalToken.age;
          owner = "ank";
        };
        age.secrets.nityaICloudToken = {
          rekeyFile = ../secrets/ank/nityaICloudPersonalToken.age;
          owner = "ank";
        };
        # nitya's server (features/nixos/nitya-server.nix): anklab's leoank key for its first
        # join as `nitya`, and its sync-delegate key (an age identity), both root's, read by
        # systemd and handed to the unit as credentials.
        age.secrets.nityaServerTsAuthKey.rekeyFile = ../secrets/anklab/leoankTsAuthKey.age;
        age.secrets.nityaDelegateKey.rekeyFile = ../secrets/ank/nityaDelegateKey.age;
        age.secrets.nityaGoogleClient = {
          rekeyFile = ../secrets/ank/nityaGoogleClient.age;
          owner = "ank";
        };

        # The 150 GB block volume from the `oci-anklab` stack (formatted
        # once by hand: `mkfs.ext4 -L data /dev/sdb`), for application
        # state that must survive reprovisioning. `nofail` so a missing
        # or detached volume never blocks boot.
        fileSystems."/srv" = {
          device = "/dev/disk/by-label/data";
          fsType = "ext4";
          options = [
            "nofail"
            "x-systemd.device-timeout=10s"
          ];
        };

        neusis.services.secrets = {
          enable = true;
          hostPubkey = self.neusis.machines.ghost001.hostPubkey;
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

        # Connector for the tunnel declared in modules/infra/cloudflare-leoank.nix
        # (remotely-managed ingress, so adding a public service never
        # touches this file). Token: `nix run .#cloudflare-leoank.terraform
        # -- output -raw tunnel_token_ghost001` → `agenix edit` → rekey.
        age.secrets.cfTunnelToken.rekeyFile = ../secrets/ank/cfTunnelGhost001.age;
        neusis.services.cloudflare-tunnel = {
          enable = true;
          tokenFile = config.age.secrets.cfTunnelToken.path;
        };

        # Release this host was created under (its base image is 26.05).
        system.stateVersion = "26.05";
      };
  };
}
