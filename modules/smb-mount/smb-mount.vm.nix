# T3: `neusis smb` on NixOS, against a Samba server: it mounts, unmounts and reports without mounting,
# leaves a share with open files alone, says why a mount failed, and gets rid of one whose server
# is gone.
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
      share = {
        server = "server";
        share = "lab";
        path = "alice";
        user = "alice";
        owner = "alice";
        passwordFile = "${pkgs.writeText "password" "test-only"}";
      };
      client = {
        imports = [ self.nixosModules.smb-mount ];
        users.users.alice.isNormalUser = true;
        neusis.smb-mount.mounts = {
          lab = share // {
            mountPoint = "/mnt/lab/files";
          };
          wrong = share // {
            passwordFile = "${pkgs.writeText "password" "not-this"}";
            mountPoint = "/mnt/lab/wrong";
          };
        };
      };
    in
    {
      checks = lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
        vm-smb-mount = vmTest {
          name = "vm-smb-mount";

          nodes.server = {
            users.users.alice.isNormalUser = true;
            services.samba = {
              enable = true;
              openFirewall = true;
              settings.lab = {
                path = "/srv/lab";
                "valid users" = "alice";
                "read only" = "no";
              };
            };
            systemd.tmpfiles.rules = [ "d /srv/lab/alice 0755 alice users" ];
          };

          nodes.client = {
            imports = [ client ];
            # a test VM puts its own file systems in place of a module's: give it the module's back
            virtualisation.fileSystems = lib.mapAttrs (_: fs: { inherit (fs) device fsType options; }) (
              lib.filterAttrs (_: fs: fs.fsType == "cifs") (pkgs.nixos client).config.fileSystems
            );
          };

          testScript = ''
            start_all()
            server.wait_for_unit("samba-smbd.service")
            server.wait_for_open_port(445)
            server.succeed("(echo test-only; echo test-only) | smbpasswd -s -a alice")
            server.succeed("echo hello > /srv/lab/alice/greeting")
            client.wait_for_unit("multi-user.target")

            def smb(what, user="alice"):
                return f"su -l {user} -c 'neusis smb {what}' 2>&1"

            with subtest("neusis lists it, and it lists the shares"):
                assert "SMB shares" in client.succeed("su -l alice -c neusis")
                assert "lab|wrong" in client.succeed(smb(""))

            with subtest("status does not mount"):
                for _ in range(2):
                    assert "not mounted" in client.succeed(smb("lab status"))
                client.fail("grep -q cifs /proc/mounts")

            with subtest("its owner mounts and reads it"):
                assert "mounted at /mnt/lab/files" in client.succeed(smb("lab mount"))
                assert "hello" in client.succeed("su -l alice -c 'cat /mnt/lab/files/greeting'")
                assert client.succeed(smb("lab status")).startswith("mounted at")

            with subtest("only an administrator unmounts it"):
                said = client.fail(smb("lab umount"))
                assert "still mounted" in said, said
                assert client.succeed(smb("lab status")).startswith("mounted at")

            with subtest("not while a file is open"):
                # a unit with its directory in the share would be stopped with it, by systemd
                client.succeed("systemd-run --unit=reader ${pkgs.runtimeShell} -c 'exec ${pkgs.coreutils}/bin/sleep infinity < /mnt/lab/files/greeting'")
                client.wait_until_succeeds("ls -l /proc/[0-9]*/fd/0 | grep -q /mnt/lab/files/greeting", timeout=20)
                said = client.fail(smb("lab umount", "root"))
                assert "still mounted" in said, said
                client.succeed("systemctl stop reader")

            with subtest("unmounted, and mounted again by opening it"):
                assert "unmounted" in client.succeed(smb("lab umount", "root"))
                client.fail("grep -q cifs /proc/mounts")
                assert "not mounted" in client.succeed(smb("lab umount"))
                client.succeed("su -l alice -c 'cat /mnt/lab/files/greeting'")

            with subtest("a mount that fails says why"):
                said = client.fail(smb("wrong mount", "root"))
                assert "Permission denied" in said, said

            with subtest("a server that is gone: said, and unmounted all the same"):
                server.block()
                said = client.fail(smb("lab mount"))
                assert "does not answer" in said, said
                client.succeed(smb("lab umount", "root"), timeout=200)
                assert "not mounted" in client.succeed(smb("lab status"))
          '';
        };
      };
    };
}
