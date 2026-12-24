# ank's home on the LMB sparks (machines/lgspark.nix): user kumar on the NFS home shared with
# the other LMB machines, behind a swapped $HOME in proot (proot-home/proot-home.nix,
# ADR-0028), so all of it stays on the spark. One host bundle per spark, `host-lgspark<N>`.
#
# Home secrets: only the `secrets-base` bundle (gh token, atuin), decrypted with the spark's own
# user key in /ssd/kumar/.neusis (0600 in 0700; the host keys are root-only) and rekeyed to it
# under rekeyed/hm/ank-<spark>. The launcher mounts them (no systemd in proot) into
# /ssd/kumar/.neusis/agenix, beside that key, not under /run/user, which logind removes when
# kumar's last session on the spark ends: cron starts the services without one.
#
# Cron runs `launcher tick` every minute: it restarts the services after a reboot, and follows
# deploy/canary, or testing-<spark> when that is on top of it, like comin on rogue, switching to a
# head signed by an anklab signer (EXP-20261209-jygrnc, ADR-0031).
#
# sandhi on every spark (fleet/users/ank/services/sandhi.nix; sandhi EXP-20261210-re6vgt): its own
# leoank identity `sandhi-<spark>` publishing the spark's sshd, so leoank machines reach it by
# name, and `sandhi connect` out. No TUN or DNS routing (no root). Its state, socket and key
# on the spark's local /ssd, not the NFS home; under dinit like the node.
#
# saarthi's node on every spark, with its shell holder, under dinit in the swap; its node token
# (`saarthiLgspark<N>NodeToken`, minted from the hub's admin page, so the hub is not told of it
# here) and the tailnet key are home secrets. `saarthi ctl` cannot reach the hub from a spark
# (no tailnet), so only lgspark1, which has a client token from before, keeps its config.
{ self, lib, ... }:
let
  sparks = [
    "lgspark1"
    "lgspark3"
    "lgspark4"
    "lgspark5"
  ];
  withCtl = [ "lgspark1" ];
  bundle =
    name:
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      ctl = lib.elem name withCtl;
    in
    {
      imports = [
        self.neusis.users.ank.bundles.host
        # the gh login, from the ghauthToken home secret
        self.neusis.users.ank.bundles.gh-token-login
        self.neusis.users.ank.bundles.saarthi-node
        self.neusis.users.ank.bundles.saarthi-node-secrets
      ];
      ank.host.saarthiCtl = ctl;
      # anklab-iroh, the iroh backend (services/sandhi.nix): userspace, homed on the relay
      # over 443, so it needs no root
      ank.host.sandhiIroh = true;

      home.username = "kumar";
      home.homeDirectory = "/lmb/home/kumar";
      targets.genericLinux.enable = true;

      neusis.secrets.userPubkey = lib.fileContents ../../../secrets/ank/${name}UserKey.pub;
      age.rekey.localStorageDir = ../../../secrets/rekeyed + "/hm/ank-${name}";
      age.identityPaths = [ "/ssd/kumar/.neusis/id_ed25519" ];
      age.secretsDir = "/ssd/kumar/.neusis/agenix";
      age.secretsMountPoint = "/ssd/kumar/.neusis/agenix.d";

      # atuin's daemon is socket-activated (systemd_socket), which the spark's supervisor does
      # not do; without it atuin writes its history itself.
      programs.atuin.daemon.enable = lib.mkForce false;

      # `quota`: the home's ZFS quota and Ceph usage, with Scientific Computing's own tools
      # (docs/lmb/compute.md, Storage). Their `cdu` reads Ceph's xattrs with getfattr, which the
      # sparks lack, so it comes from nixpkgs; Ceph sets no per-directory quota for us, the
      # 20 TB / 10M files cover both filesystems together.
      home.packages = [
        (pkgs.writeShellApplication {
          name = "lmb-quota";
          runtimeInputs = [
            pkgs.attr
            pkgs.coreutils
          ];
          text = ''
            echo "home (100 GB, a hard quota: writes fail when it is full)"
            /public/com/zquota -s
            echo
            echo "Ceph (20 TB and 10M files across /cephfs and /cephfs2)"
            /public/com/cdu "/cephfs/$USER" "/cephfs2/$USER"
          '';
        })
      ];
      home.shellAliases.quota = "lmb-quota";

      # `saarthi ctl` reads its token file's path as written, so the client token gets a fixed
      # one (agenix's default is ${XDG_RUNTIME_DIR}/agenix/<name>, which only the node's command
      # expands). It is a link in the spark's own home, made when the launcher mounts the secrets.
      age.secrets = lib.mkIf ctl {
        "saarthiLgspark${lib.removePrefix "lgspark" name}ClientToken".path =
          "${config.home.homeDirectory}/.config/saarthi/client-token";
      };

      # the CI jobs run (services/ci-runner.nix) and keep their checkouts on the spark's own disk
      neusis.runner.stateDir = "/ssd/kumar/.neusis/runner";

      # sandhi's state (its node key) and socket on the spark's own disk, beside the launcher's
      services.sandhi = {
        stateDir = "/ssd/kumar/.neusis/sandhi";
        socket = "/ssd/kumar/.neusis/sandhi.sock";
      };

      neusis.proot-home = {
        enable = true;
        host = name;
        configName = "ank@${name}";
        storeDir = "/ssd/kumar/proot-exp/store-termux";
        proot = "/ssd/kumar/proot-exp/bin/termux/bin/proot";
        nix = "/ssd/kumar/proot-exp/bin/nix";
        stateDir = "/ssd/kumar/.neusis";
        services = [
          "saarthi-node"
          "saarthi-shells"
          "sandhi"
        ]
        ++ config.neusis.runner.services;
        # ssh, and the lab cache's signing key, so a spark pushes with the key jobs use
        # (ADR-0028; EXP-20261207-h8n9nd)
        bindBack = [
          ".ssh"
          ".config/nix"
        ];
        # as docs/lmb/spark-nix.sh: the lab cache on /flash first (ADR-0027), then the public ones
        nixConfig = ''
          max-jobs = auto
          substituters = file:///net/flash/flash/kumar/nix-cache https://cache.nixos.org https://cache.nixos-cuda.org
          trusted-public-keys = cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY= cache.nixos-cuda.org:74DUi4Ye579gUqzH4ziL9IyiJBlDpMRn9MBN8oNan9M=
        '';
        trustedPublicKeyFiles = [ "${config.home.homeDirectory}/.config/nix/lmb-cache-1.pub" ];
        # each switch pushes its generation there, and `neusis-cache-push` pushes anything else
        # (EXP-20261209-ep4v62); the key is the one jobs use, bound back with ~/.config/nix
        cache = {
          url = "file:///net/flash/flash/kumar/nix-cache";
          secretKeyFile = "${config.home.homeDirectory}/.config/nix/lmb-cache-1.sec";
        };
        tick.schedule = "* * * * *";
        # the fleet's aarch64-linux builders (fleet/labs/lmb/lab.nix), reached under their
        # sandhi names with the fleet key, which authorized_keys forces to this wrapper
        buildServer.enable = true;
        # canary, with rogue (fleet/labs/anklab/lab.nix); CI does not build these homes,
        # each spark builds its own and pushes it to the lab cache
        autoUpdate = {
          branch = "deploy/canary";
          # its own testing branch when that is on top of canary, as comin does (ADR-0031)
          testingBranch = "testing-${name}";
        };
      };
    };
in
{
  flake.neusis.users.ank.bundles = lib.listToAttrs (
    map (name: lib.nameValuePair "host-${name}" (bundle name)) sparks
  );
}
