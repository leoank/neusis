# SMB shares mounted with the password from a file (an agenix secret), on NixOS and nix-darwin.
#
#   imports = [ self.nixosModules.smb-mount ];   # or self.darwinModules.smb-mount
#   neusis.smb-mount.mounts.lab-cephfs = {
#     server = "<gateway>";  share = "cephfs";  path = "alice";  user = "alice";
#     owner = "alice";  passwordFile = config.age.secrets.labPassword.path;
#     mountPoint = "/mnt/lab/cephfs";
#   };
#
# NixOS: a cifs mount, mounted on first access (systemd automount) and dropped when idle. A
# oneshot unit writes `username=`/`password=` into a root-only credentials file under /run
# before each mount, from `passwordFile`; the password is never on a command line.
# `neusis smb <name> mount|umount|status` does by hand what the automount does by itself, and says
# why a mount failed; unmounting asks for an administrator, refuses while a file is open, and stops
# the units that require the mount, all as systemd does.
#
# nix-darwin: macOS's `mount_smbfs` takes a password only from a prompt, the URL (visible in
# `ps`) or the keychain, and does not use a keychain copy with `-N` here
# (EXP-20261202-mvs0hr). So a launchd agent in the owner's session mounts through macOS's own
# mounter, AppleScript `mount volume … with password …`, with the script fed to `osascript -`
# on stdin. That mounter picks the mount point (/Volumes/<directory>), so `mountPoint` is a
# link to it, which the agent keeps current. It runs at login and every `interval` seconds,
# and remounts when the share is gone or stops answering (a tailnet drop). A root launchd
# daemon recreates the link's parent at boot, owned by `owner`. With `onDemand` there is no
# agent, only `neusis smb <name> mount|umount|status`, which runs the same script, so the share is
# mounted only while needed (macOS notifies on every network change that drops a mount).
{ self, ... }:
{
  flake.systemModules.smb-mount =
    {
      config,
      _class,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.neusis.smb-mount;
      isLinux = _class == "nixos";
      isDarwin = _class == "darwin";

      mountType = lib.types.submodule (
        { config, ... }:
        {
          options = {
            server = lib.mkOption {
              type = lib.types.str;
              description = "SMB server (host name).";
            };
            share = lib.mkOption {
              type = lib.types.str;
              description = "Share on the server.";
            };
            path = lib.mkOption {
              type = lib.types.str;
              default = "";
              description = "Directory inside the share to mount (empty: the share itself).";
            };
            user = lib.mkOption {
              type = lib.types.str;
              description = "SMB user name (no domain).";
            };
            passwordFile = lib.mkOption {
              type = lib.types.str;
              description = ''
                File whose first line is the password, read when mounting; typically an agenix
                secret (on Darwin readable by `owner`, e.g. a home secret's path).
              '';
            };
            owner = lib.mkOption {
              type = lib.types.str;
              description = "Local user who owns the mount (NixOS uid/gid; Darwin: the agent runs as them).";
            };
            mountPoint = lib.mkOption {
              type = lib.types.str;
              description = ''
                NixOS: where it is mounted. Darwin: a link to where macOS mounts it
                (`/Volumes/<last component of share/path>`).
              '';
            };
            options = lib.mkOption {
              type = lib.types.listOf lib.types.str;
              default = [ ];
              description = "NixOS: extra mount options for cifs.";
            };
            interval = lib.mkOption {
              type = lib.types.ints.positive;
              default = 300;
              description = "Darwin: seconds between checks of the mount.";
            };
            onDemand = lib.mkOption {
              type = lib.types.bool;
              default = false;
              description = ''
                Darwin: no agent keeping the share mounted; `neusis smb <name> mount|umount|status`
                mounts and unmounts it by hand.
              '';
            };
            url = lib.mkOption {
              type = lib.types.str;
              readOnly = true;
              # from the submodule's own values, not cfg.mounts.${name}: the docs evaluate the
              # option under a placeholder name that is not in cfg.mounts
              default = "//${config.server}/${config.share}${
                lib.optionalString (config.path != "") "/${config.path}"
              }";
              defaultText = lib.literalExpression ''"//''${server}/''${share}[/''${path}]"'';
              description = "The share as //server/share[/path] (derived).";
            };
          };
        }
      );

      credFile = name: "/run/neusis-smb/${name}.cred";
      unitName = name: "neusis-smb-cred-${name}";

      otherLinks = name: map (m: m.mountPoint) (lib.attrValues (removeAttrs cfg.mounts [ name ]));

      # Darwin: `mount` (the default) mounts if needed, through macOS's mounter, and points
      # mountPoint at the mount; `umount` unmounts and drops the link; `status` says where.
      darwinMount =
        name: m:
        pkgs.writeShellApplication {
          name = "neusis-smb-${name}";
          runtimeInputs = [
            pkgs.coreutils
            pkgs.gnused
            pkgs.gawk
          ];
          text = ''
            src=${lib.escapeShellArg "${m.user}@${m.server}/${m.share}${lib.optionalString (m.path != "") "/${m.path}"}"}
            link=${lib.escapeShellArg m.mountPoint}
            pwfile=${m.passwordFile}

            # where the share is mounted now, from mount(8): "//<src> on <dir> (smbfs, …)"
            where() {
              /sbin/mount | awk -v s="//$src on " '
                index(tolower($0), tolower(s)) == 1 { sub(/^[^ ]+ on /, ""); sub(/ \(smbfs.*$/, ""); print; exit }'
            }

            dir=$(where)
            case "''${1:-mount}" in
              mount) ;;
              umount | unmount)
                if [ -z "$dir" ]; then
                  echo "not mounted"
                elif timeout 15 ls "$dir" >/dev/null 2>&1; then
                  # answering: a plain unmount, which refuses while files are open
                  /usr/sbin/diskutil unmount "$dir"
                else
                  echo "$dir does not answer; unmounting by force" >&2
                  /sbin/umount -f "$dir" || /usr/sbin/diskutil unmount force "$dir"
                fi
                [ -L "$link" ] && [ -z "$(where)" ] && rm -f "$link"
                exit 0
                ;;
              status)
                if [ -n "$dir" ]; then echo "mounted at $dir ($link)"; else echo "not mounted"; fi
                exit 0
                ;;
              *)
                echo "usage: neusis smb ${name} [mount|umount|status]" >&2
                exit 2
                ;;
            esac
            # mounted but not answering (the tailnet dropped): unmount, so it is mounted afresh
            if [ -n "$dir" ] && ! timeout 15 ls "$dir" >/dev/null 2>&1; then
              echo "$dir does not answer; unmounting" >&2
              /sbin/umount -f "$dir" || /usr/sbin/diskutil unmount force "$dir" || true
              dir=
            fi
            if [ -z "$dir" ]; then
              [ -r "$pwfile" ] || { echo "cannot read the password file $pwfile" >&2; exit 1; }
              pw=$(head -1 "$pwfile" | sed 's/\\/\\\\/g; s/"/\\"/g')
              # the password reaches osascript on stdin, never as an argument
              result=$(printf '%s\n' \
                'try' \
                "mount volume \"smb://''${src#*@}\" as user name \"${
                  lib.escape [ "\"" "\\" "$" "`" ] m.user
                }\" with password \"$pw\"" \
                'return "MOUNTED"' \
                'on error e number n' \
                'return "ERROR " & n & " " & e' \
                'end try' | /usr/bin/osascript -)
              unset pw
              echo "$result"
              dir=$(where)
              [ -n "$dir" ] || { echo "not mounted after: $result" >&2; exit 1; }
            fi
            # macOS names the directory after the last component of share/path and gives the name to
            # the next share once this one is gone: a link left by another share would now open ours
            others=(${lib.escapeShellArgs (otherLinks name)})
            for other in "''${others[@]}"; do
              if [ "$(readlink "$other" 2>/dev/null)" = "$dir" ]; then
                rm -f "$other"
                echo "dropped $other, left by another share: $dir is this one now"
              fi
            done
            if [ "$(readlink "$link" 2>/dev/null)" != "$dir" ]; then
              ln -sfn "$dir" "$link"
              echo "$link -> $dir"
            fi
          '';
        };

      # NixOS: the same three on systemd's units. Opening the directory is what mounts it, so `status`
      # asks systemd and never touches the directory.
      linuxMount =
        name: m:
        pkgs.writeShellApplication {
          name = "neusis-smb-${name}";
          runtimeInputs = [
            pkgs.coreutils
            config.systemd.package
          ];
          text = ''
            dir=${lib.escapeShellArg m.mountPoint}
            unit=$(systemd-escape --path --suffix=mount "$dir")
            mounted() { systemctl is-active --quiet "$unit"; }

            case "''${1:-mount}" in
              mount)
                # systemd gives a mount 30 seconds
                if timeout --kill-after=1 45 ls "$dir" >/dev/null 2>&1 && mounted; then
                  echo "mounted at $dir"
                elif mounted; then
                  echo "$dir is mounted and does not answer: neusis smb ${name} umount" >&2
                  exit 1
                else
                  echo "not mounted:" >&2
                  journalctl --quiet --no-pager --output=cat --lines=5 --unit="$unit" >&2 || true
                  exit 1
                fi
                ;;
              umount | unmount)
                if ! mounted; then
                  echo "not mounted"
                elif systemctl stop "$unit" && ! mounted; then
                  echo "unmounted; opening $dir mounts it again"
                else
                  echo "$dir is still mounted: files are open in it, or an administrator has to do this" >&2
                  exit 1
                fi
                ;;
              status)
                if mounted; then echo "mounted at $dir"; else echo "not mounted; opening $dir mounts it"; fi
                ;;
              *)
                echo "usage: neusis smb ${name} [mount|umount|status]" >&2
                exit 2
                ;;
            esac
          '';
        };

      mountScript = if isDarwin then darwinMount else linuxMount;

      # `neusis smb`: the script of each mount, by its name
      command = pkgs.writeShellApplication {
        name = "neusis-smb";
        passthru.mounts = lib.mapAttrs mountScript cfg.mounts;
        text = ''
          usage() {
            echo "Mount and unmount this machine's SMB shares."
            echo
            echo "  neusis smb <${lib.concatStringsSep "|" (lib.attrNames cfg.mounts)}> [mount|umount|status]"
          }
          name=''${1:-}
          shift || true
          case "$name" in
            "" | -h | --help | help) usage ;;
          ${lib.concatStrings (
            lib.mapAttrsToList (
              n: m: "  ${lib.escapeShellArg n}) exec ${lib.getExe (mountScript n m)} \"$@\" ;;\n"
            ) cfg.mounts
          )}
            *)
              echo "neusis smb: no share $name" >&2
              usage >&2
              exit 2
              ;;
          esac
        '';
      };
    in
    {
      imports = [ self.systemModules.cli ];

      options.neusis.smb-mount.mounts = lib.mkOption {
        type = lib.types.attrsOf mountType;
        default = { };
        description = "SMB shares to mount, by name.";
      };

      config = lib.mkIf (cfg.mounts != { }) (
        {
          assertions = lib.mapAttrsToList (n: m: {
            assertion = isLinux || isDarwin;
            message = "neusis.smb-mount.mounts.${n}: needs systemd (NixOS) or launchd (nix-darwin).";
          }) cfg.mounts;
          neusis.cli.enable = true;
          environment.systemPackages = [ command ] ++ lib.optional isLinux pkgs.cifs-utils;
        }
        // lib.optionalAttrs isLinux {
          boot.supportedFilesystems.cifs = true;

          systemd.services = lib.mapAttrs' (
            n: m:
            lib.nameValuePair (unitName n) {
              description = "Credentials for the SMB mount ${n}";
              serviceConfig = {
                Type = "oneshot";
                RemainAfterExit = true;
              };
              # printf is a builtin: the password is never an argument of a process
              script = ''
                umask 077
                mkdir -p /run/neusis-smb
                pw=$(head -1 ${lib.escapeShellArg m.passwordFile})
                printf 'username=%s\npassword=%s\n' ${lib.escapeShellArg m.user} "$pw" >${credFile n}.tmp
                unset pw
                mv -f ${credFile n}.tmp ${credFile n}
              '';
            }
          ) cfg.mounts;

          fileSystems = lib.mapAttrs' (
            n: m:
            lib.nameValuePair m.mountPoint {
              device = m.url;
              fsType = "cifs";
              options = [
                "credentials=${credFile n}"
                "uid=${m.owner}"
                "gid=${config.users.users.${m.owner}.group}"
                "rw"
                "noauto"
                "nofail"
                "_netdev"
                "x-systemd.automount"
                "x-systemd.idle-timeout=600"
                "x-systemd.mount-timeout=30"
                "x-systemd.requires=${unitName n}.service"
                "x-systemd.after=${unitName n}.service"
                "x-systemd.after=network-online.target"
                "x-systemd.wants=network-online.target"
              ]
              ++ m.options;
            }
          ) cfg.mounts;
        }
        // lib.optionalAttrs isDarwin {
          launchd.user.agents = lib.mapAttrs' (
            n: m:
            lib.nameValuePair "neusis-smb-mount-${n}" {
              serviceConfig = {
                ProgramArguments = [ (lib.getExe (darwinMount n m)) ];
                RunAtLoad = true;
                StartInterval = m.interval;
                StandardOutPath = "/tmp/neusis-smb-mount-${n}.log";
                StandardErrorPath = "/tmp/neusis-smb-mount-${n}.log";
              };
            }
          ) (lib.filterAttrs (_: m: !m.onDemand) cfg.mounts);

          # the link's parent, owned by the owner; /Volumes is root's and may be tidied at boot
          launchd.daemons = lib.mapAttrs' (
            n: m:
            lib.nameValuePair "neusis-smb-mount-dir-${n}" {
              serviceConfig = {
                ProgramArguments = [
                  "/bin/sh"
                  "-c"
                  "/bin/mkdir -p ${lib.escapeShellArg (dirOf m.mountPoint)} && /usr/sbin/chown ${lib.escapeShellArg m.owner} ${lib.escapeShellArg (dirOf m.mountPoint)}"
                ];
                RunAtLoad = true;
              };
            }
          ) cfg.mounts;
        }
      );
    };
}
