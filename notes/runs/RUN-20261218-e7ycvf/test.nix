# EXP-20261218-e7thr5 H2-H5: the lab's cache modules (machines/common/cache.nix on all three,
# machines/spirit/attic.nix on spirit) on its nixpkgs, in three VMs named as the machines, with
# test secrets from `scripts/cache-secrets.sh --plain` and a stub for agenix's `age.secrets`
# that puts each plaintext file where agenix would.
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
  name = "exp-harmonia-attic";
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
    import json, time

    def obs(what, value):
        print(f"OBS {what} {value}", flush=True)

    hpub = open("${plainSrc}/harmonia-signing-key.pub").read().strip()
    apub = open("${plainSrc}/attic-signing-key.pub").read().strip()
    hname, aname = hpub.split(":")[0], apub.split(":")[0]
    lab = (spirit, oppy, karkinos)

    def sigs(m, out):
        info = json.loads(m.succeed(f"nix path-info --json {out}"))
        entry = info[out] if isinstance(info, dict) else info[0]
        return sorted(s.split(":")[0] for s in entry.get("signatures", []))

    def narinfo(out):
        return out.split('/')[-1][:32] + ".narinfo"

    def build(m, user=None):
        cmd = "NONCE=$RANDOM nix-build /etc/probe.nix --no-out-link"
        return m.succeed(f"su alice -c '{cmd}'" if user else cmd).strip()

    start_all()
    for m in lab:
        m.wait_for_unit("harmonia.socket")
        obs(f"{m.name}.substituters", m.succeed("nix config show substituters").strip().replace(" ", ","))
        keys = m.succeed("nix config show trusted-public-keys")
        obs(f"{m.name}.trusts_both_keys", hpub in keys and apub in keys)
        obs(f"{m.name}.watch_store_unit", m.execute("systemctl cat attic-watch-store")[0] == 0)
    spirit.wait_for_unit("attic-cache.service")

    # H5: harmonia and atticd side by side on spirit
    obs("spirit.listening", spirit.succeed("ss -Hltn | awk '{print $4}' | grep -E ':(5000|8080)$' | sort | tr '\\n' ' '").strip())
    obs("spirit.harmonia_info", spirit.succeed("curl -sf http://127.0.0.1:5000/nix-cache-info | tr '\\n' ' '").strip())
    obs("spirit.attic_info", spirit.succeed("curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:8080/neusis/nix-cache-info").strip())

    # H2: alice builds on oppy; karkinos and spirit fetch it from oppy's harmonia, no push
    out = build(oppy, user="alice")
    obs("oppy.built", out)
    obs("attic_has_it", spirit.execute(f"curl -sf http://127.0.0.1:8080/neusis/{narinfo(out)}")[0] == 0)
    for m in (karkinos, spirit):
        obs(f"{m.name}.had_it", m.execute(f"nix-store --check-validity {out}")[0] == 0)
        m.succeed(f"nix-store -r {out}")
        obs(f"{m.name}.fetched", m.succeed(f"cat {out}").strip())
        obs(f"{m.name}.sigs", sigs(m, out))

    # H3: a path pushed to attic with a user token (as CI or ank's machines would) reaches a lab
    # machine from attic; karkinos's harmonia is stopped so only attic has it
    tok = open("${plainSrc}/attic/users/ank.age").read().strip()
    out2 = build(karkinos)
    karkinos.succeed(f"su alice -c 'attic login me http://spirit:8080 {tok} && attic push me:neusis {out2}'")
    karkinos.succeed("systemctl stop harmonia.socket harmonia.service")
    oppy.succeed(f"nix-store -r {out2}")
    obs("oppy.fetched_from_attic", oppy.succeed(f"cat {out2}").strip())
    obs("oppy.attic_sigs", sigs(oppy, out2))
    karkinos.succeed("systemctl start harmonia.socket")

    # H4: karkinos builds a new path (so every substituter is asked) with peers or attic down
    def attempt(label):
        t0 = time.time()
        rc, o = karkinos.execute("set -o pipefail; NONCE=$RANDOM timeout 300 nix-build /etc/probe.nix --no-out-link 2>&1 | tail -1")
        obs(f"down.{label}", f"rc={rc},s={round(time.time() - t0)}")
    def drop(m, port):
        m.succeed(f"nft add table inet t{port}; nft add chain inet t{port} c '{{ type filter hook input priority -10; }}'; nft add rule inet t{port} c tcp dport {port} drop")
    def undrop(m, port):
        m.succeed(f"nft delete table inet t{port}")
    attempt("none")
    oppy.succeed("systemctl stop harmonia.socket harmonia.service")
    attempt("oppy_refused")
    oppy.succeed("systemctl start harmonia.socket")
    drop(oppy, 5000)
    attempt("oppy_dropped")
    undrop(oppy, 5000)
    spirit.succeed("systemctl stop atticd")
    attempt("attic_refused")
    spirit.succeed("systemctl start atticd")
    drop(oppy, 5000); drop(spirit, 5000); drop(spirit, 8080)
    attempt("all_dropped")
    undrop(oppy, 5000); undrop(spirit, 5000); undrop(spirit, 8080)
    attempt("back")
  '';
}
