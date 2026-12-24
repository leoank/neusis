# Containers on a machine several people share: podman, which also answers as `docker`.
#
# Who holds the permission `containers` runs them without root: as themselves, with a range of user
# ids of their own to map a container's users to. The system-wide socket runs containers as root,
# so reaching it is as good as being root, and it is for `wheel` alone, not for podman's own group.
{ self, ... }:
{
  flake.nixosModules.containers =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.neusis.containers;
      accounts = if config.neusis.lab == null then [ ] else config.neusis.lab.accounts;
      without = lib.filter (a: !(lib.elem "containers" a.permissions)) accounts;
    in
    {
      imports = [ self.nixosModules.accounts ];

      options.neusis.containers = {
        enable = lib.mkEnableOption "podman for a shared machine: rootless for users, the system's socket for administrators";
        apptainer.enable = lib.mkEnableOption "apptainer (singularity) beside podman";
      };

      config = lib.mkMerge [
        {
          neusis.access.permissions.containers.description =
            "run containers without root, with a range of user ids of their own";
        }

        (lib.mkIf cfg.enable {
          virtualisation.containers.enable = true;
          virtualisation.podman = {
            enable = true;
            dockerCompat = true;
            dockerSocket.enable = true;
            defaultNetwork.settings.dns_enabled = true;
          };
          environment.systemPackages = [ pkgs.podman-compose ];

          systemd.sockets.podman.socketConfig = {
            SocketGroup = lib.mkForce "wheel";
            SocketMode = lib.mkForce "0660";
          };

          # what speaks docker's API finds the user's own podman, not the system's socket
          environment.extraInit = ''
            if [ -z "''${DOCKER_HOST:-}" ] && [ -n "''${XDG_RUNTIME_DIR:-}" ]; then
              export DOCKER_HOST="unix://$XDG_RUNTIME_DIR/podman/podman.sock"
            fi
          '';

          # NixOS gives every normal user a range, which is what a rootless container needs
          users.users = lib.listToAttrs (
            map (a: lib.nameValuePair a.user.username { autoSubUidGidRange = false; }) without
          );

          programs.singularity = lib.mkIf cfg.apptainer.enable {
            enable = true;
            package = pkgs.apptainer;
          };
        })
      ];
    };
}
