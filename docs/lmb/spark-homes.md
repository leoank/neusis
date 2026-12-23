# ank's homes on the LMB sparks: how they were built, how they work, what is left

A reference for agents and humans who pick this work up. It covers how ank's neusis home came
to run on the DGX Sparks of the MRC LMB (`lgspark1`, `lgspark3`, `lgspark4`, `lgspark5`): what was tried,
what the design is and why, how to operate it, what went wrong on the way, and the open work.
For Nix on the lab's machines in general (proot, the binary cache, SLURM jobs) read
[`compute.md`](compute.md) first. This page assumes it.

**Status (2026-12-09):** installed and in use on lgspark1, 4 and 5 since 2026-12-08. Every
interactive ssh login to a spark lands in that spark's own home-manager zsh. `~/workspace` is in
the shared home, so every spark sees the same repositories. saarthi's node runs on lgspark1,
and on lgspark4 and 5 from 2026-12-09.
Decision: [ADR-0028](../decisions/ADR-0028-spark-homes-run-home-manager-behind-a-swapped-home-in-proot.md); the cron tick, [ADR-0030](../decisions/ADR-0030-spark-homes-kept-up-and-updated-by-a-cron-tick.md); the sparks as builders, [ADR-0032](../decisions/ADR-0032-the-sparks-are-the-aarch64-linux-builders-under-their-sandhi-names.md).
Phase: `notes/phases/PHS-20261202-jt9nf7-nix-on-lgspark1-without-root.md`. Session pages:
`AGS-20261207-heqxa4` and the logs `notes/log/2026/2026-12-0{7,8}.agent-claude.md`.

Ground rules that still hold (from Ank, recorded in the phase page and in compute.md):

- Never write internal addresses (IPs, the lab's internal DNS domain, NFS/SMB server names)
  into notes, logs or docs. `/net/flash/flash/kumar` is allowed. Filter `.lmb.internal` out of
  anything a spark prints before it lands in the repo.
- No nix-daemon on the sparks, nothing system-wide, and the binary cache stays personal.
- Secrets are agenix only. Agents never decrypt or print them; `agenix edit` and `agenix rekey`
  are Ank's.
- Rebuilds and switches of Ank's machines are his. On the sparks, the agent installs and
  switches with his go-ahead.
- Don't use curiosity as a build machine. Builds happen on the sparks themselves.
- LMB accounts lock out: never retry a failing password.

## The problem

The sparks are aarch64 Ubuntu boxes with **no root, no unprivileged user namespaces**
(AppArmor), and a **home directory on NFS shared with every other LMB machine**: the x86_64
submit hosts (hex, hal, max) and the cluster nodes. A home-manager home cannot live in that
home directly:

- its dotfiles would apply on x86_64 machines that cannot run them;
- each spark has its own Nix store on its local `/ssd`, so profile links and generations from
  one spark would point at paths another spark does not have.

So each spark needs its own home, and the shared home must look unchanged to every other
machine.

## The design

```
ssh lgspark4 ─▶ bash ─▶ ~/.bashrc ─▶ ~/.neusis/bashrc (stub; interactive only, sparks only)
                                      │ exec
                                      ▼
            ~/.neusis/hosts/lgspark4/bin/launcher (plain bash, outside proot)
                                      │ proot-termux with:
                                      │   /ssd/kumar/proot-exp/store-termux  ─bind─▶ /nix
                                      │   ~/.neusis/hosts/lgspark4/home      ─bind─▶ $HOME
                                      │   real ~/<non-dot entries>, ~/.ssh, ~/.config/nix,
                                      │   ~/.neusis                          ─bound back─▶ same path
                                      ▼
                 zsh -l from home-manager (~/.nix-profile/bin/zsh), inside proot
                 + agenix secrets in /ssd/kumar/.neusis/agenix (mounted by the launcher)
                 + dinit running the home's services, detached (if it has any)

  cron, every minute ── launcher tick ──▶ starts dinit if it is down (after a reboot);
                                         switches to deploy/canary's new head, if signed
```

### The swapped `$HOME`

The launcher binds `~/.neusis/hosts/<spark>/home` over `/lmb/home/kumar` inside proot.
home-manager and every program then write their dotfiles into the spark's own directory. Seen
from outside proot, that is a subdirectory of the shared home, and nothing else changes.

- **Bound back in:** the real home's top-level non-dot entries (`workspace`, `snap`, …), so
  work directories are shared; `~/.ssh`; `~/.config/nix` (the cache's signing key, so a spark
  pushes with the key the jobs use); and `~/.neusis`.
- **New top-level directories made inside the swap stay on that spark.** To share something,
  put it inside an existing real directory such as `~/workspace` (EXP-20261207-h8n9nd).
- **The username is unchanged** (`kumar`, `/lmb/home/kumar`). Only the contents of `$HOME`
  differ per spark.
- **Login cost:** about 0.17 s over plain bash; the full launcher round trip measured 0.59 s.
- **The stub** (`~/.neusis/bashrc`, written by activation, sourced from the real `~/.bashrc` by
  the line `[ -r ~/.neusis/bashrc ] && . ~/.neusis/bashrc`, which Ank added on 2026-12-08):
  - It acts only in an interactive shell, only on a host with a launcher, and only outside the
    launcher. `ssh spark cmd`, scp, rsync, SLURM jobs and hex are untouched.
  - `touch ~/.neusis/hosts/<spark>/disable` turns it off for one spark.
  - The stub runs the launcher as a child. When the zsh ends, the stub ends the login
    (`exit` logs out), unless `launcher exit` asked to drop to the login's plain bash, outside
    the home. The stub's marker for that is `~/.neusis/hosts/<spark>/exit.<pid>`.
  - If proot or nix is missing, the launcher falls back to plain bash with a one-line warning.

### The Nix environment inside

- **Binaries outside the store:** proot-termux is `/ssd/kumar/proot-exp/bin/termux/bin/proot`
  and static nix 2.35.6 is `/ssd/kumar/proot-exp/bin/nix`, on each spark. They were built by
  `notes/runs/RUN-20261202-jxehjd/bins/flake.nix` and **are not provisioned by neusis**.
- **The store:** `/ssd/kumar/proot-exp/store-termux`, bound to `/nix`. Same store paths as
  Hydra, so the public caches work.
- **nix.conf:** `NIX_CONFIG` is set by the launcher:
  - `store = local` and `sandbox = false`;
  - the lab cache `file:///net/flash/flash/kumar/nix-cache` first (ADR-0027), then the public
    caches (cache.nixos.org, cache.nixos-cuda.org);
  - the lab key from `~/.config/nix/lmb-cache-1.pub`.
- **Pushing to the lab cache** (`neusis.proot-home.cache`, EXP-20261209-ep4v62):
  - `launcher switch` pushes each new generation's closure there after activating it, signed
    with `lmb-cache-1`. The next spark on the same commit then fetches everything a spark built,
    saarthi and neusis's own packages included, instead of compiling it.
  - `neusis-cache-push <store path | ./result | flake output>…` does the same for anything
    else, for you or an agent, for example `neusis-cache-push .#default` in a project.
  - A failed push only warns; the switch is still done.
  - **Cost:** a home is about 6,700 paths, 18.7 GB of NAR, 6.4 GB in the cache, shared almost
    entirely between the sparks. Writing a whole home took 14 min, once. Later pushes take
    seconds plus the new paths; lgspark1's first push came within a 12 s switch. One push of an
    already-cached home took 7.5 min, probably reading narinfos another host had just written.
  - The first switch after updating to a launcher with the push step does not push (the old
    launcher runs it); the next one does.
  - Only the pushed paths' narinfos are touched. The prune on lgspark5 keeps everything a
    recently touched path depends on.
- **Legacy commands:** home-manager's `activate` looks for `nix-env`, `nix-build` and
  `nix-store` only beside the file `nix-env` resolves to. So `/ssd/kumar/.neusis/nixcmds/`
  holds a hard link to nix and symlinks named after the legacy commands (EXP-20261204-ez0kmz).
- **Activation never touches the real systemd.** Inside proot the user bus of the real user
  manager is still reachable, and stock activation would reload *its* units. The module forces
  `home.activation.reloadSystemd` to a no-op (EXP-20261204-fb3e1p). Activation outside the
  launcher refuses to run (a guard), because there `$HOME` is the shared home.

### Secrets

- **Bundles:** the sparks get only `secrets-base` (gh token, atuin key and session), plus
  saarthi's node token and the leoank tailnet key (for the node and for sandhi), and on
  lgspark1 also its client token. They
  don't get
  the full `secrets` bundle (Ank, 2026-12-07).
- **Per-spark keys:** each spark has its own user key `/ssd/kumar/.neusis/id_ed25519` (0600 in a
  0700 directory, on local disk, never on NFS), because the host keys are root-only. The public
  halves are `modules/secrets/ank/lgspark<N>UserKey.pub`, and the rekeyed files are under
  `modules/secrets/rekeyed/hm/ank-lgspark<N>/`.
- **Mounting:** there is no systemd in proot, so the launcher runs the agenix unit's
  `ExecStart` itself inside the swap. It does this at login or tick if the secrets are not
  mounted yet, and always after `launcher switch`.
- **Where they land:** `/ssd/kumar/.neusis/agenix` (`age.secretsDir`), on the spark's disk
  beside the key that decrypts them, so they add no exposure the key doesn't. Not agenix's
  default `$XDG_RUNTIME_DIR/agenix`: logind removes `/run/user/<uid>` when kumar's last
  session on the spark ends, and cron, which starts the services after a reboot, has no session
  at all (EXP-20261209-jygrnc). `/dev/shm` is no alternative, as `RemoveIPC` empties it at the
  same moment.
- **gh** logs in from the `ghauthToken` secret through a wrapper that sets `GH_TOKEN` from the
  file at each run: the `gh-token-login` bundle in `fleet/users/ank/secrets.nix`, shared with
  curiosity. git's https credential helper goes through gh.

### Projects on the shared home: direnv per spark

Repositories under a shared directory (`~/workspace`, in the real home since 2026-12-09; it was
first made inside lgspark1's home by mistake and moved with a rename) are seen by
every spark. Most are Nix flakes with direnv and nix-direnv. What each part does:

- **`.direnv/`** (nix-direnv's cached shell and its GC roots) would be the conflict.
  nix-direnv reuses a cached shell when `flake.nix`, `flake.lock` and `.envrc` are unchanged,
  without checking that its store paths exist. So a shell cached on one spark would be loaded
  on another whose store lacks those paths.
  - `neusis.proot-home.direnvLayoutDir` (default `<stateDir>/direnv`, so
    `/ssd/kumar/.neusis/direnv` on the sparks) gives each machine its own layouts on local
    disk: one directory per project, `<name>-<sha1 of its path>`. No `.direnv/` is made in the
    project.
  - The GC roots then stay in the spark's own store. Checked live on lgspark1 (2026-12-09): a
    flake dev shell loaded, and the project held only `.envrc`, `flake.nix` and `flake.lock`.
  - A `.direnv/` left in a project from before is unused; delete it.
- **`flake.lock`** shared between sparks is what you want: the same inputs everywhere (the
  same flake gives the same store paths on every spark; EXP-20261202-p70j2j).
- **`result` links** from `nix build` in a shared project point into the building spark's
  store only. Use `nix build --no-link` or `-o` somewhere local, or don't rely on them across
  sparks.
- Each spark's evaluation cache (`~/.cache/nix`) is already its own, being in the spark's home.

### Daemons: dinit in place of systemd

`systemd --user` does not start by hand on a spark, even outside proot (EXP-20261207-k9yf4e).
That experiment also showed that a process started detached with `setsid` survives logout. The
logind session stays `closing`, which keeps the real user manager up, so `/run/user/<uid>` and
the mounted secrets stay too. dinit (3 MB) was picked over process-compose (48 MB).

- **Choosing services:** `neusis.proot-home.services = [ "<name>" … ]` picks systemd user
  services the home already defines. `modules/homeModules/_proot-home/dinit.nix` translates
  them into dinit services.
- **What translates:** `ExecStart`, `ExecStartPre`, `Environment`, `EnvironmentFile`,
  `WorkingDirectory`, `Type` (simple/exec → process, oneshot → scripted), `RemainAfterExit`,
  `Restart` (no/always/on-failure), `RestartSec`.
- **Dependencies and specifiers:** `Requires`/`Wants`/`After` between translated services;
  `%h`, `%u`, `%%`, and `%t` in commands. `${VAR}` in a command is filled in at start from the
  environment, inside quotes too, as systemd does. That matters because agenix paths are
  literally `${XDG_RUNTIME_DIR}/agenix/<name>`, often inside a quoted `bash -c`.
- **What fails evaluation:** anything that does not translate faithfully, with the reason.
  That covers socket activation, timers, `Type=notify`/`forking`, other specifiers and command
  prefixes. Nothing is dropped silently. Targets and `agenix.service` (the launcher does it)
  are dropped deliberately.
- **When dinit starts:** the launcher starts it detached inside the swap at login, or at a
  cron tick, if it isn't running. After a switch it restarts dinit if the services changed, or
  their secrets did (agenix's mount script, whose store path changes with any secret), and
  stops it when none are left. State is in `/ssd/kumar/.neusis/` (`dinit.sock`, `dinit.pid`,
  `dinit.dir`, `log/`).
- **`launcher`** (the launcher, which lives outside the store) and **`neusis-services`**
  (dinitctl on that socket) are on PATH inside: `neusis-services list`,
  `neusis-services restart <name>`.
- atuin's daemon is socket-activated, so it is off on the sparks; atuin writes its history
  itself.

### Cron: after a reboot, and updates like comin

There is no linger and no root, so nothing of kumar's starts at boot except kumar's crontab,
which is per machine (no `cron.allow`/`cron.deny` on the sparks). Cron jobs run outside any
login session, with the NFS home readable (`sec=sys`); `launcher` needs only `USER`, which it
sets (EXP-20261209-jygrnc).

- **The line:** `neusis.proot-home.tick.schedule = "* * * * *"`. The launcher writes it into the
  spark's crontab, marked `# neusis-tick`, at the next login, switch or `launcher services`,
  and leaves the rest of the crontab alone. Null removes it.
- **`launcher tick`** (under `flock`, so ticks never overlap):
  1. with `autoUpdate.branch` (`deploy/canary` on the sparks, rogue's group): `neusis-follow`
     (ADR-0031), run inside the swap, `git ls-remote`s for the head (and `autoUpdate.testingBranch`'s,
     null on the sparks). A new head's commits are fetched into `/ssd/kumar/.neusis/follow.git`
     and checked with `git verify-commit` against the anklab signers
     (`registry/signers/anklab.nix`), as comin does. Signed, the tick runs
     `launcher switch github:leoank/neusis/<rev>`; not signed, it logs that and never tries that
     head again. A failed switch is tried again after an hour.
  2. remounts missing secrets and starts dinit if it is down, or restarts it if the services
     or secrets changed (a switch from inside the home left them for this).
- **State:** `update.seen` (the last head handled), `tick.lock`, `log/tick.log` (quiet when
  there is nothing to do; trimmed at 1 MB).
- **A manual switch** (`launcher switch path:…` to try a tree) stays until canary moves; then
  the tick switches to canary.
- **Updating a spark onto this the first time** takes one switch run by hand: the launcher
  that writes the cron line comes with the switch.

### saarthi on the sparks

- **What runs:** `saarthi-node` and `saarthi-shells` under dinit, on every spark (the host
  bundle in `fleet/users/ank/hosts/lgspark.nix` imports the saarthi bundles).
- **Reaching the hub:** the node joins Ank's leoank tailnet in userspace as
  `saarthi-lgspark<N>`, which works from the lab network, and reaches the hub on ghost001 as
  `saarthi-hub`.
- **Tokens:** a node token per spark, `saarthiLgspark<N>NodeToken.age`, minted on the hub's
  admin page, so the hub's own config does not list them. The file holds **only the token**
  (`sn_…`), not the hub's `<name> <token>` line (see "What went wrong").
- **`saarthi ctl`:** it names `ghost001`, which a spark can't reach without the tailnet, so
  only lgspark1 has it configured (`withCtl`, which sets `ank.host.saarthiCtl`). lgspark1 has
  a client token from before, `saarthiLgspark1ClientToken.age`, at a fixed path,
  `~/.config/saarthi/client-token`, because ctl reads the path as written and expands only
  `~`. lgspark4 and lgspark5 have no client token and no ctl config, and ctl is not planned
  for the sparks.
- **Claude's credentials:** no Claude login on the sparks. Their Claude token comes through
  the hub. Until it does, the node's usage poll warns every five minutes that
  `~/.claude/.credentials.json` is missing.

### sandhi on the sparks

- **What runs:** `sandhi up` under dinit on every spark, as `sandhi-lgspark<N>` on leoank
  (`fleet/users/ank/services/sandhi.nix`, sandhi EXP-20261210-re6vgt). It publishes the spark's
  sshd, so a leoank machine reaches it by name: `ssh kumar@sandhi-lgspark1.leoank` through
  `sandhi connect`, or `sandhi-lgspark1.tail73031.ts.net` with any client from a machine
  with sandhi's TUN (rogue, ghost001, curiosity).
- **What doesn't:** no TUN and no DNS routing on a spark (they need root), so from a spark
  only `sandhi connect` reaches leoank peers, and nothing writes `~/.ssh/config.d/sandhi`
  there: `~/.ssh` is the real one every LMB machine shares. For ssh out, pass
  `-o ProxyCommand='sandhi connect %h %p'`.
- **State and socket:** on the spark's own disk, `/ssd/kumar/.neusis/sandhi` (its node key)
  and `/ssd/kumar/.neusis/sandhi.sock`, not in the home on NFS. Log:
  `/ssd/kumar/.neusis/log/sandhi.log`.
- **Key:** anklab's leoank key, `sandhiLeoankTsAuthKey`, rekeyed to each spark's user key like
  the node's `saarthiNodeTailnetKey` (the same source, so the same rekeyed content).
- **Its DNS server** listens on `127.0.0.1:53053` though nothing routes to it; another user on
  the spark could ask it for leoank's peer names.

### The sparks as rogue's builders

The three sparks are rogue's builders for aarch64-linux, under their sandhi names (ADR-0032,
EXP-20261211-htkkp0); curiosity is no longer a builder, and ghost001 is the last resort.
- **The entry:** `ssh-ng://kumar@sandhi-lgspark<N>.leoank.internal`, the fleet key, 6 jobs,
  speedFactor 3, the spark's host key pinned, `clients = [ rogue ]`
  (`registry/builders/anklab.nix`). Root on rogue resolves the name through sandhi's TUN.
- **The spark's side:** kumar's `authorized_keys` (shared by every LMB machine, hand-written)
  forces the fleet key to `/ssd/kumar/.neusis/bin/nix-daemon-build`. The home writes that file
  (`neusis.proot-home.buildServer`); it runs `launcher daemon`, nix's daemon on stdio in the
  swap, trusting its clients, substituting from the lab cache first. Where the file is absent
  (hex, the cluster), the key runs nothing.
- **Not like the other builders:** no sandbox and ptrace's cost, so outputs are not
  bit-identical to Hydra's.
- **Throughput off the lab network:** rogue and the sparks never get a direct path: a
  firewall drops unsolicited inbound UDP on at least one side. Through Tailscale's shared
  London DERP it ran at about 2.5 MB/s, about 15 times below either side's own link
  (EXP-20261211-jrh3xy). A peer relay on ghost001 in leoank (`relay-ghost001`, UDP 40000,
  `fleet/fleet/leoank-peer-relay/leoank-peer-relay.nix`) carries it at about 7 MB/s (EXP-20261211-kdyfte),
  despite ghost001 being in the US. One nearer London, or a direct path, would do better.

## Operating it

| task | how |
|---|---|
| open a spark's home | `ssh lgspark<N>` (interactive), or `~/.neusis/hosts/<spark>/bin/launcher` |
| run one command inside | `~/.neusis/hosts/<spark>/bin/launcher -c '<cmd>'` |
| update a spark | inside the home: `launcher switch` (builds `github:leoank/neusis`, so push first) or `launcher switch path:<checkout on the spark>`. Outside it (plain bash) the same with the full path `~/.neusis/hosts/<spark>/bin/launcher` |
| the services after a switch from inside | the switch remounts the secrets but leaves dinit alone (started from inside, dinit would run under your login's proot, not detached). If the services or their secrets changed it says so; the next cron tick restarts them, within a minute. A switch from outside proot restarts them at once |
| updates | automatic: cron follows `deploy/canary` (signed heads only); what it did: `/ssd/kumar/.neusis/log/tick.log` |
| after a reboot | nothing to do: the next tick (within a minute) starts the services |
| an unpushed tree | `git archive HEAD` → copy to the spark → untar into `/ssd/kumar/neusis-src` → `launcher switch path:/ssd/kumar/neusis-src` (how the 2026-12-08 installs were done) |
| what the launcher can do | `launcher help` |
| share a build with the other sparks (and jobs) | `neusis-cache-push .#default`, `neusis-cache-push ./result` or a store path; a switch pushes the home itself |
| services | `neusis-services list`, `neusis-services restart <name>`; logs in `/ssd/kumar/.neusis/log/` |
| after rotating a secret | commit and push the rekey; the switch (cron's, once canary has it, or yours) remounts it and restarts the services |
| leave the home for plain bash, staying logged in | `launcher exit` in the zsh the login opened (`exit` logs out instead) |
| plain bash from the start | `ssh -t lgspark<N> bash --norc -i`, or `ssh -t lgspark<N> 'NEUSIS_ENV=off exec bash -i'` (normal `~/.bashrc`) |
| turn the login hand-over off on one spark | `touch ~/.neusis/hosts/<spark>/disable` (works from inside too: `~/.neusis` is bound back) |
| first install on a spark | compute.md, "First install on a spark": build `…config.neusis.proot-home.launcher`, install it as `~/.neusis/hosts/<spark>/bin/launcher`, run `launcher switch` |

**saarthi on a new spark:** mint a node token for it on the hub's admin page and save it with
`agenix edit modules/secrets/ank/saarthiLgspark<N>NodeToken.age`, **only the token** (`sn_…`).
Then `agenix rekey`, commit, and `launcher switch` on the spark. The saarthi bundles come with
every spark's host bundle.

**Adding a spark** (say lgspark2, once it answers again):
1. Make sure `/ssd/kumar/proot-exp/{bin,store-termux}` exist there (compute.md).
2. Create its user key in `/ssd/kumar/.neusis` (0600 in 0700) and commit the `.pub` as
   `modules/secrets/ank/lgspark<N>UserKey.pub`.
3. Add its host key to `modules/machines/lgspark.nix`.
4. Add it to `sparks` in `fleet/users/ank/hosts/lgspark.nix` and to the list in `fleet/users/ank/ank.nix`.
5. Ank rekeys. Then do the first install.

## Where the code is

| file | what |
|---|---|
| `modules/homeModules/proot-home.nix` | the module: options, launcher and stub, guard, `reloadSystemd` no-op, dinit wiring, `neusis-services` |
| `modules/homeModules/_proot-home/launcher.sh` | the launcher (template; `@…@` filled by the module) |
| `modules/homeModules/_proot-home/bashrc.sh` | the `~/.bashrc` stub |
| `modules/homeModules/_proot-home/dinit.nix` | systemd user services → dinit services |
| `modules/lib/neusis-options.nix`, `modules/lib/neusisOS.nix` | the registry's `homes`: home-only machines, no system |
| `modules/machines/lgspark.nix` | the sparks in the anklab registry (aarch64-linux, host keys) |
| `fleet/users/ank/hosts/lgspark.nix` | `host-lgspark<N>`: kumar, keys, proot paths, nix.conf, services, saarthi |
| `fleet/users/ank/ank.nix` | which bundles the sparks get |
| `fleet/users/ank/secrets.nix` | `secrets-base`, `gh-token-login` |
| `modules/tests/homeModules/proot-home.test.nix`, `fleet/labs/lmb/homes.test.nix` | tests |

## How we got here

Everything was tried by experiment first (`notes/experiments/`). Most conclusions are still
drafts awaiting Ank's approval (see "Pending").

**The store (2026-12-02/03, phase items S0–S8):**

| experiment | finding |
|---|---|
| EXP-20261202-jvnbcp | No root, no userns (AppArmor), no setuid Apptainer, `/ssd` persistent at the same path on every spark. |
| EXP-20261202-jvnbjz | Only the **termux fork** of proot works: upstream 5.4/5.5 break `test -x`. |
| EXP-20261202-p70j2j | proot-termux behaves the same on lgspark1, 4 and 5; same store paths everywhere. |
| EXP-20261202-paxkzz | ptrace costs 2.3x on configure-heavy builds, 1.4x on compiling; CUDA works with the driver libraries bound in (PyTorch 18.6 TFLOP/s on the GB10). |
| EXP-20261202-k46pnt | curiosity as the sparks' Hydra: abandoned (Ank: the sparks build). |
| EXP-20261202-pfp5z8, -psew1a | The x86_64 cluster: nix-user-chroot inside SLURM jobs, GPUs included. |
| EXP-20261202-paxk6w, -rabxdn, -szdwjv, -t0spmm, EXP-20261203-07bzhm | Sharing builds. A signed file cache (ADR-0025) beats `nix copy` over ssh and Attic; it gets a prune script and job templates. |
| EXP-20261204-eh53pk | `/flash` beats Ceph for the cache, 2.3–3.6x faster fetches (ADR-0027). |

Scientific Computing (2026-12-03/04) declined user namespaces and will not run a nix-daemon,
so proot-termux stays. They provided `/net/flash/flash/kumar`.

**The shared home (2026-12-04..07, phase items H1–H6):**

| experiment | finding | consequence |
|---|---|---|
| EXP-20261204-evhv4d | A guarded `~/.bashrc` stub can hand interactive logins on sparks to a launcher, leaving hex and non-interactive shells alone (~3 ms). | The stub design. |
| EXP-20261204-ez0kmz | A home with every file redirected into per-host XDG directories works, but home-manager still links some files under `~` (the cache home's `.keep`), and its `activate` needs the legacy nix commands beside `nix-env`. | The redirect leaks; the nixcmds hard link. |
| EXP-20261204-fb3e1p | Layout B, a **swapped `$HOME`** in proot, runs a stock home with nothing in the real home. Per-file binds (layout A) leaked six files. A per-spark user key decrypts agenix. Activation inside proot reached the real user systemd. | ADR-0028: the swap; `reloadSystemd` a no-op; per-spark keys. |
| EXP-20261207-h8n9nd | Under the swap, new top-level directories stay per spark; only `~/.ssh` and `~/.config/nix` need binding back; a signed cache push works inside; 0.17 s per login. | The bind list. |
| EXP-20261207-k9yf4e | `systemd --user` won't start by hand; `setsid` daemons survive logout; dinit and process-compose both order and restart. | dinit, started by the launcher. |
| EXP-20261209-jygrnc | kumar's crontab runs the launcher outside any session; a tick restarts dinit with the secrets on `/ssd`; a switch to a GitHub rev works from cron once `USER` is set. | `launcher tick` every minute, secrets on `/ssd`, the signed canary follow. |
| EXP-20261209-ge7s2z, EXP-20261211-htkkp0 | A spark builds for rogue's daemon through the fleet key forced to its nix daemon in proot; under its sandhi name as fast as over the lab route; sandhi's path no slower. | The sparks as the aarch64-linux builders (ADR-0032). |

Ank's decisions on 2026-12-07:
- go with the swapped home;
- keep the cache's signing key as a plain file in the shared home, so jobs keep pushing;
- give the sparks only gh and atuin secrets;
- target lgspark1, 4 and 5;
- run the saarthi node there too.

**The implementation** (branch `neusis/spark-home`, merged 2026-12-08). Commits in order:

| commit | what |
|---|---|
| e6d9962 | the registry's `homes` (home-only machines) |
| 0ef5300 | `homeModules.proot-home` (launcher, stub, guard) |
| 40e157f | `ank@lgspark{1,4,5}`, `secrets-base`, per-spark keys |
| b764cf8 | the dinit translator and the launcher's services |
| 6cb3521 | state in `/ssd/kumar/.neusis`; atuin daemon off |
| 02f49d7 | `${VAR}` expansion in translated commands |
| 7315ccc | saarthi on lgspark1 |
| 4406c9d | Ank's rekey |
| 68a7440 | `gh-token-login` |
| a5b02d7, a77fc77 | lgspark1's saarthi tokens: rotated, then fixed to hold the bare tokens |

**The installs (2026-12-08):** lgspark4 first (no saarthi), then lgspark1 and 5. Each spark
built its own home in a few minutes; lgspark1's launcher took 15 minutes, mostly fetching.

## What went wrong, and the lessons

- **A literal `${XDG_RUNTIME_DIR}` in the node's token path.** systemd fills in `${VAR}` in
  `ExecStart` even inside quotes; bash does not. The first translator passed saarthi-node's
  quoted `bash -c` through unchanged, so the node would have read a literal
  `${XDG_RUNTIME_DIR}/…` path. It was caught by reading the generated command before
  installing. Now translated commands are expanded at start, with a test.
- **gh logged out after the first install**, although the token was mounted. The wrapper that
  logs gh in from the secret lived only in curiosity's host bundle. It was moved into the
  shared `gh-token-login` bundle; curiosity's derivation came out identical.
- **`unknown node token` from the hub**, twice. The first time Ank rotated the token. The cause
  was the files' format: they held the hub's token-list lines (`lgspark1 sn_…`), and the node
  sent the whole line. It was found by checking the file's shape (length, where `sn_` starts,
  the space) without printing it, against saarthi's source (`mint` = prefix + 43 characters).
  A token file holds the bare token.
- **A rotated secret is not picked up by a running service.** The switch remounted it, but the
  node kept the old token in memory. `neusis-services restart`. The systemd machines have the
  same gap.
- **The first lgspark4 build failed** because codeberg.org returned 503 for a neovim plugin.
  The retry worked. Public forges fail; the lab cache only helps once a spark has pushed.
- **Nothing was pushed to the lab cache.** On 2026-12-09 lgspark4 and lgspark5 both compiled
  saarthi's Rust dependencies from source at the same time, though lgspark1 had built the same
  path the day before: `launcher switch` never pushed, and the cache's newest entry was from
  2026-12-03. After pushing lgspark1's saarthi by hand, both switched in 5 s. Switches now push
  (EXP-20261209-ep4v62).
- **No `launcher` on PATH at first.** The launcher lived only at its full path, so `launcher
  switch` inside the home was "command not found" (Ank, 2026-12-08). The home now puts a
  `launcher` command on PATH. Run from inside, the launcher runs its commands directly (no
  second proot) and leaves dinit alone.
  - The first version ran a second proot inside the first. **proot under proot stops at the
    first fork** (both processes in a ptrace stop, 0% CPU), so `launcher switch` from inside
    hung for 16 minutes. A nested `-c echo` had passed, because it never forks; test nesting
    with something that forks.
  - The switch hands over to the new launcher (`exec … services`) after setting
    `NEUSIS_PROOT_HOME`. So a switch from outside first took itself to be inside and skipped
    the restart of changed services. It now clears the variable unless the switch began
    inside. The same day `launcher exit` was added. The stub had
  `exec`'d the launcher, so there was no bash to go back to; it now runs it as a child.
- **Agent-side traps:**
  - `$?` after `$(date)` inside an `echo` reports the date's status, not the command's (it
    printed "exit 0" for a failed switch).
  - The default shell's `sed` is GNU, so no `-i ''`.
  - `bash -ic` on a spark now execs the interactive zsh and waits; test a login by piping
    commands into `ssh -tt`.
  - `pgrep -f` matches the ssh command that runs it.
  - An ssh session whose client is killed stays active while its remote command runs, which
    spoiled the first logout test in k9yf4e.
  - `git apply --unidiff-zero` misplaced hunks when undoing nixfmt's reformatting of untouched
    code. Filter formatter changes per hunk and check the test count.
  - The `yajna run --script` stub left a stray `RUN-STUB` to move and fix by hand.
- **Leaks into the real home** during the experiments (layout A's six files, a stray `~/ssd`)
  were found by comparing the home's top level with birth times, then removed. The installs
  were checked the same way: the real home gained only `~/.neusis`.

## Pending

**For Ank:**
- [ ] Approve or revise the draft conclusions (`review: pending`). These are ez0kmz, fb3e1p,
  h8n9nd and k9yf4e (2026-12-04/07), plus the store-phase drafts listed under the phase's D1,
  and ADR-0025, 0027 and 0028.
- [ ] Phase items still open: N3 (lgspark1's 5 Gbit/s port, to Scientific Computing), D2b
  (agenix `$TMPDIR` report upstream), D3 (rogue's Ceph mount across a reboot, then H3), D6, D7
  (bbaum-pc-5's /24 routes).

**Open design work:**
- [ ] **An actual reboot** has not happened yet; the tick was tested against a stopped dinit.
  Check `log/tick.log` and the node after the first one.
- [ ] **The proot and nix binaries are hand-placed** on each spark's `/ssd`, not built or
  checked by neusis. A new spark needs them first.
- [x] **lgspark3** (online 2026-12-14) is installed like the others:
  - `proot-exp` binaries copied from lgspark4, with the same checksums;
  - its own user key, rekeyed secrets and saarthi node token;
  - in rogue's builders.

  Its tick has switched on its own since 2026-12-16, from `deploy/canary` since 2026-12-18
  (1daa86c on 2026-12-20). dinit, saarthi-node, saarthi-shells and sandhi run; checked
  2026-12-21.
- [ ] **lgspark2** has been down since November. Its management address still gives "No route
  to host", but it is cabled to lgspark4's fast port 1. It answered there over IPv6 link-local
  on 2026-12-14 and refused kumar's key, until NetworkManager dropped that port's addresses.
- [ ] **The direct fabric** (EXP-20261214-ed8n6r):
  - the cabling is lgspark2 — lgspark4 (port 1), lgspark4 (port 0) — lgspark3;
  - RDMA works as kumar with RoCE v1 GIDs (`-x 0`): 1.45 µs, and 109 Gb/s per function from
    lgspark3 to lgspark4;
  - **lgspark4 → lgspark3 is capped at 13.5 Gb/s** with no errors. Root is needed to find
    out why; it's for Scientific Computing, along with addresses on the ports.
- [x] **The sparks as builders, in use** (checked 2026-12-21): rogue's `/etc/nix/machines`
  lists lgspark1, 3, 4 and 5 and ghost001 for aarch64-linux. With `--max-jobs 0`:
  - six 45 s probe builds spread over all five machines and finished in 52 s, so they ran
    in parallel;
  - four `hello` builds with a nonce (no cache hit; inputs shipped from rogue) built one
    on each spark in 48 s, with none of the "Nix daemon disconnected" failures seen on
    2026-12-14.

  ADR-0032's status (proposed) is Ank's to change.
- [ ] **A faster path from off-site.** Measured so far:
  - the peer relay on ghost001 is kept;
  - an own derper didn't help one flow;
  - a direct path is CPU-bound in the spark's sandhi.

  What sets the rate on each path, and the next steps in order, are in
  ANA-20261214-jx094z.
- [ ] **Keep-awake** is refused by the spark's logind (no polkit rule). Harmless: a spark does
  not sleep.
