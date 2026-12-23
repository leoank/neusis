# The lab, its machine and its user. `nixosConfigurations.box` and
# `homeConfigurations."alice@box"` come from here.
{
  flake.neusis.users.alice = {
    fullName = "Alice Example";
    sshKeys = [ ./alice.pub ];
    homes.box = [
      (
        { pkgs, ... }:
        {
          home.packages = [ pkgs.ripgrep ];
          neusis.supercharged-git = {
            enable = true;
            userName = "Alice Example";
            userEmail = "alice@example.org";
          };
        }
      )
    ];
  };

  flake.neusis.labs.example = {
    homeStateVersion = "26.11";

    # who may do what, and where: a role is a list of permissions
    access = {
      roles.admin = [
        "login"
        "sudo"
      ];
      bindings = [
        {
          users = [ "alice" ];
          role = "admin";
        }
      ];
    };

    machines.box = {
      # the machine's ssh host key: `ssh-keyscan -t ed25519 box`
      hostPubkey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA";

      # Every neusis module is imported already: a machine enables what it wants.
      module = {
        neusis.nix.enable = true;
        neusis.remote-access.enable = true;
        # this fleet's own capability
        neusis.nightly-reboot = {
          enable = true;
          at = "04:30";
        };

        # stands in for the machine's hardware-configuration.nix
        fileSystems."/" = {
          device = "/dev/disk/by-label/nixos";
          fsType = "ext4";
        };
        boot.loader.systemd-boot.enable = true;
        # alice logs in with her key and has no password for sudo to ask for
        security.sudo.wheelNeedsPassword = false;
        system.stateVersion = "26.11";
      };
    };
  };
}
