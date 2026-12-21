# EXP-20261216-sk2qgz H2: the attic config proposed for spirit (carpenter-shen-lab/neusis
# machines/spirit/attic.nix), on the lab's nixpkgs, behind a firewall built as the lab's is
# (nftables, `interfaces` forced, the cache port only on one interface; eth1 stands in for
# tailscale0). A client pushes a two-path closure; a consumer with no token substitutes it,
# trusting only the cache's key.
{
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
  # two paths built at run time, so no node has them registered: probe refers to dep
  probe = pkgs.writeText "probe.nix" ''
    let
      dep = derivation {
        name = "attic-probe-dep";
        system = "x86_64-linux";
        builder = "${pkgs.bash}/bin/bash";
        args = [ "-c" "echo dep-$NONCE > $out" ];
        NONCE = builtins.getEnv "NONCE";
      };
    in
    derivation {
      name = "attic-probe";
      system = "x86_64-linux";
      builder = "${pkgs.bash}/bin/bash";
      args = [ "-c" "echo \"probe ''${dep}\" > $out" ];
    }
  '';
  nixOn = {
    nix.enable = true;
    nix.settings.substituters = lib.mkForce [ ];
  };
in
pkgs.testers.runNixOSTest {
  name = "exp-attic-spirit";
  nodes = {
    cache =
      { lib, ... }:
      {
        imports = [ ./attic.nix ];
        environment.systemPackages = [ pkgs.attic-client ];
        networking.nftables.enable = true;
        networking.firewall = {
          trustedInterfaces = lib.mkForce [ "lo" ];
          allowedTCPPorts = lib.mkForce [ 22 ];
          interfaces = lib.mkForce {
            eth1.allowedTCPPorts = [
              80
              8080
              22000
            ];
          };
        };
        virtualisation.diskSize = 4096;
      };
    client = {
      imports = [ nixOn ];
      # the probe's builder is a plain string in a runtime-built derivation, not a sandbox input
      nix.settings.sandbox = false;
      environment.systemPackages = [ pkgs.attic-client ];
      environment.etc."probe.nix".source = probe;
    };
    consumer = {
      imports = [ nixOn ];
    };
  };
  testScript = ''
    def obs(what, value):
        print(f"OBS {what} {value}", flush=True)

    start_all()
    cache.wait_for_unit("atticd.service")
    cache.wait_for_open_port(8080)
    obs("atticd_active", cache.succeed("systemctl is-active atticd").strip())
    # the secret is made on the machine, once, root-only, and kept
    obs("secret", cache.succeed("stat -c '%a %U' /var/lib/secrets /var/lib/secrets/atticd.env | tr '\\n' ' '").strip().replace(" ", "_"))
    first = cache.succeed("sha256sum /var/lib/secrets/atticd.env").split()[0]
    obs("nft_8080_on_eth1_only", cache.succeed("nft list ruleset | grep -c 'iifname \"eth1\".*8080' || true").strip())

    owner = cache.succeed(
        "atticd-atticadm make-token --sub ankur --validity 1y --pull 'neusis*' --push 'neusis*' --delete 'neusis*' "
        "--create-cache 'neusis*' --configure-cache 'neusis*' --configure-cache-retention 'neusis*' --destroy-cache 'neusis*'"
    ).strip()
    ci = cache.succeed("atticd-atticadm make-token --sub neusis-ci --validity 1y --pull 'neusis*' --push 'neusis*'").strip()

    # the owner, from another machine, over the opened port
    client.wait_for_unit("multi-user.target")
    client.succeed(f"attic login lab http://cache:8080 {owner}")
    client.succeed("attic cache create lab:neusis")
    client.succeed("attic cache configure lab:neusis --public")
    info = client.succeed("attic cache info lab:neusis 2>&1")
    key = [l.split(":", 1)[1].strip() for l in info.splitlines() if "Public Key" in l][0]
    obs("cache_key_name", key.split(":")[0])

    # CI's token: build the closure and push it
    client.succeed(f"attic login ci http://cache:8080 {ci}")
    out = client.succeed("NONCE=$RANDOM nix-build /etc/probe.nix --no-out-link").strip()
    dep = client.succeed(f"nix-store -q --references {out} | grep attic-probe-dep").strip()
    obs("pushed", client.succeed(f"attic push ci:neusis {out} 2>&1 | tail -2 | tr '\\n' '|'").strip().replace(" ", "_"))
    # a token for one cache cannot create another
    obs("ci_cannot_create_cache", client.execute("attic cache create ci:neusis-other")[0] != 0)

    # the consumer: no token, only the cache's key
    consumer.wait_for_unit("multi-user.target")
    obs("consumer_has_it_before", consumer.execute(f"nix-store --check-validity {out}")[0] == 0)
    consumer.succeed(f"nix-store -r {out} --option substituters http://cache:8080/neusis --option trusted-public-keys '{key}'")
    obs("consumer_has_closure", consumer.succeed(f"cat {out}; cat {dep}").strip().replace("\n", "|"))
    sig = consumer.succeed(f"nix path-info --json {out} --extra-experimental-features nix-command | grep -o '\"neusis:[^\"]*' | head -1").strip()
    obs("signed_by_cache_key", sig.startswith('"neusis:'))

    # with another key trusted it is refused
    out2 = client.succeed("NONCE=$RANDOM nix-build /etc/probe.nix --no-out-link").strip()
    client.succeed(f"attic push ci:neusis {out2}")
    obs("wrong_key_refused", consumer.execute(
        f"nix-store -r {out2} --option substituters http://cache:8080/neusis "
        "--option trusted-public-keys 'other:AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA='"
    )[0] != 0)

    # the service survives a restart with its data (sqlite + local storage under /var/lib)
    cache.succeed("systemctl restart atticd")
    cache.wait_for_open_port(8080)
    cache.succeed("systemctl restart atticd-secret atticd")
    cache.wait_for_open_port(8080)
    obs("secret_kept", cache.succeed("sha256sum /var/lib/secrets/atticd.env").split()[0] == first)
    # the owner token from before still works: same secret, same data
    obs("cache_survives_restart", "neusis" in client.succeed("attic cache info lab:neusis 2>&1"))
    obs("state_dir", cache.succeed("ls /var/lib/private/atticd | tr '\\n' ' '").strip())
  '';
}
