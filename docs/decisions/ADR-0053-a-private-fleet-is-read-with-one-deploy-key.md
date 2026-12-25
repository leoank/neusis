# ADR-0053: What updates itself from a private repository reads it with one read-only ssh deploy key

Status: accepted (ank, 2026-12-25)
Date: 2026-12-24

## Context
A fleet's repository may be private, as rebelfleet will be (ADR-0038). Four things on a machine
read it: comin, a home that updates itself, that home's build (`nix build github:…/<rev>`), and the
switch check, which asked GitHub's compare API. A token can serve them all, but it is an account's,
it expires, and nix wants it in a place of its own (`access-tokens`) on every machine. comin takes
an ssh deploy key as well.

[[EXP-20261224-fmgs09]]: with nothing but such a key, a home built from a shallow fetch of the one
commit is the same derivation as from a full checkout, and the check decides rightly from a fetch of
the branch's commits, against GitHub as well. comin has run with such a key against a server in a VM
only (`vm-auto-update`).

## Decision
- A lab names the key's agenix source, `repo.deployKeyFile`, and the server's host keys,
  `repo.knownHosts` (GitHub's by default). What updates itself gets the key as the secret
  `fleetDeployKey`, and gives it to its own git calls only.
- A home builds from the commit it has fetched, public repository or not, so nix never reads the
  repository.
- The switch check fetches the branches' commits, without files, from any git server.

## Consequences
- One credential for each fleet, good for reading one repository, that does not expire. Whoever has
  root on one of its machines, or the account of a home that updates itself, has the key.
- The files are readable by more than those who have the key: nix copies the flake it evaluates to
  `/nix/store`, where every account of the machine can read it. So a home that builds itself on a
  shared server shows the fleet's files, though not its history, to everybody with an account there.
  Private keeps them from the public, not from them; what they must not read has to be encrypted, as
  the secrets are.
- Before the first switch that brings the key, the switch check cannot read the repository; it warns
  and lets the switch through.
- The repository's host has to be reachable over ssh.
- `launcher switch` without a flake builds the head of the followed branch when the repository is
  one nix cannot read by itself.
