# EXP-20261207-mpedww: one job built on ghost001, in its build directory (build-dir):
#   kind = "probe": a 4 KiB write with O_DSYNC every 0.2 s for `seconds`, one line each:
#                   <epoch ms> <latency us>   (what SQLite's commits look like to the disk)
#   kind = "write": zeros with dd bs=1M for up to `seconds` (at most 4 GiB), then fsync;
#                   one line: <start ms> <end ms> <bytes>   (a build's unpack and compile)
# The first line of each output names the filesystem the job wrote on. `nonce` makes each
# derivation new, so it is always built and never substituted.
{
  kind,
  nonce,
  seconds ? "100",
}:
let
  pkgs = import (builtins.getFlake "nixpkgs") { };
in
pkgs.runCommand "exp-mpedww-${kind}"
  {
    inherit nonce;
    # built on ghost001 itself, never handed to a remote builder
    preferLocalBuild = true;
    allowSubstitutes = false;
  }
  ''
    echo "# $(df -P . | tail -1)" > $out
    end=$(( $(date +%s) + ${seconds} ))
    case ${kind} in
      probe)
        while [ "$(date +%s)" -lt "$end" ]; do
          t0=$(date +%s%N)
          dd if=/dev/zero of=p bs=4k count=1 oflag=dsync conv=notrunc status=none
          t1=$(date +%s%N)
          echo "$(( t0 / 1000000 )) $(( (t1 - t0) / 1000 ))" >> $out
          sleep 0.2
        done
        ;;
      write)
        s=$(date +%s%N)
        timeout ${seconds} dd if=/dev/zero of=big bs=1M count=4096 status=none || true
        sync big
        e=$(date +%s%N)
        echo "$(( s / 1000000 )) $(( e / 1000000 )) $(stat -c %s big)" >> $out
        rm -f big
        ;;
    esac
  ''
