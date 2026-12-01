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
# three today) is not a sandhi backend: those peers stay reachable as before.
{ ... }:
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
    in
    {
      imports = [ inputs.sandhi.homeModules.sandhi ];

      services.sandhi = {
        enable = true;
        backends.leoank = {
          # leoank's MagicDNS domain, so `<peer>.tail73031.ts.net` goes through sandhi too.
          domains = [ "tail73031.ts.net" ];
          forwards = [
            {
              port = 22;
              to = "127.0.0.1:22";
            }
          ];
          tailnet = {
            hostname = "sandhi-${h.name}";
            authKeyFile =
              if home then config.age.secrets.sandhiLeoankTsAuthKey.path else "/run/agenix/sandhiLeoankTsAuthKey";
          };
        };
      };
      # On Linux the agenix user unit decrypts the key, which a first join needs; start after it.
      systemd.user.services.sandhi.Unit = lib.mkIf (home && pkgs.stdenv.isLinux) {
        Wants = [ "agenix.service" ];
        After = [ "agenix.service" ];
      };

      # The binary by its store path: ssh may run from a GUI app without the profile on PATH.
      home.file.".ssh/config.d/sandhi".text = ''
        Host *.leoank *.tail73031.ts.net
          ProxyCommand ${lib.getExe config.services.sandhi.package} connect %h %p
      '';
      programs.ssh.includes = [ "config.d/sandhi" ];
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
      };
    };
}
