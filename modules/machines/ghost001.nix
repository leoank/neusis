# ghost001 — first cloud host: an Oracle Cloud Ampere A1 (aarch64-linux)
# NixOS machine for self-hosted apps, also a low-priority aarch64 builder.
# Provisioned by the `oci-anklab` terranix stack (modules/infra/) from the
# shared base image, then switched to this config by `neusis cloud
# bootstrap ghost001` — see docs/history/cloud-terranix-spec.md §5.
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
        pkgs,
        ...
      }:
      {
        imports = [
          # OCI hardware profile — the same one the base image boots with.
          self.nixosModules.oci-guest
          ./_common.nix
          # agenix + neusis secrets (remoteBuildKey for distributed
          # builds, the tailscale credentials via anklab_mesh).
          self.nixosModules.secrets
          self.neusis.features.agnostic.distributed-builds
          # anklab's tailnets (cslab default, leoank switchable): the one ank's machines
          # and their saarthi nodes use.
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
          # sandhi0 for ank's sandhi, its route and rule, and leoank's domain routed to its
          # DNS through resolved (users/ank/services/sandhi.nix, sandhi ADR-0010).
          inputs.sandhi.nixosModules.sandhi
          self.neusis.features.nixos.sandhi
          # the relay anklab-iroh's members are homed on, sandhi-iroh.leoank.me (TCP 443 and
          # UDP 7842 open in oci-anklab; users/ank/services/sandhi.nix)
          inputs.sandhi.nixosModules.sandhi-relay
          self.neusis.features.nixos.sandhi-relay
          # ank's sandhi is on anklab-iroh here: its own names for that backend's peers
          { networking.sandhi.domains = [ "anklab-iroh.internal" ]; }
          # a peer relay for leoank, so rogue and the sparks skip the shared DERP
          # (EXP-20261211-kdyfte; UDP 40000 open in oci-anklab)
          self.neusis.features.nixos.leoank-peer-relay
          # auto-updates: comin follows ghost001's deploy group (stable,
          # a day behind rogue) and testing-ghost001, deploys signed heads
          # only, and emails failures (docs/auto-update-guide.md).
          self.neusis.features.agnostic.auto-update
        ];

        age.secrets.autoUpdateNotify.rekeyFile = ../secrets/common/auto-update-notify.age;
        neusis.auto-update.notify.environmentFile = config.age.secrets.autoUpdateNotify.path;

        # Warn before a disk fills, through the same channels as deploy failures. /boot at
        # 60%: with one GRUB entry it holds one ~90 MB kernel (36%), and a switch to a new
        # kernel needs room for a second one, so past ~64% that switch would fail.
        neusis.disk-alert = {
          enable = true;
          mounts = {
            "/" = 85;
            "/boot" = 60;
            "/srv" = 85;
          };
          notify = {
            inherit (config.neusis.auto-update.notify)
              environmentFile
              ntfyUrl
              emailFrom
              emailTo
              ;
          };
        };

        programs.zsh.enable = true;

        # The root disk is 100 GB and holds the store, and this host also builds for others
        # (distributed-builds): collect garbage during a build when less than 5 GB is free,
        # up to 15 GB free, on top of the weekly collection of `neusis.nix`.
        # Builds unpack and compile on the root disk, nix's default, not on /srv: a build's
        # burst drains at the volume's ~50 MB/s and holds every synced write behind it for
        # seconds, which on /srv stalled the saarthi hub's SQLite (EXP-20261207-mpedww).
        nix.settings = {
          min-free = 5 * 1024 * 1024 * 1024;
          max-free = 15 * 1024 * 1024 * 1024;
        };
        # Collect daily, keeping 3 days rather than `neusis.nix`'s weekly 15: comin redeploys
        # from git, so an old generation is cheap to rebuild and costs GBs to keep here.
        nix.gc = {
          dates = lib.mkForce "daily";
          options = lib.mkForce "--delete-older-than 3d";
        };

        # saarthi node (ank's saarthi-node bundle, hosts/ghost001.nix): a systemd user service, kept
        # running with nobody logged in. Its hub token is a system secret owned by ank,
        # decrypted with the host key (no personal key on this host).
        users.users.ank.linger = true;
        systemd.tmpfiles.rules = [
          # The node's spawn root: saarthi refuses to start when a spawn root is missing.
          "d /home/ank/workspace 0755 ank users -"
          # atuin's directory, where the atuin secrets below are linked: agenix makes a missing
          # parent of a secret's `path` as root, and atuin then cannot create its database. On a
          # fresh home (the 2026-12-11 reprovision) its daemon crash-looped and every shell hung
          # in `atuin history start`. `d` also takes over a directory agenix already made.
          "d /home/ank/.local/share/atuin 0700 ank users -"
        ];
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
        # and its anklab-iroh key (sandhi ADR-0014), made by `sandhi key new` as agenix's editor
        age.secrets.sandhiIrohKey = {
          rekeyFile = ../secrets/ank/ghost001SandhiIrohKey.age;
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
        # nitya's Entra app registration (nitya ADR-0019), a public client and so not a secret:
        # the server syncs Microsoft 365 and Outlook.com calendars with it.
        services.nitya-server.microsoftClientId = "fafa5d61-7a93-4d6d-8b0d-5adcb3c978e0";

        # The 100 GB block volume from the `oci-anklab` stack (formatted
        # by hand with `mkfs.ext4 -L data`; moved from a 150 GB one on
        # 2026-12-03, EXP-20261203-ct89yt), for application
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

        # The fleet's metrics hub (ADR-0026): anvesana's monitor on this host too, vmagent
        # scraping every node into VictoriaMetrics, Grafana on the tailnet, and a keep-list
        # forwarded to Grafana Cloud. Grafana's password and secret key are made by agenix-rekey
        # (`agenix generate`, then `agenix rekey -a`; the secret key cannot be rotated, so never
        # again); the cloud token is the grafana-cloud-leoank stack's output
        # (modules/infra/grafana-cloud-leoank.nix).
        age.secrets.grafanaAdminPassword = {
          rekeyFile = ../secrets/ank/grafanaAdminPassword.age;
          generator.script = "alnum";
          owner = "grafana";
        };
        age.secrets.grafanaSecretKey = {
          rekeyFile = ../secrets/ank/grafanaSecretKey.age;
          generator.script = "alnum";
          owner = "grafana";
        };
        age.secrets.grafanaCloudPrometheusToken.rekeyFile = ../secrets/ank/grafanaCloudPrometheusToken.age;
        neusis.metrics = {
          monitor.enable = true;
          hub = {
            enable = true;
            # by tailnet name (MagicDNS); this host scrapes itself locally
            nodes = {
              ghost001 = "127.0.0.1:9478";
              curiosity = "curiosity:9478";
              rogue = "rogue:9478";
            };
            adminPasswordFile = config.age.secrets.grafanaAdminPassword.path;
            secretKeyFile = config.age.secrets.grafanaSecretKey.path;
            grafanaCloud = {
              enable = true;
              url = "https://prometheus-prod-56-prod-us-east-2.grafana.net/api/prom/push";
              username = "2660759";
              tokenFile = config.age.secrets.grafanaCloudPrometheusToken.path;
            };
          };
        };

        # The metrics hub's VictoriaMetrics keeps its year of samples on the data volume, not
        # the root that holds the store. The module's `stateDir` only names a directory
        # under /var/lib, so the path is overridden by a later -storageDataPath (the last value
        # wins), and the service gets a fixed user that owns the directory: DynamicUser implies
        # ProtectSystem=strict (/srv read-only) and gives no stable owner; the module's own
        # ProtectSystem=full leaves /srv writable. Without /srv it does not start, rather than
        # filling the root. The unit makes the directory itself (`+`: as root) once /srv is
        # mounted, since a tmpfiles rule can run before the nofail mount at boot. Checked in
        # a VM: samples land in /srv/victoriametrics and survive a restart.
        services.victoriametrics.extraOptions = [ "-storageDataPath=/srv/victoriametrics" ];
        systemd.services.victoriametrics = {
          unitConfig.RequiresMountsFor = "/srv";
          serviceConfig = {
            DynamicUser = lib.mkForce false;
            User = "victoriametrics";
            Group = "victoriametrics";
            ExecStartPre = [
              "+${pkgs.coreutils}/bin/install -d -m 0700 -o victoriametrics -g victoriametrics /srv/victoriametrics"
            ];
          };
        };
        # Fixed ids, since /srv outlives the root disk: after the 2026-12-11 reprovision the new
        # system allocated 992/990 where the files on /srv had 991/989, and the service failed on
        # "permission denied" for three days. These are the ids it has had since.
        users.users.victoriametrics = {
          isSystemUser = true;
          group = "victoriametrics";
          uid = 992;
        };
        users.groups.victoriametrics.gid = 990;

        neusis.secrets = {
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
        neusis.cloudflare-tunnel = {
          enable = true;
          tokenFile = config.age.secrets.cfTunnelToken.path;
        };

        # Release this host was created under (its base image is 26.05).
        system.stateVersion = "26.05";
      };
  };
}
