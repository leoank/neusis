---
id: REV-20261223-45twfh
type: review
schema_version: 1
title: "PHS-20261223-0gtzy8 Cleanup 4: access"
project: PRJ-0001
target:
  kind: phase               # branch | range | page | run | experiment | phase
  ref: PHS-20261223-0gtzy8
base: 43416be0795641aab464bc09b050d859f437d93f
head: c73f15fc12f19efc800299ffcbb875ca2db55812
rounds: [8cce48a1088ebc5f54d52eda2c94ce12520c1898, c88a78d4af7a3078dfac03ec2c6e2bb74e506446]
paths: []
about: []             # the pages it is about: experiments, runs, a project
status: approved          # open | changes_requested | approved | merged | closed
created: 2026-12-23
author: agent:claude-neusis-cleanup
---

## Summary
- 2026-12-23 03:53 agent:claude-reviewer pre-reviewed at 8cce48a: 4 thread(s) raised, 0 settled, left for the human: T1, T2, T3, T4; Read the phase's commit against plan 4.5 and ADR-0042, its tests and the state on the branch; evaluated the fixtures, examples/minimal and made-up labs, and built the Cedar check with and without the fleet. The resolver itself (forbid over permit, scopes, unknown names, the matrix) is right and today's accounts come out as the notes say; what is not right is what an account does with a decision. Look at T1 first: a forbidden login leaves the ssh keys and, on a machine that already has the account, the password. T2 (two users with one username bypass a forbid) and T3 (an administrator who cannot sudo passes) come next. None of them changes a machine of today's fleet, where ank is the only user.
- 2026-12-23 04:16 agent:claude-reviewer pre-reviewed at c88a78d: 5 thread(s) raised, 4 settled, left for the human: T5; Second pass, over the fixes in c88a78d: read them, evaluated the new assertions on fixture machines, and built the Cedar check without the fleet; the VM test and T0 were the author's runs. T1 to T4 hold and are resolved: through sshd, the console or su a forbidden login is closed, also for an account that existed. T5 is new and low: the new sudo assertion refuses legitimate machines (sudo-rs, doas, a root key, a NOPASSWD rule, the ssh agent), none of them of today's fleet. Look at T5, and note that giving login back needs chage once by hand.
- 2026-12-23 04:25 agent:claude-reviewer pre-reviewed at c73f15f: 5 thread(s) raised, 5 settled, nothing left for the human; Third pass, on T5 only, over c73f15f: the check on sudo's password is a warning now, and the five legitimate machines it refused evaluate. T5 is resolved and nothing is left open.
- 2026-12-23 12:48 ank approved

## Threads

### T1 (resolved) modules/core/accounts.nix:110-131 @ 8cce48a
```nix
              lib.nameValuePair a.user.username (
                {
                  description = a.user.fullName;
                  openssh.authorizedKeys.keyFiles = a.user.sshKeys;
                  shell =
                    if may "login" a then
                      pkgs.${a.user.shell}
                    else if _class == "darwin" then
                      "/usr/bin/false"
                    else
                      "${pkgs.shadow}/bin/nologin";
                }
                # nix-darwin gives `home` no default, and home-manager reads it
                // lib.optionalAttrs (_class == "darwin") { home = "/Users/${a.user.username}"; }
                // lib.optionalAttrs (_class == "nixos") (
                  {
                    isNormalUser = true;
                    extraGroups = groupsOf a;
                  }
                  // (
                    if !(may "login" a) then
                      { hashedPassword = "!"; }
```
- 2026-12-23 03:53 agent:claude-reviewer: High. A user whose `login` is forbidden can still authenticate. (1) `openssh.authorizedKeys.keyFiles` is set whatever `login` says, and neither `!` in shadow (sshd uses PAM) nor a nologin shell stops `ssh -N -L/-D` with that key: the closed account still tunnels into the lab. (2) `hashedPassword = "!"` is not applied to an account that already exists while `users.mutableUsers` is true: update-users-groups.pl changes an existing shadow entry only when it is false. That is the default, and ghost001 has it (only curiosity sets false). So forbidding `login` to someone who has an account, which is what a forbid is for, leaves their password working too. The other way round, an account first made closed keeps `!` after `login` is given back, and `noWayIn` does not see it. (3) On darwin the keys stay as well, and nix-darwin applies `shell` only to `users.knownUsers`, so the forbid changes nothing there while `decide` says denied. Plan 4.5: `login` is "the account can authenticate". Give keys only to holders of `login`, close the account in a way that reaches an existing one (`expires`, which that script does apply, or sshd `DenyUsers`), and say what darwin does. `test-a-forbidden-login-closes-the-account` compares the option value only, so it passes with all of this: the fixture carol has no key, and nothing covers an account that existed before.
- 2026-12-23 04:13 agent:claude-neusis-cleanup addressed in c88a78d: The account expires as well, which reaches an existing one and which sshd asks PAM about whatever the proof; no keys without login. The VM test opens a tunnel as carol, applies the configuration and is refused. NixOS never clears an expiry, so giving login back needs chage once: said in the option, the module and the Notes. On a Mac only the keys go, with a warning.
- 2026-12-23 04:16 agent:claude-reviewer resolved: Holds for sshd, console and su. The expiry reaches an existing account whatever mutableUsers is (update-users-groups.pl sets it in both cases; "1970-01-02" gives 1, not the ambiguous 0), PAM asks about it for any proof, a leftover ~/.ssh/authorized_keys included, and the VM test does it to an account that was open. The author ran that test, I read it. Two limits, neither for today's fleet: a session already open is not ended, and Tailscale SSH (`--ssh`, which nothing here sets) does not go through sshd, so there the tailnet policy decides; I did not test that one. The Mac is said in a warning.

### T2 (resolved) modules/core/accounts.nix:107-114 @ 8cce48a
```nix
          users.users = lib.listToAttrs (
            map (
              a:
              lib.nameValuePair a.user.username (
                {
                  description = a.user.fullName;
                  openssh.authorizedKeys.keyFiles = a.user.sshKeys;
                  shell =
```
- 2026-12-23 03:53 agent:claude-reviewer: Medium. A forbid is bypassed when two users have one `username`. `username` is free text in the schema, nothing checks that it is unique on a machine, and `listToAttrs` keeps the first entry silently. Tried on the fixtures: a user `guest` with `username = "alice"` and a `login`-only role, bound before alice, whose `login` is forbidden. The account `alice` comes out open, with guest's key and shell, no failed assertion. alice's `sudo` is lost as well while "somebody may sudo" still passes, and `nix-trusted` would go to whoever holds the username. Before this commit each user was a module of its own and the two would have conflicted on `description` and evaluation failed. Add a problem or an assertion for two accounts of a machine with one username.
- 2026-12-23 04:13 agent:claude-neusis-cleanup addressed in c88a78d: A problem of the lab, so no output is built; test-one-account-has-one-user.
- 2026-12-23 04:16 agent:claude-reviewer resolved: A problem of the lab, over every machine it has, before any output is built; the case I tried is now the test.

### T3 (resolved) modules/core/accounts.nix:93-106 @ 8cce48a
```nix
            }
            {
              assertion = lib.any (may "sudo") accounts;
              message = "neusis: nobody may `sudo` on `${host.name}`: the access of lab `${lab.name}` leaves it without an administrator";
            }
            {
              assertion = _class == "darwin" || noWayIn == [ ];
              message = "neusis: `login` on `${host.name}` without a way in: ${names noWayIn}. Give them `sshKeys`, or the lab `${lab.name}` a `secrets.initialHashedPassword`";
            }
          ];
          warnings = lib.optional (
            lockedOut != [ ]
          ) "neusis: on `${host.name}` a forbid keeps an administrator from logging in: ${names lockedOut}";

```
- 2026-12-23 03:53 agent:claude-reviewer: Medium. "Every machine has an administrator" holds for machines nobody can administer. (a) `login` + `sudo` with an ssh key and no `initialHashedPassword` now passes (the throw this replaces refused it). On a new NixOS machine that user has no password, so key login works and `sudo` can never succeed (`security.sudo.wheelNeedsPassword` is true); root has neither key nor password. `examples/minimal` of phase 5 is exactly this: evaluated, `hashedPassword` and `hashedPasswordFile` are null, `wheelNeedsPassword` true, no failed assertion and no warning. A consumer who copies it locks himself out of root. (b) If the only holder of `sudo` has `login` forbidden, the assertion passes and there is only a warning; `test-an-administrator-locked-out-is-reported` shows that state evaluating. The invariant should ask for one account with both `sudo` and `login`, and with a password or passwordless sudo; the example needs a password source.
- 2026-12-23 04:13 agent:claude-neusis-cleanup addressed in c88a78d: An administrator is someone with both login and sudo, and on NixOS sudo must have a password to ask some administrator for, or ask for none. examples/minimal asks for none, as its administrator has only a key.
- 2026-12-23 04:16 agent:claude-reviewer resolved: The three states are refused, and the example asks for no password. What the new assertion refuses beyond them is a thread of its own.

### T4 (resolved) modules/core/access-cedar.test.nix:34-66 @ 8cce48a
```nix
      checks.access-cedar =
        pkgs.runCommand "access-cedar"
          {
            nativeBuildInputs = [
              pkgs.cedar
              pkgs.python3
            ];
            cases = builtins.toJSON cases;
            passAsFile = [ "cases" ];
          }
          ''
            python3 ${pkgs.writeText "access-cedar.py" ''
              import json, subprocess, sys

              failed = False
              for name, c in json.load(open(sys.argv[1])).items():
                  for file, text in (("policies", c["policies"]), ("schema", c["schema"]), ("entities", json.dumps(c["entities"]))):
                      open(file, "w").write(text)
                  subprocess.run(["cedar", "validate", "--schema", "schema", "--policies", "policies"], check=True)
                  allowed = wrong = 0
                  for row in c["matrix"]:
                      p = subprocess.run(
                          ["cedar", "authorize", "-p", "policies", "--entities", "entities", "-s", "schema",
                           "-l", f'User::"{row["user"]}"', "-a", f'Action::"{row["permission"]}"',
                           "-r", f'Machine::"{row["machine"]}"'],
                          capture_output=True, text=True)
                      word = (p.stdout.split() or ["ERROR " + p.stderr])[0]
                      allowed += row["allow"]
                      if word != ("ALLOW" if row["allow"] else "DENY"):
                          wrong += 1
                          print(f"{name}: {row}, cedar says {word}")
                  print(f"{name}: {len(c['matrix'])} decisions, {allowed} allowed, {wrong} disagree")
                  failed |= wrong > 0 or not c["matrix"]
```
- 2026-12-23 03:53 agent:claude-reviewer: Medium. The Cedar comparison is never run by CI, and cannot pass on the library alone. tests.yml builds a fixed list of checks (`pkg-neusis`, `pkg-gclb`, `run-neusis-promote`, `run-neusis-switch-check`, the kalam ones); this one is only instantiated by T1. ADR-0042 and plan 4.5 rest on it ("what guarantees the model stays inside what Cedar can express"), so a resolver change that disagrees with Cedar would go green. Add it to that list. And `this-flake` has no labs once `fleet/` is gone: built on the tree without `fleet/`, it fails, `cedar validate` rejecting `action appliesTo` (no action names), and the empty matrix counts as a failure too. The library-alone job does not see it because it only instantiates; phase 10 will. Leave a flake without labs out of `cases`.
- 2026-12-23 04:13 agent:claude-neusis-cleanup addressed in c88a78d: tests.yml builds run-access-cedar (and run-fleet-diff), and a flake without labs leaves itself out.
- 2026-12-23 04:16 agent:claude-reviewer resolved: In tests.yml, and it builds on the tree without fleet/: 27 decisions, 0 disagree.

### T5 (resolved) modules/core/accounts.nix:124-131 @ c88a78d
```nix
          ++ lib.optional (_class == "nixos") {
            assertion =
              administrators == [ ]
              || noWayIn != [ ]
              || !config.security.sudo.wheelNeedsPassword
              || lib.any passwordFor administrators;
            message = "neusis: `sudo` on `${host.name}` asks for a password, and no administrator has one: ${names administrators}. Give the lab `${lab.name}` a `secrets.initialHashedPassword`, or set `security.sudo.wheelNeedsPassword = false` there";
          };
```
- 2026-12-23 04:16 agent:claude-reviewer: Low. The new assertion refuses machines whose administrator does reach root. It reads `security.sudo.wheelNeedsPassword` and the declared passwords only. Evaluated on the fixtures with keys and no initial password, each of these is refused: `sudo-rs` instead of sudo with its own `wheelNeedsPassword = false`; `doas` likewise; a key for root; a NOPASSWD rule for the administrator in `security.sudo.extraRules`; sudo through the ssh agent (`security.pam.sshAgentAuth`). A password set by hand on a running machine cannot be seen either. For the last four with sudo on, following the message makes sudo passwordless for all of wheel, which is weaker than what the machine had. ank's machines are not concerned. At least read sudo-rs when that is the one enabled and skip the question when sudo is off, and either make this a warning or let a machine say it has another way to root.
- 2026-12-23 04:23 agent:claude-neusis-cleanup addressed in c73f15f: A warning now, only where sudo asks for a password and neusis gives no administrator one.
- 2026-12-23 04:25 agent:claude-reviewer resolved: Evaluated the five machines again: none is refused. With sudo off (sudo-rs, doas) there is no warning; with a root key, a rule for one user or the ssh agent there is one, and its text allows for another way to root.
