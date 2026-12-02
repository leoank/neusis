# Nix on the LMB machines: a guide for agents

How to run Nix-based projects on the MRC LMB scientific computing machines (the DGX Spark
`lgspark*` boxes and the SLURM cluster), without root, and the traps found on the way. Every
claim here was tested; the experiment that rests it is named in brackets (`notes/experiments/`,
phase PHS-20261202-jt9nf7). Status: **draft of 2026-12-02**; the shared cache is a signed file
cache on Ceph (see "Sharing builds between machines"), its recipe still being tested.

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

(EXP-20261202-jvnbcp, EXP-20261202-pfp5z8.) lgspark2 has been down since November. Compute
nodes accept ssh only while one of your jobs runs there.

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

| path | what | use it for |
|---|---|---|
| `$HOME` (`/lmb/home/<user>`) | NFS, the **same home on every machine** (aarch64 and x86_64), 100 GB quota | source, config; **never** a Nix store or `~/.cache/nix` |
| `/ssd` | local NVMe | the Nix store on a spark; per-job scratch on a node |
| `/cephfs/<user>`, `/cephfs2/<user>` | Ceph, shared, nightly backups; slow with many small files | tools and flakes jobs read (`/cephfs/kumar/nix-tools`), a binary cache (being tested) |
| `/scratch` | Lustre, shared; **files deleted after 90 days**; `mkdir /scratch/$USER` on hex/hal/max | job data only |
| `/flash` | SSD over NFS (38 TB), reached as `/net/<server>/flash`; a directory must be requested from unixadmin | pending: no directory for kumar yet |

On rogue the Ceph share is mounted at `/Volumes/lmb/cephfs` (on curiosity: `/mnt/lmb/cephfs`) by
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

```bash
E=/ssd/$USER/proot-exp R=$E/store-termux          # store directory, bound to /nix
mkdir -p "$R/store" "$R/var/nix" "$R/cache" "$R/etc"
export XDG_CACHE_HOME=$R/cache NIX_USER_CONF_FILES=$R/etc/nix.conf PROOT_TMP_DIR=$R
export NIX_CONFIG=$'experimental-features = nix-command flakes\nsandbox = false\nmax-jobs = auto\nstore = local'
p() { "$E/bin/termux/bin/proot" -b "$R:/nix" "$@"; }
p "$E/bin/nix" develop path:./my-flake -c python …
```

- **`store = local` and existing `$R/store`, `$R/var/nix` are mandatory.** Without them nix 2.35
  sees no writable `/nix` and silently falls back to a chroot store in `~/.local/share/nix/root`,
  i.e. on NFS, and fills it (987 MB before it failed, once).
- Keep `XDG_CACHE_HOME` per store: the fetcher cache records store paths without the store
  dir, so one cache shared by two store layouts breaks the other (report §4).
- `sandbox = false`: there is no sandbox without user namespaces.
- Cost: dev shells and home-manager evaluate and build at normal speed on local disk (a
  home-manager generation in 20 s, `hello` from source in 28 s, identical on lgspark1, 4 and 5);
  the same flake gives the same store paths on every spark.
- **CUDA**: add `cache.nixos-cuda.org` (key `cache.nixos-cuda.org:74DUi4Ye579gUqzH4ziL9IyiJBlDpMRn9MBN8oNan9M=`;
  the old cuda-maintainers cachix answers 401) and bind only the driver's libraries:
  link `/usr/lib/aarch64-linux-gnu/lib{cuda,nvidia-*}.so*` into a directory and add
  `-b <dir>:/run/opengl-driver/lib` to proot. nixpkgs' default CUDA capabilities include 12.1
  (GB10). (Results: EXP-20261202-paxkzz.)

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

```bash
#!/usr/bin/env bash
#SBATCH -p cpu -n 1 -c 8 --mem=16G -t 2:00:00 -J my-nix-job
set -euo pipefail
T=/cephfs/$USER/nix-tools S=$SLURM_TMPDIR/nix
mkdir -p "$S/.cache"
export XDG_CACHE_HOME=$S/.cache NIX_USER_CONF_FILES=$S/.nix.conf
export NIX_SSL_CERT_FILE=/etc/pki/tls/certs/ca-bundle.crt
export NIX_CONFIG=$'experimental-features = nix-command flakes\nsandbox = true\nsandbox-fallback = false\nmax-jobs = auto\nstore = local'
"$T/nix-user-chroot" "$S" "$T/nix" develop path:/cephfs/$USER/my-project -c ./run-analysis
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
safe across hosts (report §7). Two routes are tested (EXP-20261202-paxk6w); **the Ceph cache
is the default** (chosen 2026-12-02), the ssh copy is for sending a result to one spark:

- **A signed file cache on Ceph** (`/cephfs/kumar/nix-cache`): the building spark copies its
  result in, signed; every consumer lists it as a substituter and trusts the key. Plain
  `nix copy` pushes the whole closure, upstream paths included; how to push only the missing
  ones is being tested (EXP-20261202-rabxdn).
  ```bash
  nix copy --to "file:///cephfs/$USER/nix-cache?compression=zstd&secret-key=$KEY" <path>
  # consumers: substituters = file:///cephfs/$USER/nix-cache https://cache.nixos.org
  #            trusted-public-keys = cache.nixos.org-1:… <the spark key's public half>
  ```
- **`nix copy` over ssh into another spark's store**, whose nix runs inside proot:
  `nix copy --to "ssh-ng://<spark>?remote-program=<wrapper>" <path>`, the wrapper being
  `proot -b <store>:/nix nix daemon --stdio --force-trusted` with
  `experimental-features = … daemon-trust-override` and the spark key in its
  `trusted-public-keys`. Sign first (`nix store sign -r -k $KEY <path>`): the receiver refuses
  unsigned paths even from a trusted client.

Being tested (EXP-20261202-rabxdn): two writers at once, pruning, SLURM jobs pushing and
fetching, machines without the mount.

## Pitfalls seen on rogue

- rogue's PATH has GNU coreutils from nix ahead of macOS's: scripts that need BSD `stat -f`,
  `date -v` or `touch -t` must call `/usr/bin/stat`, `/bin/date`, `/usr/bin/touch`.
- Home-manager agenix secrets on darwin live in `$TMPDIR` (`/var/folders/…/T`), which macOS
  cleans of files unread for days: a secret can vanish (`launchctl kickstart
  gui/$(id -u)/org.nix-community.home.activate-agenix` brings it back; EXP-20261202-kw4ca5).
- Upstreams such as savannah fail often; a store outside `/nix/store` that must build from
  source can take fixed-output sources from cache.nixos.org instead (their path depends only on
  store dir, name and hash; see EXP-20261202-k46pnt).
