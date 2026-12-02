# App bundles in the store that macOS locked

macOS App Management locks a signed app bundle once it has run: the bundle gets a
`com.apple.macl` attribute, and only a process with the App Management permission may change
or delete it afterwards. Nix's garbage collector has no such permission. When it reaches a
locked bundle it fails, and nix aborts the whole collection. On rogue this stopped the GC on
2026-11-22 (a Karabiner driver) and again on 2026-11-27 (WhatsApp), with ~200 GiB of
garbage left behind.

So on darwin, the daily `nix-gc` job (`features/agnostic/nix-settings.nix`) starts by
looking for locked bundles in the store:

- A locked path that is still valid gets a GC root in
  `/nix/var/nix/gcroots/neusis-app-locked/`, so the collection never touches it. The log
  says `keeping <path>`.
- A locked path that is no longer valid (an earlier collection failed on it) cannot be
  rooted. The job names it and skips the collection, which would only fail on it again.

Either way the job leaves debris. Remove it by hand, as below. The log is
`/var/log/nix-gc.log`.

## Remove locked paths by hand

1. Give your terminal (kitty) App Management once: System Settings → Privacy & Security →
   App Management, then turn kitty on and restart it. The commands below run under kitty,
   so macOS lets them through.
2. List what is locked:
   ```bash
   sudo /bin/launchctl kickstart system/org.nixos.nix-gc; sleep 5; tail -20 /var/log/nix-gc.log
   ```
3. For each path the log calls **garbage** (no longer valid):
   ```bash
   sudo rm -rf /nix/store/<hash>-<name>
   ```
4. For each path the log is **keeping**, check that nothing uses it any more
   (`nix-store -q --roots /nix/store/<hash>-<name>` lists only the `neusis-app-locked`
   root), then:
   ```bash
   sudo rm /nix/var/nix/gcroots/neusis-app-locked/<hash>-<name>
   sudo nix-store --delete /nix/store/<hash>-<name>
   ```
   An old system generation may still hold it. Delete old generations first with
   `sudo nix-env -p /nix/var/nix/profiles/system --delete-generations 15d`.
5. Run the GC once more (`sudo /bin/launchctl kickstart system/org.nixos.nix-gc`). The log
   should end in `… store paths deleted, … freed`.

You can turn App Management off for kitty again afterwards.

## Keeping it from happening

A store bundle gets locked only when something runs it from the store. The kanata module
runs the Karabiner driver from a copy outside the store (2026-11-23). Home Manager copies
GUI apps to `~/Applications/Home Manager Apps` and they run from there. Open apps from
there, never through a `/nix/store/…` path.

## Karabiner driver updates (kanata)

What is left to do by hand, once per driver version (state on rogue, 2026-11-28):

- **The last locked driver in the store.** `i22j7…-karabiner-dk-6.2.0` ran from the store
  before the 2026-11-23 change, so it is locked. Store drivers that arrive later never run
  from the store and the GC removes them unaided. When a kanata update replaces 6.2.0, the
  log keeps saying `keeping /nix/store/i22j7…` while the collection goes ahead. Remove it
  with step 4 above. Older locked drivers held by old system generations went on
  2026-11-28.
- **The old copy outside the store.** The copy under
  `/Library/Application Support/Nix-Karabiner/<hash>/` runs, so it gets locked. At the next
  driver update, activation deletes the old copy. That works for a `darwin-rebuild` run
  from kitty with App Management on. comin's switch runs without that permission, so
  macOS refuses and activation warns
  `kanata: could not remove … (macOS App Management)`. Then remove the copy from kitty:
  `sudo rm -rf "/Library/Application Support/Nix-Karabiner/<old hash>"`.

`nix-env --delete-generations 15d` keeps the generation that was current 15 days ago, so a
store path that only an old generation holds can survive it. Delete that generation by
number (`--delete-generations 261`). `nix-store --delete` also refuses a path while the
system generation that refers to it is still in the store, even when nothing roots either
one. A plain `sudo nix-collect-garbage` from kitty removes them together.
