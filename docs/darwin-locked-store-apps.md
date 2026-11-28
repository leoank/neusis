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
