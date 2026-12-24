24 of 46 values equal:

- administration tools
- bond
- boot.kernelParams
- fileSystems
- firewall.enable
- firewall.everywhere
- group.imaging
- groups of the capabilities
- infiniband
- libvirt
- never sleeps
- nfs.exports
- nfs.server
- nvidia
- ollama
- podman
- pool.datasets
- pool.mode
- pool.options
- ssh
- user manager restarts
- zfs.scrub and trim
- zfs.snapshot timers
- zfs.snapshots

| Differs | the lab's oppy | the example with its site data |
|---|---|---|
| an administrator's groups | `{"only here": ["docker", "podman"]}` | `{"only here": []}` |
| boot.binfmt | `{"only here": ["aarch64-linux"]}` | `{"only here": []}` |
| boot.extraModprobeConfig | `{"only here": []}` | `{"only here": ["options nfs nfs4_disable_idmapping=0"]}` |
| boot.kernelModules | `{"only here": ["ctr", "tls"]}` | `{"only here": []}` |
| closed or open: sudo without a password | `true` | `false` |
| dataset datasets | `{"dedup": "off"}` | `{}` |
| dataset scratch | `{"com.sun:auto-snapshot:daily": "false", "com.sun:auto-snapshot:frequent": "false", "com.sun:auto-snapshot:hourly": "false", "com.sun:auto-snapshot:monthly": "false", "com.sun:auto-snapshot:weekly": "false", "compression": "lz4"}` | `{}` |
| dataset tools | `{"dedup": "off"}` | `{}` |
| dataset users | `{"com.sun:auto-snapshot:frequent": "false", "com.sun:auto-snapshot:hourly": "false", "dedup": "off"}` | `{}` |
| dataset users/_archive | `{"com.sun:auto-snapshot:frequent": "false", "com.sun:auto-snapshot:hourly": "false", "com.sun:auto-snapshot:weekly": "false"}` | `{}` |
| exporters | `{"only here": []}` | `{"only here": ["ipmi"]}` |
| exporters' flags | `{"ipmi": []}` | `{"ipmi": ["--native-ipmi"]}` |
| firewall.interfaces | `{"tailscale0": ["443", "80", "8888"]}` | `{"<cable>": ["2049"], "podman*": ["53"], "tailscale0": ["9100", "9134", "9290", "9835"], "virbr0": ["53"]}` |
| firewall.rules | `"iifname \"<cable>\" ip saddr <address> tcp dport { 111, 2049, 20048 } accept\niifname \"<cable>\" ip saddr <address> udp dport { 111, 2049, 20048 } accept\niifname \"tailscale0\" ip saddr <address> tcp dport { 5556, 18080, 18081 } accept"` | `""` |
| limits for one user | `{"only here": ["user-<uid>"]}` | `{"only here": []}` |
| metrics on the server | `{"grafana": true, "loki": true, "nginx": true, "prometheus": true}` | `{"grafana": false, "loki": false, "nginx": false, "prometheus": false}` |
| ollama.modelsDir | `"/var/lib/ollama/models"` | `"/work/tools/ollama"` |
| pool.root | `{"com.sun:auto-snapshot:daily": "true", "com.sun:auto-snapshot:frequent": "false", "com.sun:auto-snapshot:hourly": "false", "com.sun:auto-snapshot:monthly": "true", "com.sun:auto-snapshot:weekly": "false"}` | `{}` |
| services started | `{"only here": ["NetworkManager", "NetworkManager-dispatcher", "cslab-setup-directories", "dex", "grafana", "home-manager-<user>", "loki", "mandb", "marimohub", "mongodb", "nginx", "overleaf-chat", "overleaf-clsi", "overleaf-contacts", "overleaf-docstore", "overleaf-document-updater", "overleaf-filestore", "overleaf-git-bridge", "overleaf-history-v1", "overleaf-migrations", "overleaf-mongo-rs-init", "overleaf-notifications", "overleaf-project-history", "overleaf-real-time", "overleaf-references", "overleaf-secrets-init", "overleaf-web", "prometheus", "redis-overleaf", "tailscale-disable-key-expiry", "tailscale-force-claim", "tailscaled-autoconnect", "tailscaled-set", "wpa_supplicant"]}` | `{"only here": ["home-manager-<user>", "neusis-shared-data", "neusis-tailscale-autoconnect", "prometheus-ipmi-exporter"]}` |
| zfs.forceImport | `[true, true]` | `[false, false]` |
| zfs.import at activation | `true` | `false` |
| zfs.pools imported by name | `{"only here": []}` | `{"only here": ["work"]}` |
