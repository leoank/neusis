# T3: the installer of a machine, booted: an administrator's key gets in as root and nothing else
# does, and it joins the tailnet with the key on the disk labelled NEUSIS. No tailnet is reachable
# from the VM, so what is seen is tailscale being given the key.
{ self, ... }:
{
  perSystem =
    {
      pkgs,
      lib,
      vmTest,
      ...
    }:
    let
      t = self.neusis.lib.tests;
      # a key pair for tests only
      keys = ../testing/_fixtures/vm;
      machine = t.eval.inLab {
        module.neusis.install-image = {
          enable = true;
          sshKeys = [ (keys + "/signing_key.pub") ];
        };
      };
    in
    {
      checks = lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
        vm-install-image = vmTest {
          name = "vm-install-image";

          nodes.installer = {
            imports = [ machine.system.build.installer ];
            networking.hostName = lib.mkForce "installer";
            virtualisation.emptyDiskImages = [ 64 ];
          };
          nodes.admin = { };

          testScript = ''
            start_all()
            installer.wait_for_unit("sshd.service")
            admin.wait_for_unit("multi-user.target")

            with subtest("an administrator gets in as root with the key, and nobody without"):
                admin.succeed("install -m600 ${keys}/signing_key key", "ssh-keygen -q -t ed25519 -N ''' -f other")
                login = "ssh -n -o BatchMode=yes -o IdentitiesOnly=yes -o StrictHostKeyChecking=no root@installer"
                assert admin.succeed(f"{login} -i key id -u").strip() == "0"
                admin.fail(f"{login} -i other id -u")

            with subtest("without a disk for it there is no key, and it says what to do"):
                installer.wait_for_unit("neusis-install-join.service")
                installer.succeed("journalctl -u neusis-install-join | grep -q 'run .tailscale up. to join'")

            with subtest("with the disk, tailscale is given the key on it"):
                installer.succeed(
                    "mkfs.ext4 -q -L NEUSIS /dev/vdb",
                    "mount --mkdir /dev/vdb /mnt/key && echo tskey-auth-made-up > /mnt/key/tailscale-authkey && umount /mnt/key",
                    "udevadm trigger --settle",
                )
                installer.succeed("systemctl restart --no-block neusis-install-join.service")
                installer.wait_until_succeeds("journalctl -u neusis-install-join | grep -q 'joining the tailnet with the key'")
                installer.wait_until_succeeds("pgrep -af 'tailscale up' | grep -q -- '--auth-key=file:/run/neusis-install/tailscale-authkey --hostname=installer'")
                # nobody else on the installer sees the disk
                installer.fail("mountpoint -q /run/neusis-install")
          '';
        };
      };
    };
}
