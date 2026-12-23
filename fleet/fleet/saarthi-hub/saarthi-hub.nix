# `rebelfleet.saarthi-hub`: the saarthi hub, wired for ank's fleet (NixOS).
#
# The hub's module comes from the saarthi flake, its source of truth (saarthi
# ADR-0041). A machine that enables this needs `neusis.secrets` (for agenix) —
# see fleet/labs/anklab/machines/ghost001.nix. It adds what is the fleet's own: the data volume, the agenix token secrets, and a
# self-hosted ntfy the hub pushes through.
#
# Secrets (edit with `agenix edit modules/secrets/ank/<name>.age`, then
# `agenix rekey`):
#   saarthiNodeTokens    file of `<node name> <token>` lines
#   saarthiClientTokens  file of `<client name> <token>` lines
#   saarthiClaudeTokens  file of `<name> <token>` lines: `claude setup-token` tokens,
#                        one per Claude account sessions may run under (saarthi ADR-0039).
#                        They never leave the hub: nodes relay their sessions' Claude API
#                        requests to it and it adds the token (saarthi ADR-0051), so the hub
#                        reaches api.anthropic.com for every turn under them, and
#                        revoking a node's line in saarthiNodeTokens cuts it off.
#   saarthiSecretsKey    the key the Claude tokens added from the admin page are sealed
#                        under (saarthi ADR-0082): 32 random bytes as hex, made by agenix-rekey's
#                        generator (`agenix generate`, then `agenix rekey -a`; nobody types
#                        it). Made once: a new key leaves the stored Claude tokens unreadable,
#                        so never regenerate it.
#
# The token files above are the hub's bootstrap: people, client and node tokens and Claude
# tokens can also be added, rotated and revoked from the admin page, where the hub keeps
# them in its record, and a line in a file can be revoked there too.
#
# ntfy is self-hosted and reachable over the tailnet only (its port is not
# opened on the host firewall or the OCI security list). The hub posts to the
# `saarthi` topic locally; the phone registers UnifiedPush endpoints against the
# same server.
#
# The hub's admin page (passkey sign-in, saarthi phase item 18) is served over HTTPS on
# :7701 of the host's own tailnet, runxi, as https://<host>.tail27b080.ts.net:7701, and
# opened only on tailscale0. Its certificate is the host tailscaled's (`tailscale cert`,
# so the name is in the public CT logs), copied into the data directory by a daily
# timer; tailscaled re-issues it only when it nears expiry, and the hub re-reads the
# files hourly. Passkeys are bound to that origin: keep the name. Enrol with
# `saarthi ctl admin enrol <person>`, and open the page by that exact name only.
{ inputs, ... }:
{
  # The saarthi flake: the hub and node modules and the `saarthi` and
  # `saarthi-hub` binaries. ank's node bundle and the agent harness read it too;
  # it is declared once here.
  flake-file.inputs.saarthi = {
    url = "github:leoank/saarthi";
    inputs.nixpkgs.follows = "nixpkgs-unstable";
  };

  flake.neusis.modules.nixos.saarthi-hub =
    {
      config,
      options,
      lib,
      pkgs,
      ...
    }:
    let
      dataDir = "/srv/saarthi";
      # the admin page's name on the host's tailnet (runxi's MagicDNS domain)
      adminName = "${config.networking.hostName}.tail27b080.ts.net";
      adminPort = 7701;
      adminCert = pkgs.writeShellScript "saarthi-hub-admin-cert" ''
        set -eu
        # at boot tailscaled may be up without its network map yet, and `tailscale cert` then
        # fails ("no netmap available", ghost001 2026-12-11): wait until it is running
        for _ in $(seq 90); do
          ${config.services.tailscale.package}/bin/tailscale status --peers=false >/dev/null 2>&1 && break
          sleep 2
        done
        tmp=$(mktemp -d)
        trap 'rm -rf "$tmp"' EXIT
        ${config.services.tailscale.package}/bin/tailscale cert \
          --cert-file "$tmp/crt" --key-file "$tmp/key" ${adminName}
        # replaced whole, never half-written, for the hub's hourly re-read
        install -m 0644 -o saarthi-hub -g saarthi-hub "$tmp/crt" ${dataDir}/admin.crt.new
        install -m 0600 -o saarthi-hub -g saarthi-hub "$tmp/key" ${dataDir}/admin.key.new
        mv -f ${dataDir}/admin.key.new ${dataDir}/admin.key
        mv -f ${dataDir}/admin.crt.new ${dataDir}/admin.crt
      '';
      # Before the rename the hub was rc2s2-hub with its record in /srv/rc2s2.
      # On the first start after the switch (which has stopped the old unit),
      # copy that record over, as root, and give it to the new user; the old
      # directory stays as a backup. A no-op once hub.db exists here.
      migrate = pkgs.writeShellScript "saarthi-hub-migrate" ''
        set -eu
        old=/srv/rc2s2
        new=${dataDir}
        if [ -e "$old/hub.db" ] && [ ! -e "$new/hub.db" ]; then
          install -d -m 0750 -o saarthi-hub -g saarthi-hub "$new"
          cp -p "$old"/hub.db* "$new"/
          chown saarthi-hub:saarthi-hub "$new"/hub.db*
          echo "saarthi-hub: copied the hub record from $old to $new"
        fi
      '';
    in
    {
      imports = [ inputs.saarthi.nixosModules.saarthi-hub ];

      options.rebelfleet.saarthi-hub.enable = lib.mkEnableOption "the saarthi hub for ank's fleet";

      config = lib.mkIf config.rebelfleet.saarthi-hub.enable (
        {
          services.saarthi-hub = {
            enable = true;
            # Persist the SQLite record on the data volume (survives
            # reprovisioning); reachable over the tailnet only.
            inherit dataDir;
            listen = "0.0.0.0:7700";
            openFirewall = false;
            # and as `saarthi-hub:7700` on the leoank tailnet, where ank's nodes are
            tailnets.leoank.authKeyFile = config.age.secrets.saarthiHubTailnetKey.path;
            nodeTokensFile = config.age.secrets.saarthiNodeTokens.path;
            clientTokensFile = config.age.secrets.saarthiClientTokens.path;
            claudeTokensFile = config.age.secrets.saarthiClaudeTokens.path;
            secretsKeyFile = config.age.secrets.saarthiSecretsKey.path;
            # a throwaway Haiku turn per Claude account about every half hour keeps
            # every account's usage fresh (saarthi ADR-0043); ghost001 allows headless
            # sessions and has no Claude login of its own
            usageProbeNode = "ghost001";
            ntfy = "http://127.0.0.1:2586/saarthi";
            # opened on tailscale0 below, not by the module's openFirewall
            admin = {
              listen = "0.0.0.0:${toString adminPort}";
              origin = "https://${adminName}:${toString adminPort}";
              certFile = "${dataDir}/admin.crt";
              keyFile = "${dataDir}/admin.key";
            };
          };
          networking.firewall.interfaces.tailscale0.allowedTCPPorts = [ adminPort ];

          # the admin page's certificate, before the hub's first start and daily after
          systemd.services.saarthi-hub-admin-cert = {
            description = "TLS certificate for the saarthi hub's admin page";
            after = [
              "tailscaled.service"
              "network-online.target"
            ];
            wants = [ "network-online.target" ];
            unitConfig.RequiresMountsFor = dataDir;
            serviceConfig = {
              Type = "oneshot";
              ExecStart = adminCert;
              # and a later try if it still fails (tailscale down longer, the CA unreachable)
              Restart = "on-failure";
              RestartSec = 30;
            };
            unitConfig.StartLimitIntervalSec = 600;
            unitConfig.StartLimitBurst = 5;
          };
          systemd.timers.saarthi-hub-admin-cert = {
            wantedBy = [ "timers.target" ];
            timerConfig = {
              OnCalendar = "daily";
              RandomizedDelaySec = "1h";
              Persistent = true;
            };
          };
          systemd.services.saarthi-hub.wants = [ "saarthi-hub-admin-cert.service" ];
          systemd.services.saarthi-hub.after = [ "saarthi-hub-admin-cert.service" ];

          # `+`: runs as root, outside the service's sandbox, before the hub starts.
          systemd.services.saarthi-hub.serviceConfig.ExecStartPre = [ "+${migrate}" ];

          # Self-hosted ntfy for push. base-url is the tailnet name so the
          # phone can register UnifiedPush endpoints and subscribe; no auth,
          # single operator on a private tailnet.
          services.ntfy-sh = {
            enable = true;
            settings = {
              base-url = "http://ghost001:2586";
              listen-http = ":2586";
              behind-proxy = false;
              auth-default-access = "read-write";
            };
          };
        }
        # a machine without agenix has no `age` option to define, even under a false condition
        // lib.optionalAttrs (options ? age) {
          age.secrets = {
            saarthiNodeTokens = {
              rekeyFile = ../../secrets/ank/saarthiNodeTokens.age;
              owner = "saarthi-hub";
              group = "saarthi-hub";
            };
            saarthiClientTokens = {
              rekeyFile = ../../secrets/ank/saarthiClientTokens.age;
              owner = "saarthi-hub";
              group = "saarthi-hub";
            };
            # The hub's own identity on ank's leoank tailnet (`saarthi-hub` there, saarthi
            # ADR-0048), where the nodes join with the same anklab key; readable by the service.
            saarthiHubTailnetKey = {
              rekeyFile = ../../secrets/anklab/leoankTsAuthKey.age;
              owner = "saarthi-hub";
              group = "saarthi-hub";
            };
            saarthiClaudeTokens = {
              rekeyFile = ../../secrets/ank/saarthiClaudeTokens.age;
              owner = "saarthi-hub";
              group = "saarthi-hub";
            };
            # agenix-rekey's own `hex` generator makes 24 bytes; the hub wants 32
            saarthiSecretsKey = {
              rekeyFile = ../../secrets/ank/saarthiSecretsKey.age;
              generator.script = { pkgs, ... }: "${pkgs.openssl}/bin/openssl rand -hex 32";
              owner = "saarthi-hub";
              group = "saarthi-hub";
            };
          };
        }
      );
    };
}
