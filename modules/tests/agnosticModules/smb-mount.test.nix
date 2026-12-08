# Tests for nixosModules/darwinModules.smb-mount (agnosticModules/smb-mount.nix): on NixOS a
# cifs automount fed by a credentials unit; on Darwin a per-user agent that mounts through
# macOS's mounter and links the mount point (or, on demand, the same script on PATH),
# plus a root daemon for the link's parent.
{ self, ... }:
{
  perSystem =
    { lib, ... }:
    let
      t = self.neusis.lib.tests;
      share = {
        server = "smb.example.org";
        share = "cephfs";
        path = "kumar";
        user = "kumar";
        owner = "ank";
        passwordFile = "/run/agenix/lmbPassword";
      };

      nixos = t.evalNixos {
        modules = [
          self.nixosModules.smb-mount
          {
            users.users.ank = {
              isNormalUser = true;
              group = "users";
            };
            neusis.services.smb-mount.mounts.lab = share // {
              mountPoint = "/mnt/lmb/cephfs";
            };
          }
        ];
      };

      darwin = t.evalDarwin {
        modules = [
          self.darwinModules.smb-mount
          {
            neusis.services.smb-mount.mounts.lab = share // {
              mountPoint = "/Volumes/lmb/cephfs";
            };
          }
        ];
      };
      agent = darwin.launchd.user.agents.neusis-smb-mount-lab.serviceConfig;
    in
    {
      tests.smb-mount = {
        test-nixos-mounts-cifs-on-access-with-a-credentials-unit = {
          expr =
            let
              fs = nixos.fileSystems."/mnt/lmb/cephfs";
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
              failed = t.failedAssertions nixos;
            };
          expected = {
            device = "//smb.example.org/cephfs/kumar";
            fsType = "cifs";
            options = [
              "credentials=/run/neusis-smb/lab.cred"
              "uid=ank"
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
            failed = [ ];
          };
        };

        test-darwin-agent-mounts-and-a-daemon-makes-the-links-parent = {
          expr = {
            runs = lib.hasSuffix "/bin/smb-lab" (builtins.head agent.ProgramArguments);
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
              "/bin/mkdir -p /Volumes/lmb && /usr/sbin/chown ank /Volumes/lmb"
            ];
            failed = [ ];
          };
        };

        test-darwin-on-demand-puts-the-script-on-path-instead-of-an-agent = {
          expr =
            let
              d = t.evalDarwin {
                modules = [
                  self.darwinModules.smb-mount
                  {
                    neusis.services.smb-mount.mounts.lab = share // {
                      mountPoint = "/Volumes/lmb/cephfs";
                      onDemand = true;
                    };
                  }
                ];
              };
            in
            {
              agent = d.launchd.user.agents ? neusis-smb-mount-lab;
              onPath = t.hasPkg "smb-lab" d.environment.systemPackages;
              daemon = d.launchd.daemons ? neusis-smb-mount-dir-lab;
              failed = t.failedAssertions d;
            };
          expected = {
            agent = false;
            onPath = true;
            daemon = true;
            failed = [ ];
          };
        };

        test-no-mounts-define-nothing = {
          expr =
            let
              off = t.evalNixos { modules = [ self.nixosModules.smb-mount ]; };
              offD = t.evalDarwin { modules = [ self.darwinModules.smb-mount ]; };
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
                inherit (t) specialArgs;
                modules = [
                  t.fixtures.nixosBase
                  { nixpkgs.hostPlatform = "x86_64-linux"; }
                  self.nixosModules.smb-mount
                ];
              };
              docs = lib.optionAttrSetToDocList sys.options.neusis.services.smb-mount;
              url = lib.findFirst (o: lib.hasSuffix ".url" o.name) null docs;
            in
            {
              rendered = builtins.stringLength (builtins.toJSON docs) > 0;
              urlName = url.name;
              urlDefault = url.default.text;
              # and a real mount still derives it
              derived = nixos.neusis.services.smb-mount.mounts.lab.url;
            };
          expected = {
            rendered = true;
            urlName = "neusis.services.smb-mount.mounts.<name>.url";
            urlDefault = ''"//''${server}/''${share}[/''${path}]"'';
            derived = "//smb.example.org/cephfs/kumar";
          };
        };
      };
    };
}
