# EXP-20261214-byawhm: user@ restart after an OOM kill, and systemd-oomd on user slices without
# swap, on the lab repo's nixpkgs (carpenter-shen-lab/neusis 60b8f23 pins NixOS a32edd7).
# Observations are printed as `OBS <node> <what> <value>`; the test itself only fails on a
# harness error, so every outcome is recorded.
{
  nixpkgs ? builtins.fetchTree {
    type = "github";
    owner = "NixOS";
    repo = "nixpkgs";
    rev = "a32edd7654519351e48e80372a928df336394670";
    narHash = "sha256-RjR8AyvGlWuw16XRj7C1YDEw4E27ciuyPeB2nDMzgTU=";
  },
}:
let
  pkgs = import nixpkgs { system = "x86_64-linux"; };
  py = "${pkgs.python3}/bin/python3";

  # allocate 64 KB at a time until process PID is gone (or 4 GB), then exit; small steps, so
  # the few hundred KB each kill frees lets it go on and notice (8 MB steps stalled in the
  # kernel and it killed the whole system, run-2). It can still stall (run-6), so systemd
  # stops it after 90 s (RuntimeMaxSec) either way; run-7 timed out at 30 s on a loaded host.
  hogUntilGone = pkgs.writeText "hog-until-gone.py" ''
    import os, sys
    pid, chunks = sys.argv[1], []
    while os.path.exists(f"/proc/{pid}") and len(chunks) < 65536:
        chunks.append(b"\x01" * (64 << 10))
    print("hog held", len(chunks) // 16, "MB", flush=True)
  '';
  # fill fast until MemAvailable < 200 MB, then grow by argv[1] MB/s (re-reading a 400 MB file
  # meanwhile, so the page cache is evicted and refaults) until something kills it, up to 300 s
  hogGrow = pkgs.writeText "hog-grow.py" ''
    import sys, time
    rate = float(sys.argv[1])
    def avail():
        for l in open("/proc/meminfo"):
            if l.startswith("MemAvailable:"):
                return int(l.split()[1]) // 1024
    chunks = []
    while avail() > 200:
        chunks.append(b"\x01" * (1 << 20))
    f = open("/var/lib/thrash/blob", "rb")
    t0 = time.time()
    while time.time() - t0 < 300:
        for _ in range(max(1, int(rate * 4))):
            chunks.append(b"\x01" * (1 << 18))
        if not f.read(4 << 20):
            f.seek(0)
        time.sleep(0.25)
  '';

  # every 1 s: time, some avg10, full avg10 of user.slice's memory pressure
  psiSampler = pkgs.writeText "psi-sampler.py" ''
    import time
    out = open("/tmp/psi.txt", "w", buffering=1)
    while True:
        v = {}
        for l in open("/sys/fs/cgroup/user.slice/memory.pressure"):
            k, *kv = l.split()
            v[k] = dict(x.split("=") for x in kv)["avg10"]
        out.write(f"{time.time():.0f} {v['some']} {v['full']}\n")
        time.sleep(1)
  '';

  common =
    { lib, ... }:
    {
      virtualisation.memorySize = 1024;
      virtualisation.diskSize = 2048;
      users.users.alice = {
        isNormalUser = true;
        uid = 1000;
        linger = true;
      };
      users.users.bob = {
        isNormalUser = true;
        uid = 1001;
        linger = true;
      };
      # a lingering user's always-on service, like saarthi-node
      systemd.user.services.probe = {
        wantedBy = [ "default.target" ];
        serviceConfig.ExecStart = "${pkgs.coreutils}/bin/sleep infinity";
      };
      # as on spirit and oppy: the OOM killer kills, the kernel does not panic (the test
      # instrumentation's default is 2)
      boot.kernel.sysctl."vm.panic_on_oom" = 0;
      # keep the test driver's shell out of the kernel's choice
      systemd.services.backdoor.serviceConfig.OOMScoreAdjust = -1000;
    };
in
pkgs.testers.runNixOSTest {
  name = "exp-user-restart-oomd";
  nodes = {
    control = common;
    restart = {
      imports = [ common ];
      systemd.services."user@".serviceConfig.Restart = "on-failure";
    };
    spaced = {
      imports = [ common ];
      systemd.services."user@".serviceConfig = {
        Restart = "on-failure";
        RestartSec = "5s";
      };
    };
    oomd = {
      imports = [ common ];
      systemd.oomd.enableUserSlices = true;
    };
  };
  testScript = ''
    import time

    def obs(node, what, value):
        print(f"OBS {node.name} {what} {value}", flush=True)

    def mgr_pid(node, uid=1000):
        return node.succeed(f"systemctl show -P MainPID user@{uid}.service").strip()

    def up(node, uid=1000):
        return node.execute(
            f"systemctl is-active user@{uid}.service && "
            f"systemctl --machine={'alice' if uid == 1000 else 'bob'}@ --user is-active probe.service"
        )[0] == 0

    def wait_back(node, label, timeout=60):
        t0 = time.time()
        while time.time() - t0 < timeout:
            if up(node):
                obs(node, f"{label}.back_after_s", round(time.time() - t0, 1))
                return True
            time.sleep(0.5)
        obs(node, f"{label}.back_after_s", f"none-within-{timeout}")
        obs(node, f"{label}.state", node.execute("systemctl show -P ActiveState -P Result -P NRestarts user@1000.service | tr '\\n' ' '")[1].strip())
        return False

    def kill9(node, label):
        pid = mgr_pid(node)
        node.succeed(f"kill -9 {pid}")
        return wait_back(node, label)

    def oom_kill(node, label):
        pid = mgr_pid(node)
        # the manager first in the kernel's choice (on spirit, at 1.5 TB, the adj 100/200 of user
        # managers and services outweighs any process below ~150 GB); the hog stays killable,
        # because an unkillable one took the whole VM down on a loaded host (runs 2, 6, 8)
        node.succeed(f"${pkgs.util-linux}/bin/choom -n 1000 -p {pid}")
        _, out = node.execute(f"systemd-run --wait --pipe -p RuntimeMaxSec=90 ${py} ${hogUntilGone} {pid} 2>&1")
        obs(node, f"{label}.hog", out.strip().splitlines()[-1].replace(" ", "_"))
        killed = node.succeed("journalctl -k -b --no-pager | grep -c 'Out of memory: Killed' || true").strip()
        obs(node, f"{label}.kernel_kills_total", killed)
        obs(node, f"{label}.user@1000_log", node.succeed("journalctl -b --no-pager -u user@1000.service -o cat | grep -E 'Failed with result|Main process exited|Scheduled restart|start-limit|OOM killer' | tail -4 | tr ' \\n' '_|'").strip())
        return wait_back(node, label)

    start_all()
    for n in (control, restart, spaced, oomd):
        n.wait_for_unit("multi-user.target")
        n.wait_until_succeeds("systemctl is-active user@1000.service user@1001.service")
        n.wait_until_succeeds("systemctl --machine=alice@ --user is-active probe.service")
        obs(n, "user@_Restart", n.succeed("systemctl show -P Restart -P RestartUSec -P StartLimitBurst -P StartLimitIntervalUSec -P OOMPolicy user@1000.service | tr '\\n' ' '").strip().replace(" ", ","))

    # H1: one SIGKILL of the manager, as the kernel delivers it
    for n in (control, restart, spaced):
        kill9(n, "sigkill")

    # H1: a real kernel OOM kill, the manager chosen by the kernel (oom_score_adj 100)
    for n in (control, restart, spaced):
        if not up(n):
            n.succeed("systemctl reset-failed user@1000.service; systemctl start user@1000.service")
            n.wait_until_succeeds("systemctl --machine=alice@ --user is-active probe.service")
        oom_kill(n, "oomkill")

    # H1: a burst, six SIGKILLs each as soon as the manager is back
    for n in (restart, spaced):
        n.succeed("systemctl reset-failed user@1000.service || true")
        if not up(n):
            n.succeed("systemctl start user@1000.service")
            n.wait_until_succeeds("systemctl --machine=alice@ --user is-active probe.service")
        ok = 0
        for i in range(6):
            if not kill9(n, f"burst{i}"):
                break
            ok += 1
        obs(n, "burst.survived_kills", ok)

    # H2: systemd-oomd on user slices, no swap
    o = oomd
    obs(o, "oomd_user.slice", o.succeed("systemctl show -P ManagedOOMMemoryPressure -P ManagedOOMMemoryPressureLimit user.slice | tr '\\n' ' '").strip().replace(" ", ","))
    obs(o, "swap", o.succeed("swapon --show=NAME --noheadings | wc -l").strip())
    o.succeed("mkdir -p /var/lib/thrash && dd if=/dev/urandom of=/var/lib/thrash/blob bs=1M count=400 status=none && chmod -R a+r /var/lib/thrash")

    def h2(label, cmd, timeout):
        o.succeed("journalctl --rotate; journalctl --vacuum-time=1s; dmesg -C")
        # sample user.slice's memory pressure (some avg10, full avg10) every 2 s while it runs
        o.succeed("systemd-run --unit=psi-sampler ${py} ${psiSampler}")
        t0 = time.time()
        rc, out = o.execute(f"timeout {timeout} {cmd} 2>&1 | tail -3")
        obs(o, f"{label}.ran_s", round(time.time() - t0, 1))
        obs(o, f"{label}.rc_out", f"{rc}:" + out.strip().replace(" ", "_").replace("\n", "|")[:300])
        o.succeed("systemctl stop psi-sampler")
        obs(o, f"{label}.psi_max_some_full", o.succeed("awk 'NF>=3 { if ($2>s) s=$2; if ($3>f) f=$3 } END { print s\",\"f }' /tmp/psi.txt").strip())
        obs(o, f"{label}.psi_secs_some_over_80", o.succeed("awk 'NF>=3 && $2>80 {n++} END {print n+0}' /tmp/psi.txt").strip())
        obs(o, f"{label}.oomd_kills", o.succeed("journalctl -b --no-pager -u systemd-oomd -o cat | grep -iE 'kill' | tr ' \\n' '_|' || true").strip() or "none")
        obs(o, f"{label}.kernel_kills", o.succeed("dmesg | grep -E 'Out of memory: Killed' | sed -E 's/.*Killed process [0-9]+ \\(([^)]*)\\).*UID:([0-9]+).*/\\1:uid\\2/' | tr '\\n' ' ' || true").strip() or "none")
        obs(o, f"{label}.alice_ok", up(o))
        obs(o, f"{label}.bob_ok", up(o, 1001))
        for uid, who in ((1000, "alice"), (1001, "bob")):
            if not up(o, uid):
                o.execute(f"systemctl reset-failed user@{uid}.service; systemctl start user@{uid}.service")
                o.wait_until_succeeds(f"systemctl --machine={who}@ --user is-active probe.service", timeout=60)

    # choom: the scope would inherit the test shell's -1000 (run-5); an ssh session has 0
    scope = "systemd-run --uid=1001 --slice=user-1001.slice --scope ${pkgs.util-linux}/bin/choom -n 0 --"
    user_svc = "systemd-run --machine=bob@ --user --wait --pipe --unit=grow"
    # in a scope under bob's user slice, where an ssh session's processes live; slow, then fast
    h2("scope_grow_4MBps", f"{scope} ${py} ${hogGrow} 4", 360)
    h2("scope_grow_64MBps", f"{scope} ${py} ${hogGrow} 64", 360)
    # as one of bob's own user services, inside user@1001.service
    h2("usersvc_grow_4MBps", f"{user_svc} ${py} ${hogGrow} 4", 360)
  '';
}
