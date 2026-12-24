# An installer for one machine, to reach it over the network before it has a system:
#
#   nix build .#nixosConfigurations.<host>.config.system.build.installImages.iso-installer   # a USB stick
#   nix build .#nixosConfigurations.<host>.config.system.build.installImages.kexec           # from a running Linux
#
# It is nixpkgs' installer as `install-<host>`, with the machine's fixed addresses
# (`neusis.static-network`) and its administrators' ssh keys for root. It has none of the machine's
# secrets: whoever holds the image could read them, and the key that opens them is not made yet.
# To join the tailnet it takes an auth key from outside, the file `tailscale-authkey` on a disk
# with the label `NEUSIS`; without one, log in at the console or over ssh and run `tailscale up`.
{ self, ... }:
{
  flake.nixosModules.install-image =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.neusis.install-image;
      accounts = if config.neusis.lab == null then [ ] else config.neusis.lab.accounts;
      administrators = lib.filter (
        a: lib.elem "sudo" a.permissions && lib.elem "login" a.permissions
      ) accounts;
      network = config.neusis.static-network or { enable = false; };

      installer =
        { pkgs, ... }:
        {
          imports = [ self.nixosModules.static-network ];

          networking.hostName = "install-${config.networking.hostName}";
          neusis.static-network = lib.mkIf network.enable network;

          services.openssh = {
            enable = true;
            settings = {
              PermitRootLogin = "prohibit-password";
              PasswordAuthentication = false;
              KbdInteractiveAuthentication = false;
            };
          };
          users.users.root.openssh.authorizedKeys.keyFiles = cfg.sshKeys;

          # the disks may have pools on them, or are to have
          boot.supportedFilesystems.zfs = lib.mkIf config.boot.zfs.enabled true;
          networking.hostId = lib.mkIf (config.networking.hostId != null) config.networking.hostId;

          services.tailscale.enable = true;
          systemd.services.neusis-install-join = {
            description = "Join the tailnet with a key from the disk labelled NEUSIS";
            wantedBy = [ "multi-user.target" ];
            wants = [ "network-online.target" ];
            after = [
              "tailscaled.service"
              "network-online.target"
            ];
            path = [
              config.services.tailscale.package
              pkgs.util-linux
            ];
            serviceConfig = {
              Type = "oneshot";
              RemainAfterExit = true;
              PrivateMounts = true;
              TimeoutStartSec = 120;
            };
            script = ''
              disk=/dev/disk/by-label/NEUSIS
              if [ ! -e "$disk" ]; then
                echo "no disk labelled NEUSIS: run \`tailscale up\` to join a tailnet"
                exit 0
              fi
              mount --mkdir -o ro "$disk" /run/neusis-install
              echo "joining the tailnet with the key on $disk"
              tailscale up --auth-key=file:/run/neusis-install/tailscale-authkey --hostname="$(uname -n)"
            '';
          };
        };
    in
    {
      options.neusis.install-image = {
        enable = lib.mkEnableOption "an installer image for this machine, at `system.build.installImages`";
        sshKeys = lib.mkOption {
          type = lib.types.listOf lib.types.path;
          default = lib.concatMap (a: a.user.sshKeys) administrators;
          defaultText = "those of the lab's users who may `login` and `sudo` here";
          description = "Public key files that let someone in as root while it installs.";
        };
      };

      config = lib.mkIf cfg.enable {
        assertions = [
          {
            assertion = cfg.sshKeys != [ ];
            message = "neusis.install-image: no ssh key to log in to the installer with";
          }
        ];
        system.build.installer = installer;
        system.build.installImages =
          (pkgs.nixos [
            installer
            { system.stateVersion = config.system.stateVersion; }
          ]).config.system.build.images;
      };
    };
}
