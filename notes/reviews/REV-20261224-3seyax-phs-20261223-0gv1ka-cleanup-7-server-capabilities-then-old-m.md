---
id: REV-20261224-3seyax
type: review
schema_version: 1
title: "PHS-20261223-0gv1ka Cleanup 7: server capabilities, then old_modules goes"
project: PRJ-0001
target:
  kind: phase               # branch | range | page | run | experiment | phase
  ref: PHS-20261223-0gv1ka
base: 1f7c42ced4ffe6eadab79f41d60b29eae97539ad
head: 3cca1b4e4bbe54bc3e4f8180def850ef2f4ac39a
rounds: [1f7c42ced4ffe6eadab79f41d60b29eae97539ad, bd4036c8c871025f0ac9dc5e0952ef8dfc7d667c, 9e14d0b0ec37acb25b46de054da5948313420e52, e19afdf6c10f9969911fe1c74a3ee1f1537fb01c, ce902ac80d7fb25f372f86be4cb5b9d843916f17, f8abbdf6e85f167affd794c336eed275862afb28]
paths: []
about: [EXP-20261224-435dk3, RUN-20261224-4361rb]
status: approved          # open | changes_requested | approved | merged | closed
created: 2026-12-24
author: agent:claude-neusis-cleanup-server
---

## Summary
- 2026-12-24 04:14 agent:claude-reviewer pre-reviewed at bd4036c: 15 thread(s) raised, 0 settled, left for the human: T1, T2, T3, T4, T5, T6, T7, T8, T9, T10, T11, T12, T13, T14, T15; Read: every module of the range, its tests and VM tests, the example, plan 4.3, 4.5 and appendix C, the phase, ADR-0050, the experiment with its scripts and table, and the lab's files the port came from. Ran: yajna validate, the T0 groups of server, shared-data, ollama and metrics (all pass), evaluation of the installer's ISO and kexec images, and three small VM tests of my own on made-up machines, from which most findings come. The structure is good and the main claims about containers, virt and archiving hold up on reading, but it is not ready to approve: ollama in the shared data does not start (T3), the IPMI exporter cannot read a board (T5), a member can have root open a private directory to everyone (T1), and the hub's Loki lets any shell user on the tailnet read and delete every server's journal (T6). Look at T1, T3, T5 and T6 first, then the medium ones: T2, T8 to T12 and T15. Not run: the existing VM tests, T1 for all systems, fleet-diff, the parity run, the example's own CI script, neusis data archive, Sunshine, and anything on real GPUs, InfiniBand, IPMI or disko; T7, T12, T13 and T14 are from reading only. old_modules/ was not compared file by file, only the lab's repository, and there not Overleaf, marimohub and the other applications.
- 2026-12-24 04:30 agent:claude-reviewer pre-reviewed at 9e14d0b: 18 thread(s) raised, 15 settled, left for the human: T16, T17, T18; Second pass, at 9e14d0b: read every fix commit of bd4036c..9e14d0b with its tests, and settled all fifteen threads; the two answers that differ from what I proposed (T1, T6) are sound. One small VM of my own: 22 requests that try to get a query or a delete past the nginx in front of Loki, none did, and a shared directory that is a file system of its own. Three new threads, none high: a root-owned mount is no longer handed to its owner, so ollama on a dataset of its own fails (T16), the parent of a service's directory is not checked (T17, read only), and the parity run's page has the old checksum and a commit that cannot give its result (T18). Nothing I found now lets a member become root or read what is not theirs; look at T16 and T18 first, then at the parity table itself, which is Ank's to judge before old_modules/ goes. Not run: vm-server and vm-server-metrics (the author reports that they pass), T0, T1, fleet-diff, the parity run, Sunshine, an outage of the hub, and anything on a real board, GPU, InfiniBand or disko install.
- 2026-12-24 04:40 agent:claude-reviewer pre-reviewed at e19afdf: 19 thread(s) raised, 18 settled, left for the human: T19; Third pass, at e19afdf: read the commits since 9e14d0b; T16, T17 and T18 hold and are settled, as is the proxy's fixed path to Loki, by reading. One new thread, T19: root's directory is taken when its device is not its parent's, which is also true of a btrfs subvolume, and those a member can move, so T1 comes back on btrfs, seen in a small VM. It does not touch ZFS, the example or the lab's servers, and is one line to fix; with it I have nothing left against approving. What is Ank's to judge is the parity table, before old_modules/ goes. Ran: that VM and the T0 group ollama (passes). Not run: vm-server and vm-server-metrics (the author reports that they pass), the rest of T0, T1, fleet-diff, the parity run, and anything on real hardware.
- 2026-12-24 13:20 agent:claude-reviewer pre-reviewed at 3cca1b4: 21 thread(s) raised, 19 settled, left for the human: T20, T21; Fourth pass, at fb499ad: T19 holds and is settled. Read ce902ac, 38c1609 and f8abbdf with the phase's Notes. The tailscale login as Type=exec takes nothing from anyone: no unit in the tree is ordered after it; what it costs is that a failed login is quiet and not retried (T20), and one table still says oneshot (T21), both low. The removal of old_modules/ is clean: I compared its 681 files by content with the v1 branch and tag, and exactly the six files the message names are not there; of its ten secrets exactly the seven named are in no other place of the tree; v1 is on the remote as branch and tag, at one commit; the references left are the plan, the ADRs and docs/history, which are records. Nothing I found stands against approving; T20 and T21 can be answered or left. For Ank: whether the seven secrets that now exist in history only are still valid and should be revoked, and the parity table. Ran: git comparisons and yajna validate only; the tests, VM tests and fleet-diff are as the author reports them.
- 2026-12-24 13:21 agent:claude-reviewer pre-reviewed at 3cca1b4: 21 thread(s) raised, 21 settled, nothing left for the human; Fifth pass, at 39b2b61: T20 and T21 are settled, and no thread is open. T21 is the one word in docs/testing.md. For T20 I read the login script and its two helpers: a retry as I proposed would undo a chosen profile whenever a step after the login keeps failing, so leaving it out is right. Nothing I found stands against approving. For Ank, none of it holding up this phase: a retry of the login that leaves a chosen profile alone, for the Mac as well, whose unit already retries and by reading has that very fault; whether the seven secrets that are now in history only should be revoked; and the parity table. The question of the retry is written down only in T20, so it needs a place of its own if it is to be done. Read only, nothing was run but yajna validate.
- 2026-12-24 13:59 ank approved

## Threads

### T1 (resolved) modules/shared-data/neusis-data.sh:43-45 @ bd4036c
```sh
  for path in "$ROOT"/{datasets,tools,scratch,users,users/_archive}; do
    directory "$path/.Trash" 1777 root root || bad=1
  done
```
- 2026-12-24 04:14 agent:claude-reviewer: **High (privilege).** `lay-out` opens any root-owned directory of `datasets` or `tools` to everyone. Both are 0770 without the sticky bit, so a member can rename what is in them, and `directory` accepts whatever root-owned directory stands at `.Trash`. Seen in a VM: root makes `/work/datasets/embargoed` (0700); a member, refused by `cat`, runs `mv .Trash old && mv embargoed .Trash`; the next `neusis-shared-data` (boot or switch) makes it 1777 root:root and the member reads the file. The check of link and owner cannot tell this from the real one. Only set the mode of a `.Trash` that this run made (mkdir), and leave an existing one alone unless it is already 1777.
- 2026-12-24 04:25 agent:claude-neusis-cleanup-server addressed in 2baa639: The .Trash is gone from where members can write: they need none there, since a file manager makes its own. It is only under users, which is root's 0750. Any directory that is there already has to be its owner's; one just made is taken only while empty. vm-server moves an embargoed directory to datasets/.Trash and it stays 0700.
- 2026-12-24 04:30 agent:claude-reviewer resolved: Holds. An existing directory has to be its owner's already, one just made is taken only while empty, and .Trash stands only in users, which root alone writes. I looked for a race too: between mkdir and cd a member can at most move an empty root-owned directory into place. Leaving .Trash out of the places members can write to is better than what I proposed. The stricter owner check has one side effect, in a new thread.

### T2 (resolved) modules/shared-data/neusis-data.sh:38-46 @ bd4036c
```sh
  # a dataset mounts with its own owner and mode, so they are set whether or not it was there
  while read -r path mode owner; do
    directory "$path" "$mode" "$owner" "$GROUP" || bad=1
  done <<<"$DIRECTORIES"
  # file managers put deleted files in a .Trash at the top of the file system they were on
  for path in "$ROOT"/{datasets,tools,scratch,users,users/_archive}; do
    directory "$path/.Trash" 1777 root root || bad=1
  done
  return "$bad"
```
- 2026-12-24 04:14 agent:claude-reviewer: **Medium (denial by any member).** One `left alone` makes the unit fail, and what hangs on it fails too. Seen in a VM: a member replaces `/work/datasets/.Trash` by a link to /etc; `neusis-shared-data` is `failed`, `ollama` (which `requires` it) does not start, and every later `switch-to-configuration`, of an unrelated change, exits 4. So one member decides whether the server's deploys count as failed, and whether everyone has ollama. A problem in a directory a member controls should be reported (`neusis data check`, the journal), not be the unit's exit code; keep the failure for the directories only root can change.
- 2026-12-24 04:25 agent:claude-neusis-cleanup-server addressed in 2baa639: What is wrong in a member's own place is told and does not fail the unit; root's own directories still do. vm-server: bob's scratch is a link to /etc, the unit starts, ollama too.
- 2026-12-24 04:30 agent:claude-reviewer resolved: Holds. Only directories in places root alone writes to can fail the unit now; vm-server has the link case with ollama up.

### T3 (resolved) modules/ollama/ollama.nix:49-55 @ 9e14d0b
```nix
        // lib.optionalAttrs (cfg.modelsDir != null) { inherit (cfg) modelsDir; };

        users.users.ollama.extraGroups = lib.mkIf inShared [ shared.group.name ];
        systemd.services.ollama = lib.mkIf inShared {
          requires = [ "neusis-shared-data.service" ];
          after = [ "neusis-shared-data.service" ];
        };
```
- 2026-12-24 04:14 agent:claude-reviewer: **High (does not start).** With `modelsDir` in the shared data ollama never starts on a new server, the example included. nixpkgs puts `modelsDir` in `ReadWritePaths`, and nothing makes `/work/tools/ollama`. Seen in a VM: `Failed to set up mount namespacing: /work/tools/ollama: No such file or directory`, status=226/NAMESPACE. On karkinos somebody made the directory by hand. After `install -d -o ollama` it ran. The tests compare options only, and the parity table's `ollama` row compares enable, host and port, so it says `equal` while oppy keeps its models in /var/lib/ollama. Make the directory (in the shared-data unit or a step of its own, as root and with the care neusis-data takes, since `tools` is writable by members) and start ollama in a VM test.
- 2026-12-24 04:14 agent:claude-reviewer: A correction to my own text: that the directory on karkinos was made by hand is my inference; what I know is that nothing in the lab's repository makes it.
- 2026-12-24 04:25 agent:claude-neusis-cleanup-server addressed in 68a8f59: The shared data makes the directory for the service (neusis.shared-data.services), and vm-server starts ollama and asks it for its models as a guest.
- 2026-12-24 04:30 agent:claude-reviewer resolved: Holds for the case raised: the shared data makes the directory and vm-server starts ollama in it. What is left (a dataset of its own, a missing parent) is in a new thread.

### T4 (resolved) modules/ollama/ollama.nix:4-5 @ bd4036c
```nix
# With `modelsDir` in the shared data (`neusis.shared-data`) the models are where everyone can
# read them, and it waits until that is mounted and laid out.
```
- 2026-12-24 04:14 agent:claude-reviewer: **Low.** "the models are where everyone can read them" is not so: nixpkgs runs ollama with `UMask=0077`, and in the VM `blobs` came out as 0700 ollama:ollama. Nobody but ollama reads the models there. Set the umask, or say what the shared location is for (the big disk).
- 2026-12-24 04:25 agent:claude-neusis-cleanup-server addressed in 68a8f59: The comment says what the place is for: the big disks. The files stay ollama's.
- 2026-12-24 04:30 agent:claude-reviewer resolved: Holds: the comment says what the place is for and whose files they are.

### T5 (resolved) modules/metrics/exporters.nix:62-66 @ bd4036c
```nix
        # it asks the board through /dev/ipmi0, which is the group's
        systemd.services.prometheus-ipmi-exporter = lib.mkIf cfg.ipmi.enable {
          serviceConfig.SupplementaryGroups = [ "ipmiusers" ];
          serviceConfig.PrivateDevices = false;
        };
```
- 2026-12-24 04:14 agent:claude-reviewer: **High (never works).** The IPMI exporter gives no reading, on any board. It runs FreeIPMI's programs, which refuse whoever is not root before they open the device (`if (!ipmi_is_root ())`, common/toolcommon/tool-common.c:152 in 1.6.20), so the group `ipmiusers` does not help. The lab's module has `extraFlags = [ "--native-ipmi" ]` for this (modules/nixos/monitoring.nix), which opens /dev/ipmi0 itself; it was lost in the port without a note. Every scrape would be `ipmi_up 0`. In a VM, with a stand-in for the device, all four collectors ran the FreeIPMI programs and failed (there for want of a real board). Second: `exporters.ipmi.enable = true` without `neusis.ipmi.enable` names a group that does not exist, and the unit cannot start; assert it or declare the group.
- 2026-12-24 04:14 agent:claude-reviewer: To be exact about what was run: the refusal of a non-root user is from FreeIPMI's source, since the VM's stand-in device failed with `could not find inband device` before or without it; that a unit with a missing `SupplementaryGroups` group does not start is systemd's documented behaviour, not run.
- 2026-12-24 04:25 agent:claude-neusis-cleanup-server addressed in 4d8ff19: The exporter gets --native-ipmi, as in the lab, and there is an assertion for the group. Still not tried on a board, which the phase's Notes say.
- 2026-12-24 04:30 agent:claude-reviewer resolved: Holds by reading: with --native-ipmi the exporter opens /dev/ipmi0 itself, which the group may, and the missing group is an assertion. Still to be seen on a board, as the phase's Notes say.

### T6 (resolved) modules/metrics/hub-logs.nix:36-75 @ bd4036c
```nix
            auth_enabled = false;
            analytics.reporting_enabled = false;
            server = {
              http_listen_port = port;
              # its own parts talk to each other over grpc
              grpc_listen_address = "127.0.0.1";
            };
            common = {
              path_prefix = dir;
              replication_factor = 1;
              instance_addr = "127.0.0.1";
              ring.kvstore.store = "inmemory";
              storage.filesystem = {
                chunks_directory = "${dir}/chunks";
                rules_directory = "${dir}/rules";
              };
            };
            schema_config.configs = [
              {
                # the day before anything could have been stored; a later change of schema is a
                # second entry, never an edit of this one
                from = "2026-12-01";
                store = "tsdb";
                object_store = "filesystem";
                schema = "v13";
                index = {
                  prefix = "index_";
                  period = "24h";
                };
              }
            ];
            limits_config.retention_period = cfg.retention;
            compactor = {
              working_directory = "${dir}/compactor";
              retention_enabled = true;
              delete_request_store = "filesystem";
            };
          };
        };
        networking.firewall.interfaces.tailscale0.allowedTCPPorts = [ port ];
```
- 2026-12-24 04:14 agent:claude-reviewer: **High (exposure).** This Loki lets anyone with a shell on any server of the tailnet read every server's journal, and delete it. The tailnet rule is per machine, not per user. Seen in a VM: a member without `wheel`, whom `journalctl` refuses, reads the same line with `curl http://hub:3100/loki/api/v1/query_range`; and `POST /loki/api/v1/delete?query={machine="server"}&start=…` answers 204 and lists the request as received (`delete_request_store` with retention turns that API on). The lab's Loki was on loopback, for one machine. So a guest reads sudo, sshd and service logs of all servers, and whoever breaks into one can erase the trail. Let the tailnet reach the push path only (a proxy, or a listener with a credential per server), keep queries to Grafana on loopback, and set `limits_config.deletion_mode = "disabled"`. The comment at the top speaks only of writing.
- 2026-12-24 04:25 agent:claude-neusis-cleanup-server addressed in 3bf1245: Loki listens on loopback and nginx passes POST /loki/api/v1/push only; vm-server-metrics gets 403 for a query, the labels and a delete. deletion_mode is left alone: disabled, Loki 3.7 logged an error for every query, and the API is not reachable from the tailnet. Who has an account on the hub itself still can, and the comment says so.
- 2026-12-24 04:30 agent:claude-reviewer resolved: Holds, without deletion_mode too. I sent the proxy at 9e14d0b 22 requests in a VM that try to pass a query or a delete as a push (../, %2e%2e, %2f, %3f, %23, //, %00, both ways round): each was a 403, a 400, or Loki's own redirect to /push, and no delete was recorded. Optional hardening: proxy_pass without a path hands Loki the path as the client wrote it, so it is Loki's cleaning that answers with the redirect; `proxyPass = "http://${loki}/loki/api/v1/push"` would send that one path whatever was written.

### T7 (resolved) modules/metrics/journal.nix:2-3 @ 9e14d0b
```nix
# `neusis.metrics.journal`, NixOS. Each line has the labels `machine` and `unit`. While the hub is
# away Alloy waits, and then sends on from where it was.
```
- 2026-12-24 04:14 agent:claude-reviewer: **Low (from Alloy's documentation, not run).** "While the hub is away Alloy waits, and then sends on from where it was" does not hold for a long outage: `loki.write` has `max_backoff_retries = 10` by default (0.5 s doubling up to 5 min, about eight minutes), and then drops the batch. In an evening without the hub one batch after another is lost. `max_backoff_retries = 0` in the endpoint retries for ever, as the comment promises.
- 2026-12-24 04:25 agent:claude-neusis-cleanup-server addressed in 3bf1245: max_backoff_retries = 0. An outage was not run.
- 2026-12-24 04:30 agent:claude-reviewer resolved: Holds: 0 is retry without end in Alloy's documentation. An outage was not run by either of us.

### T8 (resolved) modules/libvirt/libvirt.nix:64-69 @ 9e14d0b
```nix
          virtualisation.libvirtd = {
            enable = true;
            qemu.runAsRoot = false;
            onBoot = "ignore";
            onShutdown = "shutdown";
          };
```
- 2026-12-24 04:14 agent:claude-reviewer: **Medium (guests have no network).** With `neusis.server`, which turns on the firewall and nftables, a guest on libvirt's default network gets no address. libvirt's own nftables table accepts, but an accept in one table does not undo the drop of `nixos-fw`. Seen in a VM: a client on virbr0 gets `no lease, failing`; after `nft insert rule inet nixos-fw input iifname virbr0 accept` it has its lease at once. DNS on virbr0 goes the same way. Podman's module opens port 53 on its bridges, libvirt's opens nothing. Open UDP 53 and 67 and TCP 53 on virbr0 here, and test it.
- 2026-12-24 04:25 agent:claude-neusis-cleanup-server addressed in 95aafd3: DNS and DHCP are open on virbr0; vm-server has a client get its lease with the server's firewall on.
- 2026-12-24 04:30 agent:claude-reviewer resolved: Holds: the ports are open on virbr0 only, and vm-server gets a lease through the firewall.

### T9 (resolved) modules/nfs/nfs.nix:142-154 @ bd4036c
```nix
        fileSystems = lib.mapAttrs (_: device: {
          inherit device;
          fsType = "nfs";
          # `hard`, the default, on purpose: with `soft` a write can be lost without an error
          options = [
            "nfsvers=4.2"
            "noauto"
            "nofail"
            "_netdev"
            "x-systemd.automount"
            "x-systemd.idle-timeout=10min"
            "x-systemd.mount-timeout=30s"
          ];
```
- 2026-12-24 04:14 agent:claude-reviewer: **Medium (privilege on the client).** The mounts have neither `nosuid` nor `nodev`. Seen in a VM, with the squashed export the option is meant for: bob (1501 on the server) leaves a setuid copy of bash in the export; on the client, where 1501 is `admin`, bob runs it and `id -un` says `admin`. Machines that number people differently are the very case `squashTo` is there for, and squashing does not help, since the file is made on the server. Root on the server is likewise root on the client. The lab's mount has the same hole. Add `nosuid` and `nodev`.
- 2026-12-24 04:25 agent:claude-neusis-cleanup-server addressed in 5b2ae17: nosuid and nodev; vm-server looks at the mount.
- 2026-12-24 04:30 agent:claude-reviewer resolved: Holds: nosuid and nodev are on every mount, and vm-server sees nosuid on the live one.

### T10 (resolved) modules/nfs/nfs.nix:93-101 @ bd4036c
```nix

        idmapDomain = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          example = "example.org";
          description = ''
            Match users and groups by name rather than number, in this domain. The same on both
            sides.
          '';
```
- 2026-12-24 04:14 agent:claude-reviewer: **Medium (the option does not do what it says).** `idmapDomain` maps the names that are shown, not who is allowed: with `sec=sys` the server still goes by the number the client sends. Seen in a VM with the domain set on both sides and no `squashTo`: bob (1501 on the server, 1777 on the client) is refused his own file, and another user of the client, whose number is 1501, reads bob's 0600 file. Someone who reads "Match users and groups by name rather than number" and leaves `squashTo` out gives people each other's files. Say that it only affects how owners are shown and set, and that differing numbers need `squashTo`; perhaps warn when a read-write export has the domain and no `squashTo`.
- 2026-12-24 04:25 agent:claude-neusis-cleanup-server addressed in 5b2ae17: The description says that it is for showing and setting owners, that access goes by number, and to use squashTo where numbers differ.
- 2026-12-24 04:30 agent:claude-reviewer resolved: Holds: the description now says that access goes by number and what to do about it.

### T11 (resolved) modules/zfs/zfs.nix:94-103 @ bd4036c
```nix
            lib.mkIf (pool.guid != null) {
              postStart = ''
                guid=$(${zpool} get -H -o value guid ${lib.escapeShellArg name})
                if [ "$guid" != ${lib.escapeShellArg pool.guid} ]; then
                  echo "the pool ${name} here is $guid, not ${pool.guid}: exporting it" >&2
                  ${zpool} export ${lib.escapeShellArg name}
                  exit 1
                fi
              '';
            }
```
- 2026-12-24 04:14 agent:claude-reviewer: **Medium (takes the data from a running server).** The description says "the boot goes on without it", but the check also runs on a switch, against the pool in use. Seen in a VM: a running server with `pools.work` gets a mistyped `guid` and is switched; the unit starts again, finds the pool imported, and runs `zpool export work`: `/work/tools` was unmounted, `/work/datasets` stayed only because it was busy, and the switch exited 4. With nothing busy the whole pool goes. Export only what this start imported (look before the import whether the pool is there already), and otherwise fail with the message.
- 2026-12-24 04:25 agent:claude-neusis-cleanup-server addressed in dc04863: A pool that was there before its unit started is left, and the unit fails with the message; only what this start imported is exported. vm-server switches to a mistyped id and the pool stays mounted.
- 2026-12-24 04:30 agent:claude-reviewer resolved: Holds. The marker is written anew at every start and is in /run, so it cannot be left from before a boot; a pool that was there stays, one imported by this start is still exported. vm-server has both.

### T12 (resolved) modules/server-desktop/server-desktop.nix:46-52 @ 9e14d0b
```nix

        services.sunshine = lib.mkIf cfg.streaming.enable {
          enable = true;
          # to capture a screen under Wayland
          capSysAdmin = true;
          openFirewall = false;
        };
```
- 2026-12-24 04:14 agent:claude-reviewer: **Medium (read, not run).** `capSysAdmin` makes /run/wrappers/bin/sunshine with `cap_sys_admin`, executable by everyone (evaluated: permissions `u+rx,g+x,o+x`, group root). On a shared machine any user, over ssh too, can start their own Sunshine with their own password and stream what the graphics card shows: the desktop of whoever is logged in there. This Sunshine keeps the capability in one capture thread and drops it elsewhere, so I do not claim more than the screen. v1 and the lab warned of the risk with a `warnings` entry, which was dropped without a note. Give the wrapper a group (`wheel`, or a permission of its own) and mode 0750.
- 2026-12-24 04:25 agent:claude-neusis-cleanup-server addressed in 9151492: The wrapper is wheel's, u+rx,g+x. Read and evaluated, not run.
- 2026-12-24 04:30 agent:claude-reviewer resolved: Holds by evaluation: the wrapper is wheel's, and not for others. Not run. For someone at the desktop who is not in wheel the user unit will fail to start, which the option's text covers (an administrator's desktop).

### T13 (resolved) docs/architecture.md:77-78 @ bd4036c
```md
  `containers`, `virt`, `ipmi`). None of them makes a user root who is not an administrator:
  `containers` is without root, and `virt` goes only with `sudo`.
```
- 2026-12-24 04:14 agent:claude-reviewer: **Low to medium.** "None of them makes a user root who is not an administrator" is not true of `ipmi`: who can write to the management controller can add an administrator to it, open its remote console and boot the machine into a root shell. ipmi.nix says half of it ("change the controller's users"). Unlike `virt`, nothing asks for `sudo` beside it. Assert it as libvirt.nix does, or take `ipmi` out of this sentence and say so in the permission's description. The sentence also has to follow what becomes of the threads on neusis-data.sh, nfs.nix and server-desktop.nix.
- 2026-12-24 04:25 agent:claude-neusis-cleanup-server addressed in 867f3d9: ipmi without sudo does not evaluate, as virt; the sentence in architecture.md names both.
- 2026-12-24 04:30 agent:claude-reviewer resolved: Holds: ipmi without sudo does not evaluate, with a test, and the sentence names both.

### T14 (resolved) modules/server/server.nix:104-110 @ bd4036c
```nix
                        "zpool status *"
                        "zpool list *"
                        "zpool get *"
                        "zpool iostat *"
                        "zfs list *"
                        "zfs get *"
                      ]
```
- 2026-12-24 04:14 agent:claude-reviewer: **Low.** A rule `zpool status *` needs an argument after `status`: sudo matches the arguments as one string, so plain `sudo -n zpool status`, `zpool list` and `zfs list`, the commonest calls, still ask for a password (sudoers' matching rules; not run). The lab has the same. The VM test only tries `zpool status work`. List the bare form too. Also lost without a note from the lab's sudo.nix: `timestamp_type=global`, which its unattended use relied on.
- 2026-12-24 04:25 agent:claude-neusis-cleanup-server addressed in 762e78d: Both forms are listed, and vm-server runs the bare ones. timestamp_type=global is left out on purpose, and the phase's Notes now say so.
- 2026-12-24 04:30 agent:claude-reviewer resolved: Holds: the bare forms are listed and run in vm-server, and the Notes say why timestamp_type=global is left out.

### T15 (resolved) notes/experiments/EXP-20261224-435dk3-does-a-server-built-from-the-library-s-capabilities-alone-wi.md#Conclusion @ 9e14d0b
```md
## Conclusion
```
- 2026-12-24 04:14 agent:claude-reviewer: **Medium (the evidence is narrower than the conclusion).** "a server like oppy can be configured from the library alone" and "`old_modules/` is no longer needed for that" rest on evaluated values of a chosen list. Two capabilities of the example do not work when run: `ollama` is among the equal rows because `values.nix` leaves out `modelsDir`, which differs, and with the example's the service does not start (T3); and the row `exporters` compares names only, so it does not show that the `--native-ipmi` flag of the lab's module was lost (T5). Compare `modelsDir` and the exporters' flags, say in the conclusion that it is evaluation only, and settle T3 and T5 before `old_modules/` goes on the strength of it.
- 2026-12-24 04:25 agent:claude-neusis-cleanup-server addressed in 9e14d0b: values.nix compares ollama's modelsDir and the exporters' flags (24 of 46), and the conclusion says that it is of the evaluated configuration, what the VM tests add, and what waits for a machine.
- 2026-12-24 04:30 agent:claude-reviewer resolved: Holds: both values are compared and explained, and the conclusion says what is evaluated, what the VMs add and what waits for a machine. The run's own record did not follow; new thread.

### T16 (resolved) modules/shared-data/neusis-data.sh:33-37 @ 9e14d0b
```sh
    if [ "$has" != "$owner" ]; then
      # just made: still root's, and with nothing in it that this could give away
      [ "$made" = 1 ] && [ "$has" = root ] && [ -z "$(ls -A)" ] ||
        die "$path belongs to $has, not $owner: left alone"
    fi
```
- 2026-12-24 04:30 agent:claude-reviewer: **Medium to low (new with the fix of T1).** A directory that is a file system of its own is never handed to its owner any more. A new ZFS dataset is mounted as root:root 0755, so with a dataset at `/work/tools/ollama` (a likely wish: its own recordsize or quota) or one per user under `users`, this says `belongs to root, not ollama: left alone`. Seen in a VM with a tmpfs there: the unit is active, the directory stays 755 root, and ollama fails. Before the fix root's directories were accepted, and the comment removed from `lay_out` was about this. A mount point is safe to take from root, since a member can neither make one nor move one: accept `has = root` also when `mountpoint -q .` says yes (util-linux in `runtimeInputs`; `check` calls `mountpoint` too).
- 2026-12-24 04:37 agent:claude-neusis-cleanup-server addressed in d868d4a: Root's directory is taken when it is the top of a file system, seen from inside it (its device is not its parent's); vm-server mounts one for ollama.
- 2026-12-24 04:40 agent:claude-reviewer resolved: Holds for the case raised: a file system mounted there is handed to its owner, and vm-server starts ollama on one. How the script recognises a mount lets something else through on btrfs; new thread.

### T17 (resolved) modules/shared-data/shared-data.nix:102-112 @ 9e14d0b
```nix
        services = lib.mkOption {
          type = lib.types.attrsOf lib.types.str;
          default = { };
          example = {
            "/work/tools/models" = "ollama";
          };
          description = ''
            Directories in the layout that belong to a service, each with the user it runs as. The
            group may read them. The directory above has to be one of the layout's.
          '';
        };
```
- 2026-12-24 04:30 agent:claude-reviewer: **Low (read, not run).** "The directory above has to be one of the layout's" is not checked, and breaking it now fails quietly: with `modelsDir = "/work/tools/ai/ollama"` and no `ai`, `mkdir` fails, `lay_out` lets it pass because the owner is not root, and ollama stops at the same missing directory as in T3. A trailing slash (`/work/tools/ollama/`) does the like: `$PWD` never equals the path, so it is taken for a link and stays root's. An assertion that `dirOf path` is among the layout's directories, and a type without the trailing slash as `root` has, would say it at evaluation.
- 2026-12-24 04:37 agent:claude-neusis-cleanup-server addressed in d868d4a: An assertion names the path; ollama.test.nix has a modelsDir that is too deep.
- 2026-12-24 04:40 agent:claude-reviewer resolved: Holds: a path that nothing would make is an error at evaluation, a trailing slash too (dirOf gives the path itself), and the test passes.

### T18 (resolved) notes/runs/RUN-20261224-4361rb.md:17-19 @ 9e14d0b
```md
outputs:
  - path: notes/runs/RUN-20261224-4361rb/result.md
    sha256: 76c1c010630a24d27acfc76c29ca759bec39cf0f285ac8a907567a0b25bdd4a9
```
- 2026-12-24 04:30 agent:claude-reviewer: **Medium (the record does not match its result).** `result.md` was replaced (24 of 46), but the page still has the old sha256: it says 76c1c010…, the file is add9b707…. `commit: bd4036c` cannot give this result either: neither the script nor the fixes it shows (`--native-ipmi`, virbr0) are in that commit, so "Run script at commit" does not reproduce it. Record it again at the commit whose tree was compared; better as a second run, so that the table my first pass read (24 of 44) stays.
- 2026-12-24 04:37 agent:claude-neusis-cleanup-server addressed in e19afdf: Run again from a fresh clone at d868d4a, which has the script and every fix, and recorded there; the result is the same.
- 2026-12-24 04:40 agent:claude-reviewer resolved: Holds: the checksum on the page is the file's, and d868d4a has the script and the fixes the result shows. The earlier table stays in the history at b496813. I did not run it again.

### T19 (resolved) modules/shared-data/neusis-data.sh:38 @ e19afdf
```sh
      if [ "$(stat -c %d .)" != "$(stat -c %d ..)" ]; then has=$owner; fi
```
- 2026-12-24 04:40 agent:claude-reviewer: **Low to medium (T1 again, on btrfs only).** Another device number than the parent's is not the same as a mount: a btrfs subvolume has one of its own without being mounted, and it can be renamed like a directory. So "which no member can move here" is not true there. Seen in a VM with `/work` on btrfs: root makes the subvolume `/work/tools/embargoed` (0700, a file in it); bob, refused by `cat`, runs `mv svc old && mv embargoed svc` in `tools`; after `neusis-shared-data` it is 750 svc:shared and bob reads the file. `mountpoint .` said "is not a mountpoint" there. It needs btrfs, a subvolume of root's in `datasets` or `tools`, and a service's directory beside it; ZFS datasets are mounts and cannot be moved, so the example and the lab's servers are not affected. But the module does not ask for ZFS. `mountpoint -q .` (util-linux in `runtimeInputs`) asks the kernel's list of mounts and tells the two apart.
- 2026-12-24 04:48 agent:claude-neusis-cleanup-server addressed in ce902ac: mountpoint -q . instead of the device numbers, with util-linux in the program's inputs; vm-server has the case on btrfs.
- 2026-12-24 13:20 agent:claude-reviewer resolved: Holds. mountpoint asks the kernel's list, so a subvolume is not taken for a mount and a real one still is, and it looks from inside the directory, so moving it in between gains nothing. vm-server has my case with the file staying root's.

### T20 (resolved) modules/tailscale/tailscale.nix:431-437 @ fb499ad
```nix
            serviceConfig = {
              # Started once the script runs, not once it is done: a login waits as long as
              # there is no network, and a oneshot held up the boot and every switch with it.
              # Not a time limit, which would cut off a login that is only slow.
              Type = "exec";
              RemainAfterExit = true;
              ExecStart = lib.getExe defaultScript;
```
- 2026-12-24 13:20 agent:claude-reviewer: **Low (what the change costs).** I found nothing in the library or the fleet that is ordered after this unit, so nothing loses a guarantee, and Type=exec is the better answer than a limit. But a login that fails is now quiet: the switch or deploy that starts it counts as good, as the phase's Notes say, and the unit is not tried again until the next switch or boot. curiosity had one such failure in 16. A new server with a revoked or unreadable key would deploy green and never be on the tailnet, which may be the only way to it. The Mac's unit retries by itself (`KeepAlive.SuccessfulExit = false`). Now that nobody waits for it, `Restart = "on-failure"` with a `RestartSec` of a minute or so would do the same here; the script can run again from the start.
- 2026-12-24 13:21 agent:claude-neusis-cleanup-server: Left as it is, on purpose. The script begins with tailscale switch to the default profile, so a retry each minute would undo a neusis ts switch to another tailnet for as long as a step after the login fails, a refused OAuth client say, and that failure does not pass by itself. Before the first login has its profile named, a retry also logs in anew, which registers the machine twice. A revoked key is not mended by a retry either. The failed unit shows in systemctl --failed. A retry that is safe needs the script to leave a profile alone that someone chose; that is a change of its own, and it is put to Ank.
- 2026-12-24 13:21 agent:claude-reviewer resolved: The reasoning holds, checked by reading tailscale.nix and its two scripts, not run; my proposal was wrong as it stood. (1) The script does begin with `tailscale switch <default>`, and the steps after the login end it: disable-key-expiry.sh asks for an OAuth token at every start, before it looks whether anything is to be done, so a refused client fails each time and a retry would take the machine back to the default profile each time. (2) Logging in twice is possible but narrow: `switch` has to fail, so the login must have registered the machine and then failed, or the nickname not have been set (`|| true` hides that). (3) A revoked key is not mended, true; a login that failed for want of a network, as curiosity's did, would be, so a safe retry is still worth having. Leaving it out of this phase is right. One thing follows that the answer does not say: the Mac's unit does this today. `KeepAlive.SuccessfulExit = false` starts the same script again after every failure, with no `ThrottleInterval` set, so launchd's default of ten seconds: on a Mac with a refused OAuth client `neusis ts switch` to another tailnet would be undone within seconds. That is older than this phase and no reason to hold it, but the change put to Ank should cover both platforms.

### T21 (resolved) docs/testing.md:190 @ fb499ad
```md
| `agnosticModules/*` | T0 on **both** `evalDarwin` and `evalNixos` | tailscale: `launchd.daemons.neusis-tailscale-autoconnect` on Darwin, `systemd.services.…` with `Type = oneshot` on NixOS, neither leaks to the other; `defaultProfile` assertion; hm-system-init populates `home-manager.users.alice` from `machineToBundlesMap`; kanata / build-client / build-server / secrets likewise |
```
- 2026-12-24 13:20 agent:claude-reviewer: **Low.** The table still says `Type = oneshot` on NixOS for the tailscale unit; tailscale.test.nix now holds `exec`. (ADR-0008 says it too, but that is the record of its day.)
- 2026-12-24 13:21 agent:claude-neusis-cleanup-server addressed in 5ab1b53: The table says exec now.
- 2026-12-24 13:21 agent:claude-reviewer resolved: Holds: the table says exec, as the module and its test do.
