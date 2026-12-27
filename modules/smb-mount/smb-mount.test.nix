# Tests for nixosModules/darwinModules.smb-mount (smb-mount/smb-mount.nix): on NixOS a
# cifs automount fed by a credentials unit, with `neusis smb` (smb-mount.vm.nix runs it); on Darwin a per-user agent that mounts through
# macOS's mounter and links the mount point (or, on demand, the same script by `neusis smb`),
# plus a root daemon for the link's parent.
{ self, ... }:
{
  tests =
    { t, lib, ... }:
    let
      share = {
        server = "smb.example.org";
        share = "cephfs";
        path = "alice";
        user = "alice";
        owner = "alice";
        passwordFile = "/run/agenix/lmbPassword";
      };

      nixos = t.eval.nixos {
        modules = [
          self.nixosModules.smb-mount
          {
            users.users.alice = {
              isNormalUser = true;
              group = "users";
            };
            neusis.smb-mount.mounts.lab = share // {
              mountPoint = "/mnt/lab/cephfs";
            };
          }
        ];
      };

      darwin = t.eval.darwin {
        modules = [
          self.darwinModules.smb-mount
          {
            neusis.smb-mount.mounts.lab = share // {
              mountPoint = "/Volumes/lab/cephfs";
            };
          }
        ];
      };
      agent = darwin.launchd.user.agents.neusis-smb-mount-lab.serviceConfig;
    in
    {
      test-nixos-mounts-cifs-on-access-with-a-credentials-unit = {
        expr =
          let
            fs = nixos.fileSystems."/mnt/lab/cephfs";
            cred = nixos.systemd.services.neusis-smb-cred-lab;
          in
          {
            inherit (fs) device fsType;
            options = fs.options;
            credType = cred.serviceConfig.Type;
            credStays = cred.serviceConfig.RemainAfterExit;
            # the password goes into the file through a shell builtin, from the secret's path
            readsSecret = lib.hasInfix "head -1 /run/agenix/lmbPassword" cred.script;
            writesCred = lib.hasInfix "/run/neusis-smb/lab.cred" cred.script;
            cifs = nixos.boot.supportedFilesystems.cifs or false;
            # `neusis smb lab`, as on a Mac
            command = lib.any (
              p:
              lib.getName p == "neusis-smb"
              && lib.hasInfix "lab) exec /nix/store/" (builtins.unsafeDiscardStringContext p.text)
            ) nixos.environment.systemPackages;
            core = t.hasPkg "neusis" nixos.environment.systemPackages;
            failed = t.failedAssertions nixos;
          };
        expected = {
          device = "//smb.example.org/cephfs/alice";
          fsType = "cifs";
          options = [
            "credentials=/run/neusis-smb/lab.cred"
            "uid=alice"
            "gid=users"
            "rw"
            "noauto"
            "nofail"
            "_netdev"
            "x-systemd.automount"
            "x-systemd.idle-timeout=600"
            "x-systemd.mount-timeout=30"
            "x-systemd.requires=neusis-smb-cred-lab.service"
            "x-systemd.after=neusis-smb-cred-lab.service"
            "x-systemd.after=network-online.target"
            "x-systemd.wants=network-online.target"
          ];
          credType = "oneshot";
          credStays = true;
          readsSecret = true;
          writesCred = true;
          cifs = true;
          command = true;
          core = true;
          failed = [ ];
        };
      };

      test-darwin-agent-mounts-and-a-daemon-makes-the-links-parent = {
        expr = {
          runs = lib.hasSuffix "/bin/neusis-smb-lab" (builtins.head agent.ProgramArguments);
          inherit (agent) RunAtLoad StartInterval;
          daemon = darwin.launchd.daemons.neusis-smb-mount-dir-lab.serviceConfig.ProgramArguments;
          failed = t.failedAssertions darwin;
        };
        expected = {
          runs = true;
          RunAtLoad = true;
          StartInterval = 300;
          daemon = [
            "/bin/sh"
            "-c"
            "/bin/mkdir -p /Volumes/lab && /usr/sbin/chown alice /Volumes/lab"
          ];
          failed = [ ];
        };
      };

      test-darwin-on-demand-has-the-command-instead-of-an-agent = {
        expr =
          let
            d = t.eval.darwin {
              modules = [
                self.darwinModules.smb-mount
                {
                  neusis.smb-mount.mounts.lab = share // {
                    mountPoint = "/Volumes/lab/cephfs";
                    onDemand = true;
                  };
                }
              ];
            };
          in
          {
            agent = d.launchd.user.agents ? neusis-smb-mount-lab;
            command = lib.any (
              p:
              lib.getName p == "neusis-smb"
              && lib.hasInfix "lab) exec /nix/store/" (builtins.unsafeDiscardStringContext p.text)
            ) d.environment.systemPackages;
            daemon = d.launchd.daemons ? neusis-smb-mount-dir-lab;
            failed = t.failedAssertions d;
          };
        expected = {
          agent = false;
          command = true;
          daemon = true;
          failed = [ ];
        };
      };

      # On 2026-12-26 one share mounted at /Volumes/<path>, where another had been, and the other's
      # old link opened it. Each script knows the links of the others, never its own.
      test-darwin-a-mount-drops-the-links-other-shares-left = {
        expr =
          let
            d = t.eval.darwin {
              modules = [
                self.darwinModules.smb-mount
                {
                  neusis.smb-mount.mounts = {
                    lab = share // {
                      mountPoint = "/Volumes/lab/cephfs";
                    };
                    archive = share // {
                      share = "archive";
                      mountPoint = "/Volumes/lab/archive";
                      onDemand = true;
                    };
                  };
                }
              ];
            };
            command = lib.findFirst (p: lib.getName p == "neusis-smb") null d.environment.systemPackages;
            drops = name: link: lib.hasInfix "others=(${link})\n" command.passthru.mounts.${name}.text;
          in
          {
            lab = drops "lab" "/Volumes/lab/archive";
            archive = drops "archive" "/Volumes/lab/cephfs";
          };
        expected = {
          lab = true;
          archive = true;
        };
      };

      test-no-mounts-define-nothing = {
        expr =
          let
            off = t.eval.nixos { modules = [ self.nixosModules.smb-mount ]; };
            offD = t.eval.darwin { modules = [ self.darwinModules.smb-mount ]; };
          in
          {
            cred = off.systemd.services ? neusis-smb-cred-lab;
            cifs = off.boot.supportedFilesystems.cifs or false;
            agents = builtins.filter (lib.hasPrefix "neusis-smb") (builtins.attrNames offD.launchd.user.agents);
          };
        expected = {
          cred = false;
          cifs = false;
          agents = [ ];
        };
      };

      # The docs site renders every option under a placeholder name (`<name>`); `url`'s default
      # once looked itself up in cfg.mounts by that name and failed the docs build from
      # 2026-12-02 to 2026-12-08. It reads its own submodule now, with a defaultText for the docs.
      test-options-render-for-the-docs = {
        expr =
          let
            sys = self.inputs.nixpkgs.lib.nixosSystem {
              modules = [
                t.fixtures.nixosBase
                { nixpkgs.hostPlatform = "x86_64-linux"; }
                self.nixosModules.smb-mount
              ];
            };
            docs = lib.optionAttrSetToDocList sys.options.neusis.smb-mount;
            url = lib.findFirst (o: lib.hasSuffix ".url" o.name) null docs;
          in
          {
            rendered = builtins.stringLength (builtins.toJSON docs) > 0;
            urlName = url.name;
            urlDefault = url.default.text;
            # and a real mount still derives it
            derived = nixos.neusis.smb-mount.mounts.lab.url;
          };
        expected = {
          rendered = true;
          urlName = "neusis.smb-mount.mounts.<name>.url";
          urlDefault = ''"//''${server}/''${share}[/''${path}]"'';
          derived = "//smb.example.org/cephfs/alice";
        };
      };
    };
}
