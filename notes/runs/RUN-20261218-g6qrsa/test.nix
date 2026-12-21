# EXP-20261218-g6qqgr: attic tokens from `scripts/cache-secrets.sh --plain` against the lab's
# attic on spirit (machines/spirit/attic.nix + machines/common/cache.nix): an admin's (ank) and a
# regular user's (blye) rights, used from karkinos.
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
  name = "exp-attic-admin-tokens";
  nodes = {
    spirit = {
      imports = [
        common
        "${labSrc}/machines/spirit/attic.nix"
      ];
      virtualisation.diskSize = 4096;
    };
    karkinos = common;
  };
  testScript = ''
    def obs(what, value):
        print(f"OBS {what} {value}", flush=True)

    start_all()
    spirit.wait_for_unit("attic-cache.service")
    karkinos.wait_for_unit("multi-user.target")
    admin = open("${plainSrc}/attic/users/ank.age").read().strip()
    regular = open("${plainSrc}/attic/users/blye.age").read().strip()

    def attic(label, server, args):
        rc, out = karkinos.execute(f"su alice -c 'attic {args}' 2>&1")
        obs(label, f"rc={rc} {out.strip().splitlines()[-1] if out.strip() else ""}")
        return rc

    karkinos.succeed(f"su alice -c 'attic login admin http://spirit:8080 {admin} && attic login regular http://spirit:8080 {regular}'")
    p1 = karkinos.succeed("NONCE=a1 nix-build /etc/probe.nix --no-out-link").strip()
    p2 = karkinos.succeed("NONCE=a2 nix-build /etc/probe.nix --no-out-link").strip()

    # H1: the admin
    attic("admin.create_ci", "admin", "cache create admin:ci")
    attic("admin.create_public_ci2", "admin", "cache create --public admin:ci2")
    attic("admin.push_ci", "admin", f"push admin:ci {p1}")
    attic("admin.push_ci2", "admin", f"push admin:ci2 {p1}")
    attic("admin.push_neusis", "admin", f"push admin:neusis {p1}")
    obs("ci2.public_cache_info", spirit.succeed("curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:8080/ci2/nix-cache-info").strip())
    obs("ci.private_cache_info", spirit.succeed("curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:8080/ci/nix-cache-info").strip())

    # H2: a regular user
    attic("regular.push_neusis", "regular", f"push regular:neusis {p2}")
    attic("regular.create_x", "regular", "cache create regular:x")
    attic("regular.push_ci", "regular", f"push regular:ci {p2}")
  '';
}
