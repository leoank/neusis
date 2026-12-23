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
# routed to sandhi by the machine (fleet/labs/anklab/machines/rogue.nix), as tailscaled answers runxi's own.
#
# Where the host bundle sets `ank.host.sandhiTun`, every port of every leoank peer is reached
# by its real name by any program (sandhi phase 2): sandhi's DNS answers leoank's domain with
# an address in 198.19.0.0/16 and its TUN carries the flows. That needs root, given by
# sandhi's system modules (sandhi ADR-0010) through `rebelfleet.sandhi.enable`: on Linux
# `sandhi0`, its route and rule, and resolved sending the domain to sandhi's DNS (resolved
# must be on); on darwin the root helper's launchd daemon, which hands sandhi a `utun` and
# keeps /etc/resolver/<domain>.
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
#
# Where the host bundle sets `ank.host.sandhiIroh`, the machine is also on anklab-iroh, an iroh
# backend (sandhi ADR-0014): sandhi to sandhi by endpoint id, with no control server and never
# through a tailnet. Each machine's key is a secret of its own, `<host>SandhiIrohKey`, made by
# `EDITOR="sandhi key new" agenix edit` (its id, printed then, goes in `irohRoster`); the relay
# every member is homed on is ghost001's, `sandhi-iroh.leoank.me` (`rebelfleet.sandhi.relay`
# below, serving only the roster's ids). The same forwards as on leoank but yajna's hub;
# `ssh rogue.anklab-iroh`, and where the TUN is, `rogue.anklab-iroh.internal` for any program
# once the machine routes `anklab-iroh.internal` to sandhi (machines/<host>.nix).
{ self, inputs, ... }:
let
  # leoank's MagicDNS domain, so `<peer>.tail73031.ts.net` goes through sandhi; one list for
  # the daemon and the system's DNS routing, which must agree.
  domains = [ "tail73031.ts.net" ];
  system =
    upstream:
    { config, lib, ... }:
    {
      imports = [ upstream ];

      options.rebelfleet.sandhi.enable = lib.mkEnableOption "what ank's sandhi needs from root for its TUN";

      config.networking.sandhi = lib.mkIf config.rebelfleet.sandhi.enable {
        enable = true;
        user = "ank";
        # and sandhi's own names for leoank's peers, `<peer>.leoank.internal` (sandhi ADR-0012):
        # the system's routing only, as sandhi owns the zone for its `leoank` backend. First,
        # before those a machine adds.
        domains = lib.mkBefore (domains ++ [ "leoank.internal" ]);
      };
    };
  # anklab-iroh's members by endpoint id (`sandhi key id`), and the relay they are homed on
  irohRoster = {
    rogue = "0e76836163af7826a7100587213d8acb41a4e45279ff2aa8ddc41a1e672b79e1";
    ghost001 = "16b6160bc364a847b0db832d82606fd2fb42facc6d95944d81d441385d56746b";
    karkinos = "86e01eed1ea4a72d2d1279f92c2b2393c237d55a306576fe1550ce62eff5b263";
    oppy = "84c5675a12cad820013c3060299ad2b578b2924b3d301114b462d6541ff90a1c";
    spirit = "62e1a6b682c90d0b12a4ae1c5f47256e2207e8920e994fca464566911bff07e5";
    curiosity = "cd57dd079a0ae9478c20ea010fdf897b7da366b8bd496af21e73f2adeeee7431";
    lgspark1 = "705ff676e56e87a3e5511c83cf0a1d914ddbddd11caf785a7152ddcea537eb6e";
    lgspark3 = "c01634fd5f803e76eafbbe935a18ba0bedb3e941f2bb0936f6a0ee7cef5ce0a9";
    lgspark4 = "66c0bc791cda7fc98d410ea618c29d6ed395404405923653decca21e30c91a07";
    lgspark5 = "c16a8817def27dcd7fa6c36521bc2552d0b4f00692a965945c4f4e55967600f7";
  };
  irohRelay = "sandhi-iroh.leoank.me";
  # ssh and mosh-server, published on every backend
  forwards =
    lib:
    [
      {
        port = 22;
        to = "127.0.0.1:22";
      }
    ]
    ++ map (port: {
      inherit port;
      to = "127.0.0.1:${toString port}";
      protocol = "udp";
    }) (lib.range 60001 60010);
in
{
  flake-file.inputs.sandhi = {
    url = "github:leoank/sandhi";
    inputs.nixpkgs.follows = "nixpkgs-unstable";
    # The notebook CLI of its dev shell and checks; ours (fleet/users/ank/dev/yajna.nix).
    inputs.yajna.follows = "yajna";
  };

  # One bundle for every machine; the host bundle (host.nix) gives the name (`sandhi-<host>` on
  # leoank) and where the leoank key comes from: a home secret (the `secrets` bundle), at a
  # fixed path since launchd does not expand agenix's default per-user temporary directory,
  # or, on ghost001, which has no home secrets, a system secret owned by ank
  # (fleet/labs/anklab/machines/ghost001.nix), decrypted at activation, before the lingering user services.
  flake.neusis.users.ank.bundles.sandhi =
    {
      config,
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
      imports = [
        inputs.sandhi.homeModules.sandhi
      ];

      # macOS with ank's key (rogue): sandhi runs a copy signed as dev.leoank.sandhi, so its
      # Local Network grant survives sandhi updates (ADR-0022, ADR-0033); the home's signing
      # job reloads the agent onto each new copy. The launcher is also what ssh's
      # ProxyCommand runs, so `sandhi connect` is the same program.
      services.sandhi.package = lib.mkIf config.neusis.signing.enable config.neusis.signing.programs.sandhi.launcher;
      neusis.signing.programs.sandhi = lib.mkIf config.neusis.signing.enable {
        identifier = "dev.leoank.sandhi";
        program = lib.getExe inputs.sandhi.packages.${pkgs.stdenv.hostPlatform.system}.sandhi;
        restart = [ "org.nix-community.home.sandhi" ];
      };

      services.sandhi = {
        enable = true;
        backends.leoank = {
          inherit domains;
          forwards =
            forwards lib
          # ghost001 runs yajna's hub (yajna ADR-0049, EXP-20261214-g3c206): every machine's
          # yajna node dials it here, `sandhi-ghost001.tail73031.ts.net:7465`
          ++ lib.optional (config.neusis.host.name == "ghost001") {
            port = 7465;
            to = "127.0.0.1:7465";
          };
          tailnet = {
            hostname = "sandhi-${config.neusis.host.name}";
            authKeyFile =
              if home then config.age.secrets.sandhiLeoankTsAuthKey.path else "/run/agenix/sandhiLeoankTsAuthKey";
          };
        };
        backends.runxi = lib.mkIf h.sandhiRunxi {
          tailnet = {
            hostname = "sandhi-${config.neusis.host.name}";
            authKeyFile = config.age.secrets.sandhiRunxiTsAuthKey.path;
          };
        };
        backends.anklab-iroh = lib.mkIf h.sandhiIroh {
          forwards = forwards lib;
          iroh = {
            keyFile = if home then config.age.secrets.sandhiIrohKey.path else "/run/agenix/sandhiIrohKey";
            relay = "https://${irohRelay}/";
            peers = irohRoster;
          };
        };
      };
      # The TUN from what the system made: the device by name on Linux, the root helper's
      # socket on darwin; the DNS on the modules' default, 127.0.0.1:53053.
      services.sandhi.tun = lib.mkIf h.sandhiTun (
        if pkgs.stdenv.hostPlatform.isDarwin then { helper = "/var/run/sandhi-helper.sock"; } else { device = "sandhi0"; }
      );
      # mosh's client and server, and the client's ports and name lookup for sandhi's peers
      home.packages = lib.mkIf (!proot) [ pkgs.mosh ];
      home.shellAliases = lib.mkIf (h.sandhiTun && !proot) {
        mosh = "mosh -p 60001:60010 --experimental-remote-ip=local";
      };
      # On Linux the agenix user unit decrypts the key, which a first join needs; start after it.
      systemd.user.services.sandhi.Unit = lib.mkIf (home && pkgs.stdenv.hostPlatform.isLinux) {
        Wants = [ "agenix.service" ];
        After = [ "agenix.service" ];
      };

      # The binary by its store path: ssh may run from a GUI app without the profile on PATH.
      # Not in a spark's proot home, whose ~/.ssh is the real one every LMB machine shares
      # (neusis.proot-home.bindBack), where a store path in the proot store means nothing.
      home.file.".ssh/config.d/sandhi" = lib.mkIf (!proot) {
        text = ''
          Host *.leoank ${lib.optionalString h.sandhiIroh "*.anklab-iroh "}*.tail73031.ts.net
            ProxyCommand ${lib.getExe config.services.sandhi.package} connect %h %p
        '';
      };
      programs.ssh.includes = lib.mkIf (!proot) [ "config.d/sandhi" ];
    };

  # The leoank key as a home secret (with the `secrets` bundle, where the home has them;
  # ghost001's is its system secret).
  flake.neusis.users.ank.bundles.sandhi-secrets =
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
        # this machine's anklab-iroh key, where the host is on it
        sandhiIrohKey = lib.mkIf h.sandhiIroh {
          rekeyFile = ../../../secrets/ank/${config.neusis.host.name}SandhiIrohKey.age;
          path = "${config.home.homeDirectory}/.config/sandhi/iroh-key";
        };
      };
    };

  # What sandhi's TUN needs from root, for ank's sandhi on the machines that enable it.
  flake.neusis.modules.nixos.sandhi = system inputs.sandhi.nixosModules.sandhi;
  flake.neusis.modules.darwin.sandhi = system inputs.sandhi.darwinModules.sandhi;

  # The relay anklab-iroh's members are homed on (sandhi's `nixosModules.sandhi-relay`): `https://sandhi-iroh.leoank.me/`, a DNS-only record to the
  # machine (fleet/infra/cloudflare-leoank.nix), with a Let's Encrypt certificate of its own, TCP 443
  # and UDP 7842 open (fleet/infra/oci-anklab.nix), for the roster's ids only.
  flake.neusis.modules.nixos.sandhi-relay =
    { config, lib, ... }:
    {
      imports = [ inputs.sandhi.nixosModules.sandhi-relay ];

      options.rebelfleet.sandhi.relay.enable = lib.mkEnableOption "the relay of the anklab-iroh backend";

      config.services.sandhi-relay = lib.mkIf config.rebelfleet.sandhi.relay.enable {
        enable = true;
        url = "https://${irohRelay}/";
        contact = "ank@leoank.me";
        allow = builtins.attrValues irohRoster;
        openFirewall = true;
      };
    };
}
