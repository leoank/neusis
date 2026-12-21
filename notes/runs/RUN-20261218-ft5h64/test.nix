# EXP-20261218-ft2vw8: the lab's cache module (machines/common/cache.nix, with attic on spirit)
# in three VMs as in RUN-20261218-e7ycvf; oppy's harmonia made unreachable, then builds and a
# substitution of 21 new paths on karkinos, timed, with oppy logging each SYN it drops.
{
  lab,
  plain,
  nixpkgs ? builtins.fetchTree {
    type = "github";
    owner = "NixOS";
    repo = "nixpkgs";
    rev = "a32edd7654519351e48e80372a928df336394670";
    narHash = "sha256-RjR8AyvGlWuw16XRj7C1YDEw4E27ciuyPeB2nDMzgTU=";
  },
}:
let
  pkgs = import nixpkgs { system = "x86_64-linux"; };
  inherit (pkgs) lib;
  labSrc = builtins.path {
    path = lab;
    name = "lab";
    filter = p: _: baseNameOf p != ".git";
  };
  plainSrc = builtins.path {
    path = plain;
    name = "cache-test-secrets";
  };
  # agenix's interface as the modules use it: `file` is the .age path in the repo; the stub
  # maps it to the test plaintext of the same name under `plain`
  ageStub =
    { config, ... }:
    {
      options.age.secrets = lib.mkOption {
        type = lib.types.attrsOf (
          lib.types.submodule (
            { name, ... }:
            {
              options = {
                file = lib.mkOption { type = lib.types.path; };
                path = lib.mkOption {
                  type = lib.types.str;
                  default = "/run/agenix/${name}";
                };
              };
            }
          )
        );
        default = { };
      };
      config.systemd.tmpfiles.rules = [ "d /run/agenix 0751 root root -" ] ++ lib.mapAttrsToList (
        _: s:
        "C+ ${s.path} 0400 root root - ${plainSrc}/${lib.removePrefix "${labSrc}/secrets/" (toString s.file)}"
      ) config.age.secrets;
    };
  # the lab's tailscale0-only ports, on the test network
  firewall = {
    networking.nftables.enable = true;
    networking.firewall.interfaces.eth1.allowedTCPPorts = [
      5000
      8080
    ];
  };
  probe = pkgs.writeText "probe.nix" ''
    derivation {
      name = "cache-probe";
      system = "x86_64-linux";
      builder = "${pkgs.bash}/bin/bash";
      args = [ "-c" "echo probe-$NONCE > $out" ];
      NONCE = builtins.getEnv "NONCE";
    }
  '';
  # 20 independent new leaves and a top that depends on them: 21 paths no cache has
  wide = pkgs.writeText "wide.nix" ''
    let
      nonce = builtins.getEnv "NONCE";
      leaf = i: derivation {
        name = "wide-leaf-''${toString i}";
        system = "x86_64-linux";
        builder = "${pkgs.bash}/bin/bash";
        args = [ "-c" "echo $NONCE-$I > $out" ];
        NONCE = nonce;
        I = toString i;
      };
    in
    derivation {
      name = "wide-top";
      system = "x86_64-linux";
      builder = "${pkgs.bash}/bin/bash";
      args = [ "-c" "for f in $leaves; do echo $f; done > $out" ];
      leaves = builtins.genList leaf 20;
      NONCE = nonce;
    }
  '';
  common = {
    imports = [
      ageStub
      tailnetName
      firewall
      "${labSrc}/machines/common/cache.nix"
    ];
    nix.enable = true;
    nix.settings.sandbox = false;
    nix.settings.experimental-features = [ "nix-command" ];
    users.users.alice.isNormalUser = true;
    environment.systemPackages = [ pkgs.attic-client ];
    environment.etc."probe.nix".source = probe;
    environment.etc."wide.nix".source = wide;
  };
  # the lab's tailnet name, which cache.nix reads to leave the machine itself out of its peers
  tailnetName =
    { config, ... }:
    {
      options.neusis.tailscale.hostName = lib.mkOption {
        type = lib.types.str;
        default = config.networking.hostName;
      };
    };
in
pkgs.testers.runNixOSTest {
  name = "exp-unreachable-peer";
  nodes = {
    spirit = {
      imports = [
        common
        "${labSrc}/machines/spirit/attic.nix"
      ];
      virtualisation.diskSize = 4096;
    };
    oppy = common;
    karkinos = common;
  };
  testScript = ''
    import time

    def obs(what, value):
        print(f"OBS {what} {value}", flush=True)

    start_all()
    for m in (spirit, oppy, karkinos):
        m.wait_for_unit("harmonia.socket")
    spirit.wait_for_unit("attic-cache.service")
    obs("karkinos.nix", karkinos.succeed("nix --version").strip())
    obs("karkinos.substituters", karkinos.succeed("nix config show substituters").strip().replace(" ", ","))

    def ports():
        out = oppy.succeed("dmesg -c | grep -o 'SYN5000.*SPT=[0-9]*' | grep -o 'SPT=[0-9]*' | sort -u | wc -l || true")
        return int(out.strip().splitlines()[0])

    def timed(label, cmd, nonce):
        oppy.succeed("dmesg -C")
        t0 = time.time()
        rc, out = karkinos.execute(f"set -o pipefail; NONCE={nonce} timeout 1200 {cmd} 2>/tmp/err | tail -1")
        s = round(time.time() - t0)
        disabled = karkinos.succeed("grep -c 'disabling binary cache' /tmp/err || true").strip().splitlines()[0]
        new = karkinos.succeed("grep -c '^building' /tmp/err || true").strip().splitlines()[0]
        obs(label, f"rc={rc},s={s},oppy_ports={ports()},disabling_msgs={disabled},built={new}")
        karkinos.succeed("tail -3 /tmp/err >&2 || true")

    # baseline, everything up
    timed("up.wide_build", "nix-build /etc/wide.nix --no-out-link -j 4", "b0")

    oppy.succeed("nft add table inet t; nft add chain inet t c '{ type filter hook input priority -10; }'")
    oppy.succeed("nft add rule inet t c tcp dport 5000 tcp flags syn log prefix '\"SYN5000 \"' drop")
    oppy.succeed("nft add rule inet t c tcp dport 5000 drop")

    # H1 and H2: two builds of 21 new paths, one after the other, then one path
    timed("down.wide_build_1", "nix-build /etc/wide.nix --no-out-link -j 4", "b1")
    timed("down.wide_build_2", "nix-build /etc/wide.nix --no-out-link -j 4", "b2")
    timed("down.one_path", "nix-build /etc/probe.nix --no-out-link", "b3")

    # H3: 21 new paths built on spirit, substituted by karkinos from spirit's harmonia
    top = spirit.succeed("NONCE=s1 nix-build /etc/wide.nix --no-out-link").strip()
    timed("down.wide_substitute", f"nix-store -r {top}", "x")
    obs("karkinos.has_closure", karkinos.succeed(f"nix-store -qR {top} | grep -c wide-").strip())
  '';
}
