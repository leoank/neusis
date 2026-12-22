---
id: RUN-20261204-fbaavw
type: run
schema_version: 1
kind: compute               # bench | compute | assembly | calibration
project: PRJ-0001
experiment: EXP-20261204-fb3e1p
protocols: []
status: done              # planned | in_progress | done | aborted
created: 2026-12-04
author: agent:claude
script: notes/runs/RUN-20261204-fbaavw/run.sh
commit: 426678184d8283e46e661e91f1a7ca044fa2e00f
host: rogue
outputs:
  - path: notes/runs/RUN-20261204-fbaavw/results.txt
    sha256: 00aa353aa00f5e5965c93f1ba62c4534cc26eb1568157e67dffea572689535e0
  - path: notes/runs/RUN-20261204-fbaavw/out.txt
    sha256: aaeb50ecfedb38aab2b7948e9fd7c09c202a6e5e97e8f823af9e20c4601b4849
  - path: notes/runs/RUN-20261204-fbaavw/activate-B.log
    sha256: 6ead2028d59f498e696d497b9b3a272887fd48c171ba625a01b9b2df1728e88a
  - path: notes/runs/RUN-20261204-fbaavw/activate-A.log
    sha256: cda6fafb3a4f8b4c69177d8f1ff3e6f55f976ba8d3b7083c7ef397c1d0ed3be6
asks: layouts B and A with a stock home-manager home and an agenix dummy secret on lgspark4
found: 'attempt 2: B passed everything with nothing in the real home, A leaked six files into it, the per-spark key decrypted the secret in both; attempt 1 found that activation inside proot reaches the real user systemd'
---

## Notes
Ran 2026-12-07 from rogue (attempt 2; exit 0). Results in `results.txt`, the pty transcript in
`out.txt`, activation logs beside them (the internal domain removed from ssh's lines).
Attempt 1 gave no usable A, and showed a hazard that applies to any home activated inside proot:
- With `dotDir` set to the home itself, home-manager writes targets as `./.zshrc`. The
  top-level split then read `.`, so A bound `hosts/lgspark4/home/.` over `$HOME`, which made it
  a swapped home without back-binds. The split now strips a leading `./`.
- Activation reached the spark's real user systemd over the session bus. sd-switch reloaded it
  and tried to start `agenix.service` there, which failed with NoSuchUnit (activate rc 1). The
  lab home now makes `home.activation.reloadSystemd` a no-op; the launcher mounts agenix
  itself.

Attempt 2's layout A left `~/.zshrc`, `~/.zshenv`, `~/.nix-profile`, `~/.zcompdump`,
`~/.zsh_history` and `~/.nix-defexpr` in the real home. All were created at 14:57:35-37 UTC
in this run, and were removed by hand after checking that. Nothing changed under the real
`~/.local/state/nix`, `~/.config` or `~/.cache`. The cleanup removed the key, the test root,
`/ssd/kumar/bind-exp`, the decrypted secret and the direnv layouts.

## Reproduce
Run `script` from the repo root in the project's dev shell at `commit`; it must produce the
same outputs. Note here what it cannot control.

## Checklist
- [ ] 
