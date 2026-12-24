# Nix on the LMB machines: a guide for agents

How to run Nix-based projects on the MRC LMB scientific computing machines (the DGX Spark
`lgspark*` boxes and the SLURM cluster), without root, and the traps found on the way. Every
claim here was tested; the experiment that rests it is named in brackets (`notes/experiments/`,
phase PHS-20261202-jt9nf7). Updated 2026-12-09. The shared binary cache is a signed file cache
on `/flash` (see "Sharing builds between machines"). On the sparks, ank's home-manager home runs
behind a swapped `$HOME` in proot (below, and in full in [`spark-homes.md`](spark-homes.md)).

Never write internal addresses (IPs, the lab's internal DNS domain, server names of the NFS
and SMB services) into notes, logs or docs; refer to hosts by their short names.

## The machines

| | sparks `lgspark1,2,4,5` | submit hosts `hex`, `hal`, `max` | cluster nodes (`fmb*`, `fmg*`) |
|---|---|---|---|
| arch, OS | aarch64, Ubuntu 24.04 | x86_64, AlmaLinux 9.9 | x86_64, AlmaLinux 9.9 |
| GPU | NVIDIA GB10 (cap. 12.1), driver 580 | hex, hal: 2x T4; max: P6000 | gpu: GTX 1080 Ti / RTX 2080 Ti; agpu: RTX 4090/5090; ml: A100 |
| root | no | no | no |
| unprivileged user namespaces | **blocked** (AppArmor) | **allowed** | **allowed** |
| bwrap / apptainer / podman | bwrap blocked; none usable | installed | installed |
| `/nix` | absent, or an empty root-owned dir | absent | absent |
| local disk | `/ssd`: `1777`, 3.4 TB, persistent | `/ssd`: `1777`, 1.8 TB (hex) | `/ssd/<user>-<jobid>` per job (`SLURM_TMPDIR`), removed after the job |
| Nix method | **proot-termux** | nix-user-chroot | **nix-user-chroot in a job** |
| network | 10 GbE (lgspark1 negotiates only 5) | hex, hal: 100 GbE; max: 10 GbE | 25 GbE |

(EXP-20261202-jvnbcp, EXP-20261202-pfp5z8, EXP-20261202-sq8s2g.) lgspark2 has been down since
November. Compute nodes accept ssh only while one of your jobs runs there.

Network (EXP-20261202-sq8s2g): inside the lab every machine reaches a spark at the spark's line
rate (9.2-9.4 Gbit/s, also from cluster nodes), and a spark may serve an unprivileged port to
all of them. Downloads from the public caches are a lottery, not tied to a host: in one hour
cache.nixos.org gave 84-309 MB/s on some hosts and 1.4-2 MB/s on others, cache.nixos-cuda.org
55-75 MB/s or 0.2-0.3 MB/s; one host was fast from one cache and crawling from the other. Ceph gives 30-50 MB/s
per single stream; `/flash` about 1 GB/s (EXP-20261204-eh53pk). Fair use: at most 8 cores on hex and hal, 24 on max; nothing in the
Scientific Computing policy forbids a user process that listens on a port.

## Reaching them from rogue

- rogue reaches the lab through **bbaum-pc-5**, a Windows machine (not managed by neusis) that
  advertises one `/32` per host as Tailscale subnet routes on the runxi tailnet. Names resolve
  through Tailscale's split DNS (both lab resolvers are routed).
- ssh aliases are in rogue's hand-written `~/.ssh/config`: `lgspark1`, `lgspark4`, `lgspark5`,
  `hex`, `hal`, `max` (user `kumar`, agent forwarded). Accept a new host key with
  `-o StrictHostKeyChecking=accept-new` and report its fingerprint.
- **Adding a host** takes two steps, and nothing else:
  1. on bbaum-pc-5: `powershell -ExecutionPolicy Bypass -File "$HOME\tailscale\ts-routes.ps1" -Add <host>`
     (pings first; only adds or removes; `-DryRun` to preview);
  2. on rogue: `neusis ts routes runxi bbaum-pc-5` (dry run), then `--apply`, which writes exactly
     the advertised routes into the policy's marked block and enables them. There are no
     autoApprovers: a route is live only after this.

## Storage

From Scientific Computing's pages (<https://www.mrc-lmb.cam.ac.uk/scicomp/>, read 2026-12-21):
data storage, storage best practices, home quota, Istore, the cluster, ssh/x2go, SSH tunnels,
Globus, anonymous FTP, Pipods and hard-drive servers. Where each area is mounted was checked on
lgspark1/3/4/5 and hex the same day. **No person-identifiable data anywhere on their systems
(GDPR)**; personal or sensitive data stays off the network storage entirely. Usage and quotas
are on the user dashboard (`bb8`'s userdash, LMB login).

### Which tier for what

| tier | areas | for |
|---|---|---|
| local, per machine | `/ssd` | a spark's Nix store and state; a job's scratch on a node |
| hot, shared | `/flash`, Ceph, `/scratch` | data being worked on now: many small files on `/flash`, large data (>5 TB) on `/cephfs2`, cluster job input on `/scratch` while the job runs |
| nearline | teraraid, Istore | pre-publication data (teraraid); small (~100 GB) data reached from desktops (Istore) |
| offline | hard drives from stores, tape | anything not in active use (>6 TB): two copies, one kept off-site. Tape has not been used since 2020 |

Ceph is explicitly **not an archive**: data not being worked on goes to drives and comes back
when it is needed again.

### The areas

| path | what | limits and lifetime | use it for |
|---|---|---|---|
| `$HOME` (`/lmb/home/<user>`) | NFS (ZFS underneath), the **same home on every Linux machine** (sparks, hex/hal/max, the cluster; aarch64 and x86_64) | **100 GB hard quota**: at 100% writes fail and data can be lost. Daily warning emails from 95%. `/public/com/zquota` shows usage (a few minutes behind). Don't process data in it with more than 4–6 cores | source, config; **never** a Nix store or `~/.cache/nix` |
| `/ssd` | local NVMe | a spark: persistent, 3.4 TB, `1777`. hex: 1.8 TB. A cluster node: `/ssd/<user>-<jobid>` (`$SLURM_TMPDIR`, also `TMPDIR`), deleted when the job ends; 1–7 TB by node type | the Nix store and per-spark state on a spark; per-job scratch on a node |
| `/cephfs/<user>`, `/cephfs2/<user>` | Ceph, three clusters, shared | **20 TB and 10M files** across both, either over quota gives "No space". Slow with many small files and with >100k files in one directory. `/cephfs` is "very full": put new data on `/cephfs2`. `/public/com/cdu [-q] <dir>` for usage, not `du`. Nightly backups kept 30 days, per the page under `/cephfs-backup` and `/cephfs2-backup`, but neither exists on hex (2026-12-21); see below | large data being worked on, cluster job output; tools and flakes jobs read (`/cephfs/kumar/nix-tools`) |
| `/ceph.groups/<leader>.grp/<user>` | a group's own Ceph filesystem, if it has one | its own quota. Ask unixadmin (Cc the group leader) for a directory. Using a group directory and a personal one at once counts as abuse. Group backups are under `/ceph.backup/<leader>.grp.backup` on hex | the same, for a group |
| `/flash` | SSD over NFS (38 TB per the page; the export shows 33 TB), for very many small files | **200 GB quota to start.** Nightly snapshots kept 30 days. A directory is made by Scientific Computing on request. `du` under-reports right after writes | the binary cache (`/net/flash/flash/kumar/nix-cache`, ADR-0027). Keep the prune (below) running so it stays under the quota |
| `/scratch/<user>` | Lustre, 1.1 PB, shared | **not backed up; files deleted after 90 days** (the cleaner runs daily and emails warnings weekly). Quota on the dashboard. `mkdir /scratch/$USER` on hex/hal/max | data a cluster job is processing, only while it is processing; copy results elsewhere and delete |
| `/teraraid`, `/teraraid2`–`4` | nearline NFS servers | **11 TB** default quota across them (more needs the head of division). **Not reachable from the cluster.** `mkdir /teraraid4/$USER`; `/teraraid4` was 97% full on 2026-12-21 | pre-publication data |
| `/istore/<user>` | IT's storage cluster (1.8–2 PB). Its `science-data-home` area is Scientific Computing's (SMB or NFS); `itsecure-home` is IT's desktop backup (SMB only) | **500 GB** on each area; up to 600 GB is allowed for a week, then writes are blocked. Only data important to the work, nothing that can be recreated. Copied nightly to a second cluster with snapshots kept a month: `/istore-backup`. The directory appears after the first SMB login, or from the userdash's Istore access page | small data reached from desktops |
| `/atg_import/<user>` | the gateway's import area | **deleted after 10 days** | data coming from outside, on its way somewhere else |
| `/ftp/pub/<user>` | the anonymous FTP area | anyone on the internet can read it; ask for a directory | publishing files |

### Where each area is mounted (checked 2026-12-21)

| area | sparks | hex (hal, max per the page) | cluster nodes (per the page) |
|---|---|---|---|
| home, `/cephfs*`, `/ceph.groups`, `/net/flash/flash/<user>`, `/public/com` | yes | yes | yes |
| `/scratch` | **lgspark1 only**; on lgspark3/4/5 it is an empty directory | yes | yes |
| teraraid, `/istore`, `/istore-backup`, `/atg_import`, `/ftp/pub` | **no** | yes | teraraid no; the others not stated |
| `diskmount` (mounts a docked drive) | no | yes | – |

So a spark reaches anything beyond home, Ceph and flash through hex: copy it to `/cephfs2` (or
`/flash`) on hex first. `/flash` is at `/net/flash/flash/<user>` (autofs) everywhere we looked,
not `/flash`. `/public/com/cephusage.sh`, which the page shows, exists on neither; `cdu -q`
prints the Ceph quota instead, but on the sparks it prints nothing: they lack `getfattr`, and
Ceph sets no per-directory quota for us. In ank's spark home, `quota` (`lmb-quota`) runs
`zquota -s` and `cdu` with getfattr from nixpkgs. Where personal Ceph backups now live is a
question for Scientific Computing.

### Getting data in and out

**From outside the lab**, everything goes through the gateway `atg.mrc-lmb.cam.ac.uk` (the pages
also write `atg.mrclmb.ac.uk`). It has its own account, requested with a form sent from the LMB
email address, with a password sent by SMS and 2FA (TOTP; three one-time codes for the first
login, `/usr/bin/2fa` on atg makes a new key). Its home has a small quota: data goes in
`/atg_import/$USER` there, which hex/hal/max see.
- **Globus**, for anything large: the lab's endpoint is the "MRC LMB Globus Collection" (and
  "... Collection 2", owned by `unix@globusid.org`; the grey `unix#MRC_LMB` is deprecated).
  Sign in to Globus with ORCID or Google, then link the LMB identity through the lab's OIDC
  server, `globus2.mrc-lmb.cam.ac.uk` or `globus3.mrc-lmb.cam.ac.uk`: the only web page where
  the LMB password may be typed. It reads and writes **only `/atg_import`**, the other side
  needs its own Globus endpoint, and it sustains about 160 MB/s from Diamond.
- **rsync or scp** for small sets: to `<user>@atg.mrc-lmb.cam.ac.uk:/atg_import/<user>`, then
  `cp` from `/atg_import/<user>` on hex and delete the copy on atg.
- **ssh to an inside machine:** `ssh -J <user>@atg.mrc-lmb.cam.ac.uk <user>@hex` (atg
  password, code, then the LMB password). VS Code's server must not live in atg's home. On
  rogue, `ssh hex-atg` (`hal-atg`, `max-atg`) does this when bbaum-pc-5's routes are down,
  from ank's home (`~/.ssh/config.d/lmb-atg`, included by the hand-written config); one
  login is shared for ten minutes. atg offers no key login, only password and code.
- **sshfs** of anything hex sees: forward a local port to hex's ssh through atg, then sshfs to
  that port (`-o defer_permissions` with Unix groups).
- The web proxy (`http-proxy.mrc-lmb.cam.ac.uk:7999`, LMB login) reaches intranet pages such as
  the userdash from outside.

**Out to others:** anonymous FTP at `ftp.mrc-lmb.cam.ac.uk` serves `/pub` to anyone (copy in
through `/ftp/pub` on hex/hal/max); IT's Nextcloud when access must be controlled; Globus out of
`/atg_import`. Checked 2026-12-21 from ghost001: anonymous listing works (93 directories under
`/pub`), a 2.4 MB file downloaded at about 1.4 MB/s, and an anonymous upload is refused (553).
From rogue on the network it was on, port 21 did not answer at all. kumar has no
`/ftp/pub/kumar` yet, and `/ftp/pub` is root's: the directory has to be requested.

**Inside the lab, from a personal machine:** SMB with the LMB login, for the Ceph share (one's
own directory and the top level), Istore (`science-data-home`, `itsecure-home`, and
`science-data-browse` for others' shared data; snapshots on the backup cluster's
`science-home-backup`), teraraid and home (through the NFS server's SMB) and `/scratch`
(through Ceph's CIFS gateway). NFS only on machines Scientific Computing installs. On a
personal Linux machine, `mount -t cifs ... -o username=<user>,uid=...,gid=...`.

On rogue the Ceph share is mounted at `/Volumes/lmb/cephfs` on demand, with `neusis smb lmb-cephfs mount`
(and `neusis smb lmb-cephfs umount` when done; on curiosity it is automounted at `/mnt/lmb/cephfs`), by
the `smb-mount` neusis module, the password from the `mailMrclmb` agenix secret. `/cephfs2` is
mounted the same way at `/Volumes/lmb/cephfs2` (`neusis smb lmb-cephfs2 mount`); either Ceph gateway
serves either filesystem. teraraid3 is mounted the same way at `/Volumes/lmb/teraraid`
(`neusis smb lmb-teraraid mount`), through the NFS server's SMB, and Istore's `science-data-home` (one's
own folder) at `/Volumes/lmb/istore` (`neusis smb lmb-istore mount`). Istore's name rotates over three
nodes; each has its own `/32` through bbaum-pc-5 (EXP-20261221-dh6e6d). `globus` (globus-cli) is in ank's rogue home.

**To drives (archive):** 8+ TB drives from stores, in the USB docks on the terminal-room
machines (mounted at `/run/media/$USER/<label>`), on a Pipod (a Raspberry Pi copy station
reached by RDP, ssh or a web file manager; it reads home, Ceph, Lustre scratch and flash), or on
a headless drive server from Scientific Computing. Without a desktop session, `diskmount -l
<label>` mounts a drive at `/mnt/em_data_<label>` and `-u` unmounts it. Run long copies under
tmux or screen with `rsync -av --log-file=...`. Ceph and other areas may compress, so data can
need more room on a drive than `du` shows (`/lmb/home/toby/bin/lsdu <dir>` tells).

**When leaving:** the account locks (two days to six weeks after the last day, by length of
stay), and anything still owned on teraraid, `/ftp`, `/www`, the Istore or home may be removed:
copy it out or hand it over first.

## Nix on a spark: proot-termux

User namespaces are blocked, so the only way to a real `/nix/store` (and so to the binary
caches) is ptrace: **the termux fork of proot**. Upstream proot 5.4.0 and 5.5.0 report
executables as not executable (`test -x` false), which breaks `makeWrapper`, Python envs and
`configure`; `PROOT_NO_SECCOMP` does not help; nix-portable ships that upstream proot.
(EXP-20261202-jvnbjz, EXP-20261202-p70j2j.)

Binaries are at `/ssd/kumar/proot-exp/bin/termux/bin/proot` and `/ssd/kumar/proot-exp/bin/nix`
(static nix 2.35.6) on lgspark1, 4 and 5; how they are built is in
`notes/runs/RUN-20261202-jxehjd/bins/flake.nix`.

Source **`docs/lmb/spark-nix.sh`** (copy it to the spark, or read it from Ceph at
`/cephfs/kumar/nix-tools/templates/spark-nix.sh`) and use `nix` as usual; it sets the store,
the lab cache on `/flash` and the public caches as substituters, and `push_closure` (see "Sharing builds").
Tested in EXP-20261203-07bzhm.

```bash
. /cephfs/kumar/nix-tools/templates/spark-nix.sh
nix develop path:./my-flake -c python …
p some-command        # anything else that needs /nix in view
```

- **`store = local` and existing `$R/store`, `$R/var/nix` are mandatory.** Without them nix 2.35
  sees no writable `/nix` and silently falls back to a chroot store in `~/.local/share/nix/root`,
  i.e. on NFS, and fills it (987 MB before it failed, once).
- Keep `XDG_CACHE_HOME` per store: the fetcher cache records store paths without the store
  dir, so one cache shared by two store layouts breaks the other (report §4).
- `sandbox = false`: there is no sandbox without user namespaces.
- Cost: dev shells and home-manager evaluate and build at normal speed on local disk (a
  home-manager generation in 20 s, `hello` from source in 28 s, identical on lgspark1, 4 and 5);
  the same flake gives the same store paths on every spark. ptrace taxes process starts, not
  compiling: a configure-heavy build takes 2.3x as long as natively, a `make -j20` 1.4x
  (EXP-20261202-paxkzz).
- Builds run without a sandbox, so they are not bit-identical to Hydra's: `nix build --rebuild`
  of a cached path can fail with "may not be deterministic" although the build succeeded.
- **CUDA**: add `cache.nixos-cuda.org` (key `cache.nixos-cuda.org:74DUi4Ye579gUqzH4ziL9IyiJBlDpMRn9MBN8oNan9M=`;
  the old cuda-maintainers cachix answers 401) and bind only the driver's libraries:
  link `/usr/lib/aarch64-linux-gnu/lib{cuda,nvidia-*}.so*` into a directory and add
  `-b <dir>:/run/opengl-driver/lib` to proot. nixpkgs' default CUDA capabilities include 12.1
  (GB10). Tested (EXP-20261202-paxkzz): saxpy, and PyTorch 2.15 (CUDA 13.5, driver 580) at
  18.6 TFLOP/s on an 8192x8192 matmul; only two Python env wrappers were built. Downloads from
  the CUDA cache were erratic (2.5 GiB took two hours once, 5.8 GiB three minutes another time),
  so push a CUDA closure to the lab cache once it is on a spark. A template is
  `notes/runs/RUN-20261202-paxmsn/remote.sh` (but call deviceQuery at
  `<out>/1_Utilities/deviceQuery/deviceQuery`).

## ank's home on a spark: home-manager behind a swapped $HOME

The short version; everything else (design, operating table, incidents, open work) is in
[`spark-homes.md`](spark-homes.md). ADR-0028.

**Status:** in use on lgspark1, 4 and 5 since 2026-12-08, and on lgspark3 since 2026-12-14. The `~/.bashrc` line is in place, so
every interactive ssh login to a spark lands in that spark's own zsh.

- **What it is:** `ank@lgspark<N>`, home-only machines of the lab `lmb` (no system; user
  `kumar`, `/lmb/home/kumar`). The launcher `~/.neusis/hosts/<spark>/bin/launcher` enters proot
  with the spark's store on `/nix` and its own home `~/.neusis/hosts/<spark>/home` bound over
  `$HOME`.
- **Shared and per spark:** the real home's non-dot entries (`~/workspace`, …), `~/.ssh`,
  `~/.config/nix` and `~/.neusis` are bound back in and shared. Everything else in `~` is the
  spark's own, and so is a new top-level directory made inside.
- **Flake projects in `~/workspace`:** direnv keeps each project's layout on the spark's
  `/ssd`, so no spark loads another's cached dev shell.
- **What runs there:** the shell, the editor (kalam), neusis-cli and the agents. saarthi's node
  and shell holder run under dinit, a supervisor started by the launcher (no systemd in proot).
  Logs are in `/ssd/kumar/.neusis/log`; `neusis-services list` shows them.
- **Secrets:** gh, atuin, saarthi's node token and the leoank tailnet key. They are decrypted
  with the spark's own key `/ssd/kumar/.neusis/id_ed25519` and mounted by the launcher into
  `/ssd/kumar/.neusis/agenix`, not `/run/user`, which disappears with kumar's last session.
- **Cron:** kumar's crontab on each spark runs `launcher tick` every minute. It starts the
  services after a reboot, and follows `deploy/canary` like comin, switching only to heads an
  anklab signer signed. Its log is `/ssd/kumar/.neusis/log/tick.log`.

**Day to day:**
- `launcher help` lists the commands.
- Updates arrive by themselves within a minute of `deploy/canary` moving.
- `launcher switch` updates the home by hand (`path:<checkout>` for an unpushed tree; canary's
  next move replaces it) and pushes it to
  the lab cache, so the next spark on that commit fetches instead of compiling. The first push
  from a spark takes minutes; later ones take seconds.
- `neusis-cache-push .#default` (or `./result`, or a store path) pushes any build's closure to
  the lab cache, signed, from inside the home. Use it for anything another spark or a job
  should not rebuild.
- `launcher exit` drops to the login's plain bash outside the home; `exit` logs out.
- `touch ~/.neusis/hosts/<spark>/disable` stops logins on one spark from opening the home.
- Non-interactive ssh, scp, rsync and SLURM jobs are untouched, and so are hex and the cluster.

**First install on a spark** (once per spark; the launcher then rewrites itself at each switch):

```bash
. /cephfs/kumar/nix-tools/templates/spark-nix.sh
h=$(hostname -s)
l=$(nix build --no-link --print-out-paths "github:leoank/neusis#homeConfigurations.\"ank@$h\".config.neusis.proot-home.launcher")
install -D -m 0755 /ssd/kumar/proot-exp/store-termux${l#/nix} ~/.neusis/hosts/$h/bin/launcher
~/.neusis/hosts/$h/bin/launcher switch      # build and activate ank@<spark>
```

Then the line `[ -r ~/.neusis/bashrc ] && . ~/.neusis/bashrc` in the real `~/.bashrc` (once,
for all sparks; it is there). The spark also needs its user key and `proot-exp` first; see
"Adding a spark" in spark-homes.md.

## Nix in a SLURM job: nix-user-chroot

The cluster allows user namespaces, so `nix-user-chroot` binds a store to a real `/nix`: native
speed, binary caches, and **the build sandbox works**. (EXP-20261202-pfp5z8.)

- Submit from `hex`, `hal` or `max`; kumar's SLURM account (`lmb`) is set up.
- Tools on Ceph, readable by every node: `/cephfs/kumar/nix-tools/{nix,nix-user-chroot}`
  (x86_64 static; built by `notes/runs/RUN-20261202-pgkws3/bins/flake.nix`).
- The store lives in the job's own `$SLURM_TMPDIR` (`/ssd/<user>-<jobid>`): **every job starts with
  an empty store** (a Python dev shell's 2 GB arrive in under a minute).
- Static nix looks for CA certificates at Debian's path; on AlmaLinux set
  `NIX_SSL_CERT_FILE=/etc/pki/tls/certs/ca-bundle.crt`, or every download fails with
  "SSL peer certificate … was not OK".
- Set `sandbox-fallback = false`, so a build fails rather than silently running unsandboxed.
- nix-user-chroot prints one harmless error per start (it cannot bind `/ceph.backup`).
- Use `srun -n 1`: with only `-c`, a task per hyperthread may start and run the script twice.

The job template is **`docs/lmb/nix-job.sbatch`** (on Ceph at
`/cephfs/kumar/nix-tools/templates/nix-job.sbatch`): it enters a flake's dev shell, runs your
command, and pushes the shell's closure to the lab cache, so the next job on any node gets the
shell from there (124 of its paths in the test; three tiny env derivations are always built
locally, as nix never substitutes them). Tested in EXP-20261203-07bzhm:

```bash
FLAKE=path:/cephfs/$USER/my-project sbatch /cephfs/kumar/nix-tools/templates/nix-job.sbatch ./run-analysis
```

**GPU jobs** (EXP-20261202-psew1a): PyTorch 2.15 from the CUDA cache ran at 12.5 TFLOP/s on an
RTX 2080 Ti, near its peak. Ask for a GPU type whose capability nixpkgs' CUDA builds cover (7.5
and up: `--gres=gpu:rtx2080ti:1`, `-p agpu` for 4090/5090; **not** the GTX 1080 Ti nodes, 6.1).
Add the CUDA cache as above. Inside nix-user-chroot `/run` cannot be extended, so link the node's
`/usr/lib64/lib{cuda,nvidia-*}.so*` into `$SLURM_TMPDIR/driver` and
`export LD_LIBRARY_PATH=$SLURM_TMPDIR/driver` (it takes precedence over the
`/run/opengl-driver/lib` RUNPATH). CUDA 13.5 builds run on the nodes' driver 595 (CUDA 13.2).
cuda-samples 13 keeps its programs under `1_Utilities/…`, not `bin/` (`deviceQuery` is
`<out>/1_Utilities/deviceQuery/deviceQuery`). A template is
`notes/runs/RUN-20261202-psewse/gpu-job.sh`. Fair use: at most 8 GPUs and 2240 CPU cores per
user, 7-day wall clock; the `ml` partition (A100) is for machine learning only.

## Sharing builds between machines

One local store per machine, each with its own database and GC; builds travel between them as
files. **Do not share one store between machines** (on NFS, Ceph or `/flash`): Nix's GC on one
host cannot see what runs on another and deletes paths in use, and its SQLite database is not
safe across hosts (report §7). Two routes are tested (EXP-20261202-paxk6w); **the file cache
is the default** (chosen 2026-12-02), the ssh copy is for sending a result to one spark:

- **A signed file cache on `/flash`** (ADR-0025, moved from `/cephfs2` by ADR-0027 on 2026-12-04;
  EXP-20261202-rabxdn): `/net/flash/flash/kumar/nix-cache`. Fetching from it is 2.3-3.6x faster
  than from Ceph, which reads files another host has just written slowly (EXP-20261204-eh53pk);
  signing key `lmb-cache-1` in `~/.config/nix/lmb-cache-1.{sec,pub}`. It stays a plain file in the
  shared home so that sparks and jobs both push (Ank, 2026-12-07; ADR-0028 binds it into the
  sparks' swapped home). Both templates list it first among the substituters and define
  `push_closure <path>…`, which copies whole closures (a file cache refuses a path whose
  references it lacks) and touches their narinfos, marking them as used. Two machines may push
  at once. Inside a spark home, `neusis-cache-push` does the same, touching only the paths it was
  given (enough for the prune), and `launcher switch` pushes each home generation
  (EXP-20261209-ep4v62: a home is 6.4 GB in the cache; the first push from a spark takes
  minutes, later ones seconds).
  - Name the cache directory exactly. Where `/flash` is not mounted, nix only warns; but under a
    writable parent, a mistyped (or wiped) path silently becomes a new empty cache.
  - **Pruning**: `scripts/nix-file-cache-prune.py /net/flash/flash/kumar/nix-cache --older-than <days>`
    (dry run; `--apply` deletes; a copy is in `/cephfs/kumar/nix-tools/templates/`). kumar's
    crontab on lgspark5 runs it with `--older-than 30 --apply` on the 1st and 15th of each month
    (log: `/ssd/kumar/nix-cache-prune.log` on lgspark5). It prunes by
    *effective age*, the newest push among a path and everything in the cache that needs it, so
    shared base paths stay while anything recent uses them and the cache stays closed under
    references (EXP-20261202-szdwjv). Never delete a narinfo by hand: consumers then rebuild
    every cached path that refers to it, while the dry run still promises a fetch.
  - **Attic** was tried as the alternative (EXP-20261202-t0spmm): it runs on a spark without
    root (`/ssd/kumar/attic`; stopped, and its data deleted on 2026-12-03) and skips paths the public caches sign (116 of
    the PyTorch env's 117), but it replaces our signatures with its own key, serves a chunked
    NAR at about 20 MB/s per download, and needs a process kept alive. Not in use.
- **The sparks are rogue's aarch64-linux builders** (ADR-0032; EXP-20261209-ge7s2z,
  EXP-20261211-htkkp0): `ssh-ng://kumar@sandhi-lgspark<N>.leoank.internal` with the fleet key
  `/etc/nix/remote-build-key`, which root on rogue resolves through sandhi's TUN. Off-site the
  path is relayed by Tailscale's DERP at about 2.5 MB/s (EXP-20261211-jrh3xy). kumar's `authorized_keys` forces that key to
  `/ssd/kumar/.neusis/bin/nix-daemon-build` (`restrict,command=`), written by each spark's home,
  which runs `launcher daemon`: nix's daemon in proot, with the lab and public caches. hello
  from source takes 42 s. A client still fetches a build's inputs into its own store first.
- **`nix copy` over ssh into another spark's store**, whose nix runs inside proot:
  `nix copy --to "ssh-ng://<spark>?remote-program=<wrapper>" <path>`, the wrapper being
  `proot -b <store>:/nix nix daemon --stdio --force-trusted` with
  `experimental-features = … daemon-trust-override` and the spark key in its
  `trusted-public-keys`. Sign first (`nix store sign -r -k $KEY <path>`): the receiver refuses
  unsigned paths even from a trusted client.

A spark or a job pushing to this cache and another fetching from it is tested end to end
(aarch64 and x86_64 share one cache; EXP-20261202-rabxdn, EXP-20261203-07bzhm).

## Pitfalls seen on rogue

- rogue's PATH has GNU coreutils from nix ahead of macOS's: scripts that need BSD `stat -f`,
  `date -v` or `touch -t` must call `/usr/bin/stat`, `/bin/date`, `/usr/bin/touch`.
- Home-manager agenix secrets on darwin used to live in `$TMPDIR` (`/var/folders/…/T`), which
  macOS cleans of files unread for three days, so secrets vanished (EXP-20261202-kw4ca5). Fixed
  2026-12-04: `neusis.secrets` puts them in `~/.config/agenix`. The report to agenix
  upstream is still Ank's.
- Upstreams such as savannah and codeberg fail often (codeberg answered 503 during the first
  spark-home build; a retry worked); a store outside `/nix/store` that must build from
  source can take fixed-output sources from cache.nixos.org instead (their path depends only on
  store dir, name and hash; see EXP-20261202-k46pnt).
