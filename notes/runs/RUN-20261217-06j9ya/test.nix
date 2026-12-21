# EXP-20261217-06e0c1 H3: the lab's attic modules (machines/spirit/attic.nix,
# machines/common/attic.nix) on its nixpkgs, in three VMs named as the machines, with test
# secrets from `scripts/attic-secrets.sh --plain` and a stub for agenix's `age.secrets` that
# puts each plaintext file where agenix would.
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
    name = "attic-test-secrets";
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
  # the lab's tailscale0-only port, on the test network
  firewall = {
    networking.nftables.enable = true;
    networking.firewall.interfaces.eth1.allowedTCPPorts = [ 8080 ];
  };
  common = {
    imports = [
      ageStub
      "${labSrc}/machines/common/attic.nix"
    ];
    nix.enable = true;
    nix.settings.sandbox = false;
    nix.settings.experimental-features = [ "nix-command" ];
    users.users.alice.isNormalUser = true;
    environment.systemPackages = [ pkgs.attic-client ];
  };
  probe = pkgs.writeText "probe.nix" ''
    derivation {
      name = "attic-probe";
      system = "x86_64-linux";
      builder = "${pkgs.bash}/bin/bash";
      args = [ "-c" "echo probe-$NONCE > $out" ];
      NONCE = builtins.getEnv "NONCE";
    }
  '';
in
pkgs.testers.runNixOSTest {
  name = "exp-attic-pregenerated";
  nodes = {
    spirit = {
      imports = [
        common
        firewall
        "${labSrc}/machines/spirit/attic.nix"
      ];
      virtualisation.diskSize = 4096;
    };
    oppy = {
      imports = [ common ];
      environment.etc."probe.nix".source = probe;
    };
    karkinos = {
      imports = [ common ];
      environment.etc."probe.nix".source = probe;
    };
  };
  testScript = ''
    import json

    def obs(what, value):
        print(f"OBS {what} {value}", flush=True)

    pub = open("${plainSrc}/attic-signing-key.pub").read().strip()
    start_all()
    spirit.wait_for_unit("attic-cache.service")
    obs("attic_cache", spirit.succeed("systemctl show -P ActiveState -P Result attic-cache | tr '\\n' ' '").strip())
    # the cache, made by the unit with the pre-generated keypair, public
    info = json.loads(spirit.succeed("curl -s http://127.0.0.1:8080/neusis/nix-cache-info -o /dev/null -w '{\"code\": %{http_code}}'"))
    obs("nix_cache_info_public", info["code"])
    # once: restarting it changes nothing
    spirit.succeed("systemctl restart attic-cache")
    obs("attic_cache_rerun", spirit.succeed("systemctl show -P Result attic-cache").strip())

    for m in (spirit, oppy, karkinos):
        m.wait_for_unit("attic-watch-store.service")
        obs(f"{m.name}.substituters", m.succeed("nix config show substituters").strip().replace(" ", ","))
        obs(f"{m.name}.trusts_pregenerated_key", pub in m.succeed("nix config show trusted-public-keys"))
    oppy.sleep(2)
    obs("watch_store_running", oppy.succeed("systemctl is-active attic-watch-store").strip())

    # an unprivileged user builds on oppy; the machine pushes it
    out = oppy.succeed("su alice -c 'NONCE=$RANDOM nix-build /etc/probe.nix --no-out-link'").strip()
    narinfo = out.split('/')[-1][:32] + ".narinfo"
    spirit.wait_until_succeeds(f"curl -sf http://127.0.0.1:8080/neusis/{narinfo} | grep -q StorePath", timeout=90)
    obs("pushed_by_watch_store", True)

    # karkinos gets it from the cache, trusting only the key in the repo
    obs("karkinos_had_it", karkinos.execute(f"nix-store --check-validity {out}")[0] == 0)
    karkinos.succeed(f"nix-store -r {out}")
    obs("karkinos_substituted", karkinos.succeed(f"cat {out}").strip())
    sig = karkinos.succeed(f"nix path-info --json --extra-experimental-features nix-command {out}")
    obs("signed_with_pregenerated_key", pub.split(":")[0] + ":" in sig)

    # a user's personal token pushes from anywhere on the tailnet
    tok = open("${plainSrc}/attic/users/ank.age").read().strip()
    out2 = karkinos.succeed("NONCE=$RANDOM nix-build /etc/probe.nix --no-out-link").strip()
    karkinos.succeed(f"su alice -c 'attic login me http://spirit:8080 {tok} && attic push me:neusis {out2}'")
    obs("user_token_push", spirit.execute(f"curl -sf http://127.0.0.1:8080/neusis/{out2.split('/')[-1][:32]}.narinfo | grep -q StorePath")[0] == 0)

    # with the cache down, refused (atticd stopped) and unreachable (packets dropped): the
    # module's `fallback` and `connect-timeout` let builds go on (run 2: without them they fail)
    import time
    def attempt(label):
        t0 = time.time()
        rc, o = karkinos.execute("set -o pipefail; NONCE=$RANDOM timeout 300 nix-build /etc/probe.nix --no-out-link 2>&1 | tail -1")
        obs(f"down.{label}", f"rc={rc},s={round(time.time() - t0)}")
    obs("karkinos.fallback_timeout", karkinos.succeed("nix config show fallback; nix config show connect-timeout").strip().replace("\n", ","))
    spirit.succeed("systemctl stop atticd")
    attempt("refused")
    spirit.succeed("systemctl start atticd")
    spirit.succeed("nft add table inet t; nft add chain inet t c '{ type filter hook input priority -10; }'; nft add rule inet t c tcp dport 8080 drop")
    attempt("dropped")
    spirit.succeed("nft delete table inet t")
    attempt("back")
  '';
}
