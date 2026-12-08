# ADR-0028: Each spark runs a stock home-manager home behind a swapped $HOME in proot

Status: proposed (the choice is Ank's, 2026-12-07; this text awaits his review)
Date: 2026-12-07

## Context
The sparks (aarch64) share kumar's NFS home `/lmb/home/kumar` with hex, hal, max and the x86
cluster. Nix on a spark runs inside proot, with the spark's own store on `/ssd` bound to `/nix`
(`docs/lmb/compute.md`), so a home-manager home has to keep its files away from the other
machines and from the other sparks. Three layouts were tried on lgspark4 under a test root:
- **The XDG redirect** (EXP-20261204-ez0kmz): `xdg.*Home` points at `~/.neusis/hosts/<host>/`,
  zsh's `dotDir` moves, `~/.zshenv` is switched off, and an assertion rejects any `home.file`
  outside the host's directory. It works, but needs workarounds in the home. home-manager still
  linked the `/ssd` cache home's `.keep` under `~`. Files that no module declares (shell
  history, a tool that ignores XDG) go to the shared home.
- **Per-file binds** (EXP-20261204-fb3e1p, layout A): `~/.config`, `~/.local`, `~/.cache` and
  each top-level file bound to the spark's directory. It leaked:
  - proot skips a bind whose source does not exist yet, so the first activation wrote
    `~/.zshrc`, `~/.zshenv` and `~/.nix-profile` into the real home;
  - files no module declares (`.zsh_history`, `.zcompdump`, `.nix-defexpr`) went there too.
- **A swapped home** (EXP-20261204-fb3e1p, layout B): passed with nothing written to the real
  home. A stock home activated and its zsh logged in. The dummy agenix secret decrypted with a
  per-spark key. direnv worked in a project on NFS.

## Decision
- On a spark, the launcher binds `~/.neusis/hosts/<host>/home` over `$HOME` inside proot. It
  binds back the real home's non-dot entries, `~/.ssh` and `~/.neusis`.
- neusis' `ank@lgspark*` home is an ordinary home-manager home, made from Ank's bundle.
  home-manager runs unchanged inside the swap, except that `home.activation.reloadSystemd` is
  a no-op. Without that, activation inside proot reaches the spark's real user systemd over
  the session bus (EXP-20261204-fb3e1p, attempt 1).
- The launcher also does the following:
  - provides the legacy `nix-env`/`nix-build`/`nix-store` as symlinks to a hard link of the
    static nix. home-manager's `activate` looks for them only beside the resolved `nix-env`
    (EXP-20261204-ez0kmz);
  - runs the agenix unit's mount script at login, since there is no systemd inside proot;
  - binds back the shared files the home needs from the real home.
- **Secrets:** agenix home secrets are decrypted with a per-spark ed25519 user key, kept 0600
  in a 0700 directory on the spark's `/ssd` and registered in neusis. Ank runs `agenix rekey`.
  The sparks' host keys are root-only and cannot be used.
- **The cache signing key** `lmb-cache-1` stays a plain file in the shared home
  (`~/.config/nix/lmb-cache-1.{sec,pub}`), so that SLURM jobs keep pushing to the cache (Ank,
  2026-12-07). The launcher binds `~/.config/nix` back into the swap, so a spark pushes with
  the same key.

## Consequences
- neusis' home bundles need no per-module fixes for the sparks. Each spark keeps its own
  generations, profile, shell history and caches. hex and the cluster see the home unchanged.
- **Hidden dotfiles:** inside the swap, the real home's dot entries are hidden unless bound
  back. Each shared dotfile is a deliberate bind line in the launcher.
- **Only inside proot:** what runs on a spark outside the launcher's proot sees the real home
  and none of the spark's home.
- **New top-level directories stay on the spark** (EXP-20261207-h8n9nd). A directory made at
  the top of `~` inside the swap lands in that spark's home, so shared work goes inside an
  existing real directory. The launcher's login message says so.
- **Binds back:** besides the non-dot entries, `~/.ssh` and `~/.config/nix` are the only real
  dot entries the home needs. A signed push from inside the swap works.
- **Login cost:** the launcher into home-manager's zsh costs about 0.17 s per start
  (EXP-20261207-h8n9nd).
- **Implementation** (2026-12-07, branch `neusis/spark-home`):
  - **Registry and homes:** the registry's machines gain `homes` (home-only machines).
    `machines/lgspark.nix` lists lgspark1, 4 and 5, and `homeModules/proot-home.nix` holds
    the launcher and the stub. ank's `host-lgspark<N>` bundles set `kumar` and
    `/lmb/home/kumar`.
  - **What a spark gets:** terminal-life, kalam, neusis-cli and the agents. Of the home
    secrets, only gh and atuin (`secrets-base`; Ank, 2026-12-07).
  - **Daemons:** `neusis.proot-home.services` translates the chosen systemd user services
    into dinit services, which the launcher runs detached inside the swap (EXP-20261207-k9yf4e:
    `systemd --user` does not start by hand; detached processes survive logout; dinit 3 MB
    against process-compose's 48 MB).
  - **saarthi** (2026-12-08): the node and its shell holder run under dinit on the sparks
    with their own tokens (lgspark1 first), minted from the hub's admin page, so the hub's
    config is unchanged (Ank). The translator expands `${VAR}` as systemd does, since the
    node's token paths sit inside a quoted `bash -c`.
- Supersedes nothing. The redirect's assertion module from EXP-20261204-ez0kmz is not carried
  into neusis.
