# curiosity as a live disk (`nix build .#curiosity-live`): the installed system
# (machines/curiosity.nix) extended into a USB image, for recovery and for trying a build
# before it is installed. Write the ISO to a stick directly (not Ventoy).
#
# Nothing on the stick survives a reboot except what comes from the SPARKDATA drive (the USB
# data drive labelled SPARKDATA, ADR-0020):
#   config/curiosity/ssh_host_ed25519_key   the host key. Copied into /etc/ssh in the initrd,
#                                           so agenix can decrypt this host's secrets at boot and
#                                           sshd/tailscale keep one identity. The public half is
#                                           `hostPubkey`; an age copy for the master identity is
#                                           in secrets/bootstrap/curiosity/.
#   config/curiosity/sandhi/leoank/tailscaled.state
#                                           ank's sandhi identity on leoank (ADR-0023): copied
#                                           to /var/lib/sandhi-ank in the initrd too, and saved
#                                           back whenever it changes.
{
  config,
  lib,
  modulesPath,
  ...
}:
let
  sparkdata = "/dev/disk/by-label/SPARKDATA";
  # ank's sandhi state as the initrd sees the root it is about to switch to.
  sandhiState = "/sysroot/var/lib/sandhi-ank";
in
{
  imports = [ "${modulesPath}/installer/cd-dvd/iso-image.nix" ];

  isoImage = {
    volumeID = "CURIOSITY";
    edition = "curiosity";
    makeEfiBootable = true;
    makeUsbBootable = true;
    appendToMenuLabel = " - curiosity";
  };

  # The installed system's disk, boot loader and swap do not apply to the stick: the ISO
  # brings its own root and boot menu.
  disko.enableConfig = false;
  boot.loader.systemd-boot.enable = lib.mkForce false;
  boot.loader.efi.canTouchEfiVariables = lib.mkForce false;

  # comin deploys `nixosConfigurations.curiosity`, the installed system: switching the live
  # disk to it would mount a disk layout the stick does not have. The stick is rebuilt and
  # rewritten instead.
  neusis.services.auto-update.enable = lib.mkForce false;
  # Nothing on a live disk is worth backing up, and its snapshots would age out the laptop's.
  systemd.timers.restic-backups-lab.enable = lib.mkForce false;
  systemd.timers.backup-lab-stale.enable = lib.mkForce false;

  # A live disk joins tailscale as a new device on every boot: the previous one, now
  # offline, is deleted rather than kept as curiosity-old-<timestamp>.
  neusis.services.tailscale.profiles.runxi.deleteOfflineConflicts = true;
  neusis.services.tailscale.profiles.shntnu.deleteOfflineConflicts = true;

  # The kernel's -dev output (headers and build tree) on the image: an out-of-tree
  # module (nvidia-open, spi-hid, n1x-lps0) needs it to build, and no cache holds
  # this kernel, so without it a driver bump on a fresh live boot recompiled the
  # whole kernel to get -dev back (2026-11-19, nvidia-open 615 -> 620).
  system.extraDependencies = [ config.boot.kernelPackages.kernel.dev ];

  # The live session logs straight in: there is no disk to protect, and its password comes
  # from the same host-key secret anyway.
  services.displayManager.autoLogin = {
    enable = true;
    user = "ank";
  };

  # supportedFilesystems.exfat only adds exfatprogs; the driver itself must be in the initrd
  # and loaded for the host-key script's mount (without it, no key and no secrets).
  boot.initrd.supportedFilesystems = [ "exfat" ];
  boot.initrd.kernelModules = [ "exfat" ];

  # The host key from SPARKDATA, before switch-root: agenix installs secrets in early boot
  # (activation or sysinit), before stage 2 could mount the drive. USB storage enumerates
  # late on N1X (after power_wrap), so wait for it; without the drive the boot goes on with
  # a fresh key and no secrets.
  # Without the key the boot stops in the initrd's emergency shell, with the reason on the
  # console: a boot with a fresh key decrypts no secret, so ank has no password (sudo
  # fails), no home secrets and a new SSH identity, which is worse than not booting.
  # Plug SPARKDATA in and reboot, or boot anyway by adding `curiosity.nohostkey` to the
  # kernel command line (e in the boot menu).
  # (Same shape as anvesana's initrd diagnostics: a script in the initrd's /etc run by its
  # /bin/sh; seq, install and mount come from the default coreutils and util-linux-minimal.)
  boot.initrd.systemd.contents."/etc/curiosity-host-key.sh".text = ''
    fail() {
      echo "curiosity: $1. No host key, so no secrets: no password, no home secrets."
      echo "curiosity: plug in SPARKDATA and reboot, or boot with curiosity.nohostkey."
      for p in $(cat /proc/cmdline); do
        if [ "$p" = curiosity.nohostkey ]; then echo "curiosity.nohostkey: booting anyway"; exit 0; fi
      done
      exit 1
    }
    for _ in $(seq 60); do [ -e ${sparkdata} ] && break; sleep 0.5; done
    [ -e ${sparkdata} ] || fail "SPARKDATA not found"
    mkdir -p /run/sparkdata
    mount -t exfat -o ro,fmask=0077,dmask=0077 ${sparkdata} /run/sparkdata || fail "SPARKDATA did not mount"
    k=/run/sparkdata/config/curiosity/ssh_host_ed25519_key
    if [ -f "$k" ]; then
      mkdir -p /sysroot/etc/ssh
      install -m 0600 "$k" /sysroot/etc/ssh/ssh_host_ed25519_key
      install -m 0644 "$k.pub" /sysroot/etc/ssh/ssh_host_ed25519_key.pub
      echo "host key copied"
      # ank's sandhi identity, when one was saved (ADR-0023); a first boot has none and
      # joins anew. tmpfiles hands it to ank before his session starts.
      s=/run/sparkdata/config/curiosity/sandhi/leoank/tailscaled.state
      if [ -f "$s" ]; then
        mkdir -p ${sandhiState}/leoank
        install -m 0600 "$s" ${sandhiState}/leoank/tailscaled.state
        echo "sandhi identity copied"
      fi
      umount /run/sparkdata
    else
      umount /run/sparkdata
      fail "no $k on SPARKDATA"
    fi
  '';
  boot.initrd.systemd.services.curiosity-host-key = {
    description = "Copy curiosity's SSH host key from SPARKDATA";
    # Required by and ordered before initrd.target, so its failure fails that target, whose
    # OnFailure is the emergency shell.
    requiredBy = [ "initrd.target" ];
    after = [ "sysroot.mount" ];
    before = [
      "initrd.target"
      "initrd-switch-root.target"
      "initrd-nixos-activation.service"
    ];
    unitConfig.DefaultDependencies = false;
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "/bin/sh /etc/curiosity-host-key.sh";
      StandardOutput = "journal+console";
    };
  };

  # The live system's sandhi identity goes back to SPARKDATA whenever tsnet rewrites it,
  # which is also how a first join's identity gets there (the installed system keeps
  # /var/lib on its disk).
  systemd.paths.sandhi-state-save = {
    wantedBy = [ "multi-user.target" ];
    pathConfig.PathChanged = "/var/lib/sandhi-ank/leoank/tailscaled.state";
  };
  systemd.services.sandhi-state-save = {
    description = "Save ank's sandhi identity on SPARKDATA";
    # Also once at boot and at activation, so an identity that is not rewritten (one
    # moved into place by hand) reaches SPARKDATA too.
    wantedBy = [ "multi-user.target" ];
    serviceConfig.Type = "oneshot";
    script = ''
      src=/var/lib/sandhi-ank/leoank/tailscaled.state
      dst=/mnt/sparkdata/config/curiosity/sandhi/leoank
      [ -e ${sparkdata} ] || { echo "SPARKDATA is not plugged in; not saved"; exit 0; }
      [ -f "$src" ] || exit 0
      mkdir -p "$dst"
      cp "$src" "$dst/tailscaled.state.new"
      mv -f "$dst/tailscaled.state.new" "$dst/tailscaled.state"
      echo "saved"
    '';
  };
}
