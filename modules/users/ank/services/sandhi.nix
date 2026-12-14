# sandhi — each machine on ank's leoank tailnet through a tsnet identity of its own (a
# dutavas), whatever tailnet its system tailscaled is on (ADR-0021). The daemon is the
# sandhi flake's home-manager module (sandhi ADR-0006): `sandhi up` as a launchd agent or
# systemd user service, `sandhi` on PATH.
#
# Every machine publishes its sshd into leoank (22 -> 127.0.0.1:22) and reaches leoank's
# peers as `<peer>.leoank` through `ProxyCommand sandhi connect %h %p`, written to
# ~/.ssh/config.d/sandhi. A home whose ssh config home-manager manages includes it; rogue's
# ~/.ssh/config is hand-written and includes it by hand (`Include config.d/*` at the top).
#
# On leoank each dutavas is `sandhi-<host>`, so an old device keeping the bare host name
# never takes it from it: `ssh sandhi-ghost001.leoank`. The system tailnet (runxi on all
# three today) is not a sandhi backend: those peers stay reachable as before. Where the host
# bundle sets `ank.host.sandhiRunxi` (rogue), runxi is one too, as `sandhi-<host>`, for
# `sandhi peers` across both: no forwards, no domains, and only `<peer>.runxi.internal`
# routed to sandhi by the machine (machines/rogue.nix), as tailscaled answers runxi's own.
#
# Where the host bundle sets `ank.host.sandhiTun`, every port of every leoank peer is reached
# by its real name by any program (sandhi phase 2): sandhi's DNS answers leoank's domain with
# an address in 198.19.0.0/16 and its TUN carries the flows. That needs root, given by
# sandhi's system modules (sandhi ADR-0010) with the `sandhi` features below: on Linux
# `sandhi0`, its route and rule, and resolved sending the domain to sandhi's DNS (resolved
# must be on); on darwin the root helper's launchd daemon, which hands sandhi a `utun` and
# keeps /etc/resolver/<domain>. A machine imports both, `inputs.sandhi.nixosModules.sandhi`
# or `darwinModules.sandhi` and the feature.
#
# mosh to a peer by name goes through sandhi too (sandhi phase 3, EXP-20261211-c4ywwn): every
# machine forwards UDP 60001-60010 to itself, where mosh-server listens, and has mosh; where
# the TUN is, `mosh` is `mosh -p 60001:60010 --experimental-remote-ip=local`, so mosh-server
# takes a forwarded port and the client resolves the name itself, through sandhi's DNS:
# `mosh sandhi-ghost001.tail73031.ts.net` (not `.leoank`, which only ssh's ProxyCommand
# knows). Not to the sparks: ssh runs a command there outside the proot home that has mosh.
#
# Where the TUN is, leoank's peers also have sandhi's own short names, which do not depend on
# the system tailscaled's tailnet (sandhi ADR-0012): `ssh sandhi-ghost001.leoank.internal`,
# `ping`, `mosh` and anything else; HTTPS by them fails certificate checks.
{ ... }:
let
  # leoank's MagicDNS domain, so `<peer>.tail73031.ts.net` goes through sandhi; one list for
  # the daemon and the system's DNS routing, which must agree.
  domains = [ "tail73031.ts.net" ];
  system = {
    networking.sandhi = {
      enable = true;
      user = "ank";
      # and sandhi's own names for leoank's peers, `<peer>.leoank.internal` (sandhi ADR-0012):
      # the system's routing only, as sandhi owns the zone for its `leoank` backend
      domains = domains ++ [ "leoank.internal" ];
    };
  };
in
{
  flake-file.inputs.sandhi = {
    url = "github:leoank/sandhi";
    inputs.nixpkgs.follows = "nixpkgs-unstable";
    # The notebook CLI of its dev shell and checks; ours (users/ank/dev/yajna.nix).
    inputs.yajna.follows = "yajna";
  };

  # One bundle for every machine; the host bundle (host.nix) gives the name (`sandhi-<host>` on
  # leoank) and where the leoank key comes from: a home secret (the `secrets` bundle), at a
  # fixed path since launchd does not expand agenix's default per-user temporary directory,
  # or, on ghost001, which has no home secrets, a system secret owned by ank
  # (machines/ghost001.nix), decrypted at activation, before the lingering user services.
  flake.neusis.users.ank.hmBundles.sandhi =
    {
      config,
      inputs,
      lib,
      pkgs,
      ...
    }:
    let
      h = config.ank.host;
      home = h.secrets == "home";
      proot = config.neusis.proot-home.enable or false;
    in
    {
      imports = [ inputs.sandhi.homeModules.sandhi ];

      services.sandhi = {
        enable = true;
        backends.leoank = {
          inherit domains;
          forwards = [
            {
              port = 22;
              to = "127.0.0.1:22";
            }
          ]
          # mosh-server's ports
          ++ map (port: {
            inherit port;
            to = "127.0.0.1:${toString port}";
            protocol = "udp";
          }) (lib.range 60001 60010)
          # ghost001 runs yajna's hub (yajna ADR-0049, EXP-20261214-g3c206): every machine's
          # yajna node dials it here, `sandhi-ghost001.tail73031.ts.net:7465`
          ++ lib.optional (h.name == "ghost001") {
            port = 7465;
            to = "127.0.0.1:7465";
          };
          tailnet = {
            hostname = "sandhi-${h.name}";
            authKeyFile =
              if home then config.age.secrets.sandhiLeoankTsAuthKey.path else "/run/agenix/sandhiLeoankTsAuthKey";
          };
        };
        backends.runxi = lib.mkIf h.sandhiRunxi {
          tailnet = {
            hostname = "sandhi-${h.name}";
            authKeyFile = config.age.secrets.sandhiRunxiTsAuthKey.path;
          };
        };
      };
      # The TUN from what the system made: the device by name on Linux, the root helper's
      # socket on darwin; the DNS on the modules' default, 127.0.0.1:53053.
      services.sandhi.tun = lib.mkIf h.sandhiTun (
        if pkgs.stdenv.isDarwin then { helper = "/var/run/sandhi-helper.sock"; } else { device = "sandhi0"; }
      );
      # mosh's client and server, and the client's ports and name lookup for sandhi's peers
      home.packages = lib.mkIf (!proot) [ pkgs.mosh ];
      home.shellAliases = lib.mkIf (h.sandhiTun && !proot) {
        mosh = "mosh -p 60001:60010 --experimental-remote-ip=local";
      };
      # On Linux the agenix user unit decrypts the key, which a first join needs; start after it.
      systemd.user.services.sandhi.Unit = lib.mkIf (home && pkgs.stdenv.isLinux) {
        Wants = [ "agenix.service" ];
        After = [ "agenix.service" ];
      };

      # The binary by its store path: ssh may run from a GUI app without the profile on PATH.
      # Not in a spark's proot home, whose ~/.ssh is the real one every LMB machine shares
      # (neusis.proot-home.bindBack), where a store path in the proot store means nothing.
      home.file.".ssh/config.d/sandhi" = lib.mkIf (!proot) {
        text = ''
          Host *.leoank *.tail73031.ts.net
            ProxyCommand ${lib.getExe config.services.sandhi.package} connect %h %p
        '';
      };
      programs.ssh.includes = lib.mkIf (!proot) [ "config.d/sandhi" ];
    };

  # The leoank key as a home secret (with the `secrets` bundle, where the home has them;
  # ghost001's is its system secret).
  flake.neusis.users.ank.hmBundles.sandhi-secrets =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      h = config.ank.host;
      home = h.secrets == "home";
    in
    {
      age.secrets = lib.mkIf home {
        sandhiLeoankTsAuthKey = {
          rekeyFile = ../../../secrets/anklab/leoankTsAuthKey.age;
          path = "${config.home.homeDirectory}/.config/sandhi/leoank-authkey";
        };
        # anklab's runxi key, where the host has sandhi on runxi too
        sandhiRunxiTsAuthKey = lib.mkIf h.sandhiRunxi {
          rekeyFile = ../../../secrets/anklab/runxiTsAuthKey.age;
          path = "${config.home.homeDirectory}/.config/sandhi/runxi-authkey";
        };
      };
    };

  # What sandhi's TUN needs from root, for ank's sandhi on the machines that import it.
  flake.neusis.features.nixos.sandhi = system;
  flake.neusis.features.darwin.sandhi = system;
}
