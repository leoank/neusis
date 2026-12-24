# ADR-0054: A fleet's CI runners belong to an account, registered by hand, and hold no key to the repository

Status: proposed
Date: 2026-12-24

## Context
A fleet's gates build systems of three platforms. Hosted macOS runners were short for a whole day
(2026-12-24: five attempts to build one Mac's system, one runner found), and the minutes of a private
repository are few. The machines that could do it are partly other people's: servers whose system a
lab administers, and boxes with no root and no systemd, where only a home is ours. nixpkgs'
`services.github-runners` needs the system, and a token that can register runners at every start.

[[EXP-20261224-g96vxj]]: GitHub's runner starts as an ordinary user on all of them, in proot too.

## Decision
- `neusis.runner` is a home capability: a systemd user service, a launchd agent, or a service of a
  proot home, one per job at a time.
- Registration is a step by hand, `neusis runner register`, with a token good for an hour that comes on
  stdin from whoever administers the repository. The machine keeps only the runner's own credentials.
- A job gets a home of its own beside the runner's state.

## Consequences
- A job can do what the account can. Runners are for a private repository whose every pusher may have
  that. Jobs that hold a secret of the repository (the bot's keys) stay on hosted runners, since on a
  shared machine its administrators could read them.
- A machine is registered again by hand when GitHub has forgotten it, after two weeks out of sight.
- GitHub stops giving jobs to a runner a month behind its release, so the fleet's nixpkgs has to move
  at least monthly, which the daily update does.
- A job for a machine that is asleep waits, for at most a day.
