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
  2. on rogue: `neusis-ts-routes runxi bbaum-pc-5` (dry run), then `--apply`, which writes exactly
     the advertised routes into the policy's marked block and enables them. There are no
     autoApprovers: a route is live only after this.

## Storage

From Scientific Computing's data-storage page
(<https://www.mrc-lmb.cam.ac.uk/scicomp/index.php?id=data-storage>, read 2026-12-09) and our
own checks. **No person-identifiable data anywhere on their systems (GDPR).** Usage and quotas
are on the user dashboard linked from that page; `/public/com/cephusage.sh` on hex/hal prints
the Ceph usage.

| path | what | use it for |
|---|---|---|
| `$HOME` (`/lmb/home/<user>`) | NFS, the **same home on every Linux machine** (sparks, hex/hal/max, the cluster; aarch64 and x86_64), 100 GB quota. Small data only, and don't process data in it with more than 4–6 cores | source, config; **never** a Nix store or `~/.cache/nix` |
| `/ssd` | local NVMe. On a spark persistent (3.4 TB, `1777`). On a cluster node per job, deleted when the job ends | the Nix store and per-spark state on a spark; per-job scratch on a node |
| `/cephfs/<user>`, `/cephfs2/<user>` | Ceph, shared. Quota **20 TB and 10M files** across both (a group directory has its own). Slow with many small files and with >100k files in one directory. `/cephfs` is "very full": put new data on `/cephfs2`. Nightly backups kept 30 days: `/cephfs-backup`, `/cephfs2-backup` on hex/hal/max, older ones under `.snap/`. Use `/public/com/cdu <dir>` for usage, not `du`. Using a group directory and a personal one at once counts as abuse | tools and flakes jobs read (`/cephfs/kumar/nix-tools`) |
| `/flash` | SSD over NFS (38 TB per the page; the export shows 33 TB), for workloads with very many small files. **Quota 200 GB to start.** Nightly snapshots kept 30 days. `/net/flash/flash/<user>` on the sparks, hex and cluster nodes (autofs). A directory is made by Scientific Computing on request. `du` under-reports right after writes | the binary cache (`/net/flash/flash/kumar/nix-cache`, ADR-0027; 714 MB on 2026-12-09). Keep the prune (below) running so it stays under the quota |
| `/scratch` | parallel FS, shared, **not backed up**. **Files deleted after 90 days** (a cleaner runs daily and emails warnings weekly). Quota on the dashboard. `mkdir /scratch/$USER` on hex/hal/max | data a cluster job is processing, only while it is processing; copy results elsewhere and delete |
| `/teraraid`, `/teraraid2`–`4` | nearline storage for pre-publication data, 11 TB default quota across them. **Not reachable from the cluster.** `mkdir /teraraid4/$USER` | larger data kept near the desktops, not job input |
| `/atg_import/<user>` | the lab's gateway for data from outside (Globus for large transfers, rsync for small). **Deleted after 10 days**; read it from hex or hal | bringing external data in, then move it |

Also on the page: Istore (IT's 2 PB archive cluster), bare hard drives from stores, and tape
(unused since 2020) for archiving.

On rogue the Ceph share is mounted at `/Volumes/lmb/cephfs` on demand, with `smb-lmb-cephfs mount`
(and `smb-lmb-cephfs umount` when done; on curiosity it is automounted at `/mnt/lmb/cephfs`), by
the `smb-mount` neusis module, the password from the `mailMrclmb` agenix secret.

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

**Status:** in use on lgspark1, 4 and 5 since 2026-12-08. The `~/.bashrc` line is in place, so
every interactive ssh login to a spark lands in that spark's own zsh.

- **What it is:** `ank@lgspark<N>`, home-only machines in the registry (no system; user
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
- **A spark as rogue's aarch64-linux builder** (EXP-20261209-ge7s2z, phase S7c): rogue's daemon
  builds on lgspark4 through `ssh-ng://kumar@<spark>` with the fleet key
  `/etc/nix/remote-build-key`. kumar's `authorized_keys` forces that key to
  `/ssd/kumar/.neusis/bin/nix-daemon-build` (`restrict,command=`), which is nix daemon in proot
  as below, with the lab and public caches. hello from source took 43 s. Tested with
  `--builders`; not in `/etc/nix/machines` yet (root can't resolve the sparks' names, and lab
  names stay out of neusis; the plan is a sandhi node on each spark, which names them across
  the mesh, then the registry entry). rogue still fetches a build's inputs into its own store first.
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
  2026-12-04: `homeModules/secrets` puts them in `~/.config/agenix`. The report to agenix
  upstream is still Ank's.
- Upstreams such as savannah and codeberg fail often (codeberg answered 503 during the first
  spark-home build; a retry worked); a store outside `/nix/store` that must build from
  source can take fixed-output sources from cache.nixos.org instead (their path depends only on
  store dir, name and hash; see EXP-20261202-k46pnt).
