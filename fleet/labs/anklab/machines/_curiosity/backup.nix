# curiosity's backup: ank's work, encrypted by restic on the laptop, to teraraid3 on the LMB's
# storage (its NFS server's SMB, the share rogue mounts too: EXP-20261221-dh6e6d).
#
# What goes in is a list of work directories, not the home: the lab keeps personal data off its
# network storage and makes no exception for encrypted data (docs/lmb/compute.md), so browser
# profiles, mail, keyrings and the personal folders stay out (Ank, 2026-12-22). Configuration
# needs no backup: it is this repo.
#
# The share answers only from networks that reach the lab. Where it does not, a run is skipped,
# not failed, and the next one tries again. What is watched is the outcome: when no backup has
# succeeded for `staleDays`, a daily check alerts through neusis-notify.
#
# Restoring, on this machine: `sudo restic-lab snapshots`, `sudo restic-lab restore latest
# --target <dir>`. Elsewhere: restic, the share, and the password from
# `agenix view fleet/secrets/ank/curiosityBackupPassword.age` (the master identity).
{ self }:
{
  config,
  lib,
  pkgs,
  ...
}:
let
  server = "nfs1.lmb.internal";
  mountPoint = "/mnt/lmb/teraraid";
  home = config.users.users.ank.home;
  stamp = "/var/lib/neusis-backup/lab";
  staleDays = 7;
  inherit (config.neusis.auto-update) notify;
in
{
  age.secrets.curiosityBackupPassword = {
    rekeyFile = ../../../../secrets/ank/curiosityBackupPassword.age;
    generator.script = "alnum";
  };

  neusis.smb-mount.mounts.lmb-teraraid = {
    inherit server mountPoint;
    share = "teraraid3";
    path = "kumar";
    user = "kumar";
    owner = "ank";
    passwordFile = config.age.secrets.lmbPassword.path;
  };

  services.restic.backups.lab = {
    repository = "${mountPoint}/backups/curiosity";
    passwordFile = config.age.secrets.curiosityBackupPassword.path;
    initialize = true;
    paths = [
      "${home}/workspace"
      "${home}/Projects"
      "${home}/.claude"
    ];
    exclude = [
      # recreated by a clone or a build
      "${home}/workspace/repos/nixpkgs"
      "target"
      "node_modules"
      ".venv"
      ".direnv"
      "__pycache__"
      # Claude Code: its sessions, plans and memory are kept; caches and the login are not
      "${home}/.claude/.credentials.json"
      "${home}/.claude/cache"
      "${home}/.claude/debug"
      "${home}/.claude/plugins"
      "${home}/.claude/telemetry"
    ];
    extraBackupArgs = [ "--exclude-caches" ];
    pruneOpts = [
      "--keep-daily 14"
      "--keep-weekly 8"
      "--keep-monthly 12"
    ];
    # The repository's structure and a twentieth of its data, read back each time.
    runCheck = true;
    checkOpts = [ "--read-data-subset=5%" ];
    # Several tries a day: a laptop is often asleep, off, or away from the lab.
    timerConfig = {
      OnCalendar = "*-*-* 09..23/3:15";
      RandomizedDelaySec = "10m";
    };
  };

  systemd.services.restic-backups-lab.serviceConfig = {
    # Exit 1-254 skips the run without failing the unit.
    ExecCondition = pkgs.writeShellScript "lab-share-reachable" ''
      ${pkgs.coreutils}/bin/timeout 5 ${pkgs.bash}/bin/bash -c ': </dev/tcp/${server}/445' 2>/dev/null ||
        { echo "${server} is not reachable from this network; skipped"; exit 1; }
    '';
    # Runs only after the backup, prune and check all succeeded.
    ExecStartPost = "${pkgs.coreutils}/bin/touch ${stamp}";
    StateDirectory = "neusis-backup";
  };

  # The alert's credentials, also on the live disk, where auto-update is off and declares none.
  age.secrets.autoUpdateNotify.rekeyFile = config.neusis.lab.notify.environmentFile;

  systemd.services.backup-lab-stale = {
    description = "Alert when curiosity has had no successful backup for ${toString staleDays} days";
    startAt = "*-*-* 12:45";
    path = [ self.packages.${pkgs.stdenv.hostPlatform.system}.neusis-notify ];
    environment = {
      NTFY_URL = notify.ntfyUrl;
      ALERT_FROM = toString notify.emailFrom;
      ALERT_TO = lib.concatStringsSep "," notify.emailTo;
    };
    serviceConfig.Type = "oneshot";
    script = ''
      if [ -e ${stamp} ]; then
        days=$(( ($(date +%s) - $(stat -c %Y ${stamp})) / 86400 ))
        [ "$days" -ge ${toString staleDays} ] || { echo "last backup $days days ago"; exit 0; }
        what="last succeeded $days days ago"
      else
        what="has never succeeded"
      fi
      neusis-notify --env-file ${notify.environmentFile} --priority high --tags warning \
        --title "curiosity's backup is stale" \
        "The backup to teraraid $what. On curiosity: journalctl -u restic-backups-lab"
    '';
  };
  systemd.timers.backup-lab-stale.timerConfig.Persistent = true;
}
