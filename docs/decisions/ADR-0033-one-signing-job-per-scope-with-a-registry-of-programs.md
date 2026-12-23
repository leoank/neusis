# ADR-0033: darwin programs that keep a grant register in `neusis.signing.programs`, and one signing job per scope signs them all

Status: accepted (ank, 2026-12-23)
Date: 2026-12-16

## Context
[ADR-0022](ADR-0022-stable-darwin-code-signing-from-agenix-keys.md) runs a darwin program
that needs a privacy grant from a copy signed with a fixed identity, so the grant survives
rebuilds. It gave the step one helper, `mkSignScript`, but every module that used it wired
its own launchd job around it: `kanata-sign` and `comin-sign` (system daemons),
`saarthi-sign` and `deskflow-sign` (ank's agents). Each repeated the key and certificate
options, the copy's directory, the log, the job's plist and its own restart code, and two of
them had to relearn that a restart must be a reload (kanata, 2026-11-27).

The mechanism works: saarthi's node was re-signed four times on 2026-12-16 (0.28.1 to 0.28.4)
without macOS asking for Local Network again (ank, 2026-12-16; EXP-20261207-spatnj). sandhi,
which has the same grant, was never signed, and asked again on every sandhi change. kitty, an
app bundle, lost Developer Tools without anyone noticing: Gatekeeper then scanned every new
binary started from its shells and showed a "Verifying…" window for the large ones (about
13,000 scans and 133 windows on 2026-12-15/16, around each `cargo test` of saarthi).

Alternatives considered:
- **Keep a job per program, add `sandhi-sign`.** One more copy of the same wiring; the
  sixth program would copy it again.
- **One job per program, generated from a registry.** Shared code, but as many jobs (and
  logs) as programs, and nothing gained: the stamps already make a run that changes nothing
  free.
- **One job for both scopes.** The system key is root-only (kanata's Input Monitoring must not
  be signable by ank's processes, ADR-0022), and a home's agents are reloaded in ank's own
  launchd domain. Two scopes stay two jobs.

## Decision
- **A registry per scope**, `neusis.signing.programs.<name> = { identifier; program;
  restart; }`, with the key set once, `neusis.signing.{keyFile,certFile}`:
  - the system's, `agnosticModules/signing.nix` (`nixosModules`/`darwinModules.signing`):
    the options exist on NixOS too, so an agnostic module registers without asking the
    platform; only darwin has a job;
  - a home's, `homeModules/signing.nix`, with `enable` true on darwin when a key is set, so
    a module signs only where it can.
  Each module that registers a program imports the signing module itself; a `key` makes the
  repeated imports one.
- **One job per scope**: the daemon `org.neusis.sign` and the agent
  `org.nix-community.home.neusis-sign`. Its script runs `mkSignScript` for every program, each
  in a subshell; a program's copy is re-signed only when its store program changed, and only
  then are its own `restart` jobs reloaded (bootout and bootstrap from the plist, bounded).
  Logs: `/Library/Logs/neusis-sign.log`, `~/Library/Logs/neusis-sign.log`.
- **A registered program exposes** `path`, `<dir>/<identifier>/<name>`, the same as ADR-0022's
  copies, so moving a program onto the registry re-signs nothing and asks for no grant; and
  `launcher`, a `bin/<name>` that runs the copy (the store build before the first signing),
  for a module that runs a package rather than a path (saarthi's node, sandhi).
- **Moved onto it**: kanata and comin (system), saarthi's node and deskflow-core (ank's).
  Their `darwin.signing` options keep `enable` and `identifier`; `keyFile` and `certFile` move
  to `neusis.signing`. ank's key is set by his `secrets` bundle.
- **Added**: sandhi, as `dev.leoank.sandhi` (Local Network), its agent and ssh's
  `ProxyCommand` both through the launcher.
- **App bundles next.** kitty.app (Developer Tools, App Management) is a bundle with nested
  frameworks; signing one with rcodesign, and whether its grants survive, gets an experiment
  first (ADR-0022 deferred it too). The registry is where it will go.

## Consequences
- Signing a new program is one registration and running its `path` or `launcher`; the job,
  the log, the stamp and the reload come with it.
- One job per scope reruns whenever any registered program changes; programs whose stamps
  match are skipped without touching their jobs.
- A failure to sign one program does not stop the others (each runs in its own subshell and
  exits 0).
- On the first switch the old jobs (`kanata-sign`, `comin-sign`, `saarthi-sign`,
  `deskflow-sign`) are unloaded and the new ones load; the copies' stamps match, so nothing is
  re-signed or restarted. sandhi's agent runs the store build once, then its first signed
  copy, which needs Local Network granted once.
- Still unverified: that kanata's Input Monitoring survives a kanata rebuild (kanata has not
  changed since it was first signed on 2026-11-27), and that sandhi's grant survives a sandhi
  update (expected from saarthi's).
