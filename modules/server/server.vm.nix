# T3: a shared server from the lab's `access` down to the files: ZFS pools imported by name and
# id, the shared data laid out on them, what each permission lets its holder do, an NFS export to a
# second machine, and archiving someone who left.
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
      f = t.fixtures;
      guid = "1234567890123456789";
      gid = 2000;

      client = {
        imports = [ self.nixosModules.nfs ];
        neusis.nfs = {
          enable = true;
          mounts."/mnt/server/datasets" = "server:/work/datasets";
        };
      };

      # alice administers, bob is a member, carol was one and left, dave is a guest
      fleet = t.eval.fleet {
        users = f.users // {
          dave.fullName = "Dave Guest";
        };
        labs.lab = f.vmLab // {
          access = {
            roles = rec {
              guest = [ "login" ];
              member = guest ++ [
                "containers"
                "data"
              ];
              admin = member ++ [
                "sudo"
                "virt"
              ];
            };
            bindings =
              lib.mapAttrsToList
                (user: role: {
                  users = [ user ];
                  inherit role;
                })
                {
                  alice = "admin";
                  bob = "member";
                  carol = "member";
                  dave = "guest";
                };
            forbids = [
              {
                users = [ "carol" ];
                permission = "login";
              }
            ];
          };
        };
      };
    in
    {
      checks = lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
        vm-server = vmTest {
          name = "vm-server";

          nodes.server =
            { nodes, ... }:
            {
              imports = fleet.neusis.lib.modules.system fleet.neusis.machines.fixture;
              virtualisation.emptyDiskImages = [
                512
                512
              ];
              networking.hostName = lib.mkForce "server";
              networking.hostId = "deadbeef";
              boot.zfs.devNodes = "/dev";
              # rootless podman wants a session's runtime directory
              users.users.bob.linger = true;

              neusis = {
                server = {
                  enable = true;
                  passwordlessDiagnostics = true;
                };
                containers.enable = true;
                libvirt.enable = true;
                zfs = {
                  enable = true;
                  pools.work.guid = guid;
                  pools.other.guid = "1111";
                };
                shared-data = {
                  enable = true;
                  root = "/work";
                  group = {
                    name = "shared";
                    inherit gid;
                  };
                  mountPoints = [
                    "/work/datasets"
                    "/work/scratch"
                  ];
                };
                nfs = {
                  enable = true;
                  interfaces = [ "eth1" ];
                  exports."/work/datasets".${nodes.client.networking.primaryIPAddress}.squashTo = {
                    uid = 65534;
                    inherit gid;
                  };
                };
              };
            };

          nodes.client = {
            imports = [ client ];
            # a test's machine has these file systems and no others
            virtualisation.fileSystems = lib.mapAttrs (_: fs: { inherit (fs) device fsType options; }) (
              removeAttrs (t.eval.nixos { modules = [ client ]; }).fileSystems [ "/" ]
            );
          };

          testScript = ''
            start_all()

            def as_user(user, command):
                return f"su - {user} -c 'export XDG_RUNTIME_DIR=/run/user/$(id -u); {command}'"

            with subtest("without its file systems the shared data is not laid out"):
                server.wait_for_unit("multi-user.target")
                server.fail("test -e /work")
                server.fail("systemctl is-active neusis-shared-data.service")

            with subtest("a pool is imported if it is the one named, and another of its name is not"):
                server.succeed(
                    "zpool create -m none work /dev/vdb",
                    "zpool reguid -g ${guid} work",
                    "zpool create -m none other /dev/vdc",
                    "zfs create -o mountpoint=/work/datasets work/datasets",
                    "zfs create -o mountpoint=/work/scratch work/scratch",
                    "sync",
                )
                server.shutdown()
                server.start()
                server.wait_for_unit("multi-user.target")
                assert server.succeed("zpool list -H -o name").split() == ["work"]
                assert "not 1111" in server.succeed("journalctl -b -u zfs-import-other.service")

            with subtest("the layout is as configured, and `neusis data check` says so"):
                server.succeed("neusis data check")
                assert server.succeed("stat -c '%a %U:%G' /work/scratch/bob").strip() == "750 bob:shared"
                server.succeed("chmod 0777 /work/users/bob")
                assert "/work/users/bob is 777" in server.execute("neusis data check")[1]
                server.succeed("systemctl restart neusis-shared-data.service", "neusis data check")

            with subtest("`data` is the group, a closed account keeps its directory, a guest has none"):
                server.succeed(as_user("bob", "touch /work/datasets/from-bob /work/users/bob/mine"))
                server.succeed("test -d /work/users/carol")
                server.fail("test -e /work/users/dave")
                server.fail(as_user("dave", "ls /work"))

            with subtest("a member's link does not lead root anywhere"):
                before = server.succeed("stat -c '%a %U:%G' /etc /root")
                server.succeed(as_user("bob", "mv /work/datasets/.Trash /work/datasets/old && ln -s /etc /work/datasets/.Trash"))
                server.fail(as_user("bob", "mv /work/scratch/alice /work/scratch/x"))
                assert "left alone" in server.fail("neusis data lay-out 2>&1")
                assert server.succeed("stat -c '%a %U:%G' /etc /root") == before
                server.succeed("rm /work/datasets/.Trash", "neusis data lay-out")

            with subtest("`containers` runs them without root, and the system's socket is for administrators"):
                run = "podman run --rm -v /nix/store:/nix/store -v /run/current-system/sw/bin:/bin scratch id -u"
                imported = "tar c --files-from /dev/null | podman import - scratch"
                server.wait_for_unit("user@$(id -u bob).service")
                server.succeed(as_user("bob", imported))
                assert server.succeed(as_user("bob", run)).strip() == "0"
                server.succeed("grep -q ^bob: /etc/subuid")
                server.fail("grep -q ^dave: /etc/subuid")
                ping = "curl -sf --unix-socket /run/docker.sock http://d/_ping"
                server.succeed(as_user("alice", ping))
                server.fail(as_user("bob", ping))

            with subtest("`virt` manages libvirt, and nobody else does"):
                server.succeed(as_user("alice", "virsh -c qemu:///system list"))
                server.fail(as_user("bob", "virsh -c qemu:///system list"))

            with subtest("an administrator reads the machine's state without a password, and no more"):
                server.succeed(as_user("alice", "sudo -n zpool status work"))
                server.fail(as_user("alice", "sudo -n true"))
                server.fail(as_user("bob", "sudo -n zpool status work"))

            with subtest("the export is mounted on use, and what the client writes is the group's"):
                client.wait_for_unit("multi-user.target")
                client.succeed("touch /mnt/server/datasets/from-client")
                assert server.succeed("stat -c '%u:%g' /work/datasets/from-client").strip() == "65534:${toString gid}"
                # one port of the server's is open for it, and not the older versions'
                reachable = "timeout 3 bash -c '</dev/tcp/server/{}'"
                client.succeed(reachable.format(2049))
                for port in [111, 20048]:
                    client.fail(reachable.format(port))

            with subtest("only who can no longer log in is archived"):
                server.succeed("install -d -o carol /home/carol", "echo kept > /home/carol/notes")
                assert "can still log in" in server.fail("neusis data archive bob 2>&1")
                server.fail("neusis data archive root")
                server.fail(as_user("bob", "neusis data archive carol"))
                server.succeed("neusis data archive carol")
                server.fail("test -e /home/carol")
                archived = server.succeed("ls -d /work/users/_archive/carol_*").strip()
                assert server.succeed(f"stat -c '%a %U:%G' {archived}").strip() == "750 root:shared"
                server.succeed(f"grep -q kept {archived}/notes")
          '';
        };
      };
    };
}
