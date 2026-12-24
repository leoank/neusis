# Tests for the install image: it is reached as the machine will be, by its administrators, and has
# none of its secrets.
{ self, inputs, ... }:
{
  tests =
    { t, lib, ... }:
    let
      machine =
        extra:
        t.eval.inLab {
          users = t.fixtures.users // {
            alice = t.fixtures.users.alice // {
              sshKeys = [ t.fixtures.placeholder ];
            };
          };
          module.imports = [
            {
              networking.hostId = "deadbeef";
              neusis.install-image.enable = true;
              neusis.zfs.enable = true;
              neusis.static-network = {
                enable = true;
                links.ib0.address = "198.51.100.1/24";
              };
            }
            extra
          ];
        };
      installer =
        (inputs.nixpkgs.lib.nixosSystem {
          modules = [
            (machine { }).system.build.installer
            t.fixtures.nixosBase
            { nixpkgs.hostPlatform = "x86_64-linux"; }
          ];
        }).config;
    in
    {
      test-is-the-machine-to-be-and-its-administrators = {
        expr = {
          name = installer.networking.hostName;
          address = installer.systemd.network.networks."50-ib0".networkConfig.Address;
          # alice administers, bob does not
          keys = installer.users.users.root.openssh.authorizedKeys.keyFiles == [ t.fixtures.placeholder ];
          password = installer.services.openssh.settings.PasswordAuthentication;
          zfs = installer.boot.supportedFilesystems.zfs;
          secrets = installer ? age;
        };
        expected = {
          name = "install-fixture";
          address = "198.51.100.1/24";
          keys = true;
          password = false;
          zfs = true;
          secrets = false;
        };
      };

      test-the-images-are-nixpkgs = {
        expr =
          let
            images = (machine { }).system.build.installImages;
          in
          lib.all (i: images ? ${i}) [
            "iso-installer"
            "kexec"
          ];
        expected = true;
      };

      test-nobody-to-let-in-is-an-error = {
        expr = t.failedAssertions (machine {
          neusis.install-image.sshKeys = lib.mkForce [ ];
        });
        expected = [ "neusis.install-image: no ssh key to log in to the installer with" ];
      };
    };
}
