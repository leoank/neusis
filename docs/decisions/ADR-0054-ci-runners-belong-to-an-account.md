# ADR-0054: A fleet's CI runners belong to an account, registered by hand, and hold no key to the repository

Status: accepted (ank, 2026-12-25)
Date: 2026-12-24

## Context
A fleet's gates build systems of three platforms. Hosted macOS runners were short for a whole day
(2026-12-24), and the minutes of a private repository are few. The machines that could do it are partly
other people's: servers whose system a lab administers, and boxes with no root and no systemd, where
only a home is ours. nixpkgs' `services.github-runners` needs the system, and a token that can register
runners at every start.

A runner is also a way onto the machine that no signature guards: whatever is pushed to the repository
runs there, while a machine deploys only what a signer signed.

[[EXP-20261224-g96vxj]]: GitHub's runner starts as an ordinary user on all of them, in proot too.

## Decision
- `neusis.runner` is a home capability: a systemd user service, a launchd agent, or a service of a
  proot home, one per job at a time.
- Registration is a step by hand, `neusis runner register`, with a token good for an hour that comes on
  stdin from whoever administers the repository. The machine keeps only the runner's own credentials.
- For the lab's repository a job runs only if one of the lab's signers signed its commit. The runner
  looks before the first step, by signers the machine has, and ends the job's process if not: a job
  whose hook only fails goes on to its steps with `if: always()`.
- A switch never ends a job. A runner whose version or settings changed starts again between jobs.

## Consequences
- A job can do what the account can, so whoever signs for the fleet can run anything there, as they can
  deploy anything. Jobs that hold a secret of the repository (the bot's keys) stay on hosted runners,
  since on a shared machine its administrators could read them.
- A step may fetch and run another commit than the one that was signed, as the gates of the bot's
  update do. What is signed is the workflow that says so. One that takes the commit from whoever starts
  it by hand, in an input called `ref`, is refused.
- A machine is registered again by hand when GitHub has forgotten it, after two weeks out of sight.
- GitHub gives no jobs to a runner more than 30 days behind its latest release. The fleet's nixpkgs has
  to have a newer one by then, or `neusis.runner.package` has to be set to one.
- A job for a machine that is asleep waits, for at most a day.
