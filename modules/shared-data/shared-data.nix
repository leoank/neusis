# Data that the users of a machine share: one group, and one layout under `root`.
#
#   <root>                root, the group may look      0750
#   <root>/datasets       reference data                0770
#   <root>/tools          shared software and models    0770
#   <root>/scratch        temporary files               1770, each deletes only their own
#   <root>/users          a project directory each      0750
#   <root>/users/_archive data of people who left       0750, root's
#
# Who holds the permission `data` is in the group and has a directory of their own under `users`
# and `scratch`; a closed account keeps its own. The group's name and id have no default: the id
# is on every file, and has to be the same after a reinstall and on whoever mounts it.
#
# `neusis data check` compares what is there with this, `neusis data archive <user>` moves the home
# of someone who left into the archive.
{ self, ... }:
{
  flake.nixosModules.shared-data =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.neusis.shared-data;
      accounts = if config.neusis.lab == null then [ ] else config.neusis.lab.accounts;
      users = map (a: a.user.username) (lib.filter (a: lib.elem "data" a.permissions) accounts);

      # path, mode, owner
      directories = [
        "${cfg.root} 0750 root"
        "${cfg.root}/datasets 0770 root"
        "${cfg.root}/tools 0770 root"
        "${cfg.root}/scratch 1770 root"
        "${cfg.root}/users 0750 root"
        "${cfg.root}/users/_archive 0750 root"
      ]
      ++ lib.concatMap (u: [
        "${cfg.root}/users/${u} 0750 ${u}"
        "${cfg.root}/scratch/${u} 0750 ${u}"
      ]) users
      ++ lib.mapAttrsToList (path: user: "${path} 0750 ${user}") cfg.services;

      program = pkgs.writeShellApplication {
        name = "neusis-data";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.getent
          pkgs.procps
          pkgs.util-linux
        ];
        runtimeEnv = {
          ROOT = cfg.root;
          GROUP = cfg.group.name;
          GROUP_ID = cfg.group.gid;
          DIRECTORIES = lib.concatStringsSep "\n" directories;
          MEMBERS = lib.concatStringsSep "\n" users;
          MOUNTS = lib.concatStringsSep "\n" cfg.mountPoints;
        };
        text = builtins.readFile ./neusis-data.sh;
        meta.description = "Check the shared data's layout, and archive the home of someone who left";
      };
    in
    {
      imports = [
        self.nixosModules.accounts
        self.nixosModules.cli
      ];

      options.neusis.shared-data = {
        enable = lib.mkEnableOption "a layout for data the machine's users share";

        root = lib.mkOption {
          type = lib.types.strMatching "/[^ ]*[^ /]";
          example = "/work";
          description = "Where the shared data is.";
        };

        group = {
          name = lib.mkOption {
            type = lib.types.str;
            example = "imaging";
            description = "The group that shares the data.";
          };
          gid = lib.mkOption {
            type = lib.types.ints.positive;
            example = 2000;
            description = "Its id. It is on every file, so it never changes.";
          };
        };

        mountPoints = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          example = [ "/work/datasets" ];
          description = ''
            Directories of the layout that are file systems of their own. While one is not mounted
            nothing is made, so that the layout does not end up on the disk below it.
          '';
        };

        services = lib.mkOption {
          type = lib.types.attrsOf lib.types.str;
          default = { };
          example = {
            "/work/tools/models" = "ollama";
          };
          description = ''
            Directories in the layout that belong to a service, each with the user it runs as. The
            group may read them. Each is directly in one of the layout's own.
          '';
        };
      };

      config = lib.mkMerge [
        {
          neusis.access.permissions.data = {
            description = "read and write the shared data, with a directory of their own";
            groups = lib.optional cfg.enable cfg.group.name;
          };
        }

        (lib.mkIf cfg.enable {
          neusis.cli.enable = true;
          environment.systemPackages = [ program ];

          assertions = lib.mapAttrsToList (path: _: {
            assertion = lib.elem (dirOf path) (
              map (d: "${cfg.root}/${d}") [
                "datasets"
                "tools"
                "scratch"
                "users"
              ]
            );
            message = "neusis.shared-data.services: `${path}` is not directly in datasets, tools, scratch or users under ${cfg.root}, so nothing would make it";
          }) cfg.services;

          users.groups.${cfg.group.name}.gid = cfg.group.gid;

          # a service rather than tmpfiles, which runs before a pool is mounted
          systemd.services.neusis-shared-data = {
            description = "Lay out the shared data under ${cfg.root}";
            wantedBy = [ "multi-user.target" ];
            after = lib.optional config.boot.zfs.enabled "zfs-mount.service";
            unitConfig = {
              RequiresMountsFor = [ cfg.root ];
              AssertPathIsMountPoint = cfg.mountPoints;
            };
            serviceConfig = {
              Type = "oneshot";
              RemainAfterExit = true;
              ExecStart = "${lib.getExe program} lay-out";
            };
          };
        })
      ];
    };
}
