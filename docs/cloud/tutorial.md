# Cloud machines on OCI — operator runbook

How to take a neusis machine from "a file in `fleet/labs/anklab/machines/`" to a
running NixOS host on Oracle Cloud, and how to operate it afterwards.
Design and rationale: `docs/history/cloud-terranix-spec.md`; the build-out
trail with every gotcha: `docs/history/cloud-terranix-progress.md`. Everything
here was run for real against `ghost001` (2026-10-24).

## 0. The pieces

| Piece | Where | What it does |
|---|---|---|
| terranix stacks | `fleet/infra/<stack>.nix` → `nix run .#<stack>.{plan,apply,destroy,terraform}` | `oci-images` uploads/imports the base image, `oci-anklab` provisions network + instances |
| reusable terranix modules | `modules/cloud/terranix/` (`state-encryption`, `oci-provider`, `oci-network`, `oci-image`, `oci-instance`) | the OCI resources, typed by `neusis.oci.*` options |
| base image | `packages.<linux>.oci-base-image` (`modules/cloud/oci-base-image.nix`, `lib.cloud.mkOciBaseImage`) | one qcow2 per architecture, no host-specific content |
| guest profile | `nixosModules.oci-guest` | imported by the image *and* every host, so a switch keeps disk layout + bootloader |
| CLI | `neusis machine bootstrap <host>`, `neusis machine deploy <host>` | first switch (pushes the pre-generated host key) and day-2 switches |
| state | `infra/<stack>/terraform.tfstate`, encrypted client-side, committed | the only copy; the passphrase is a secret |
| operator secrets | `~/.oci/config`, `~/.oci/neusis_api_key.pem`, `~/.config/neusis/tf.env` (ank's `secrets` home bundle) | OCI API key + `TF_VAR_region`, `TF_VAR_compartment_ocid`, `TF_VAR_state_passphrase` |

Every stack command must run from the repository root (the wrapper
checks) and sources `tf.env` (or `$NEUSIS_TF_ENV`). The wrappers forward
arguments: `nix run .#oci-anklab.plan -- -detailed-exitcode`.

## 1. One-time account setup

Done once per tenancy, by hand in the console.

**Account.** Note the home region (console → profile → tenancy): Always Free A1 capacity is
only there. Upgrade to Pay-As-You-Go: Always Free tenancies have a custom-image quota of 0
(the import fails with `QuotaExceeded custom-image-count`) and reclaim A1 instances idle for 7
days; PAYG lifts both while staying inside the free A1 allowance (4 OCPUs / 24 GB, 200 GB
block storage).

**Compartment and IAM** (console → Identity & Security)

1. Compartments → create `neusis` (parent: root). Copy its OCID.
2. Domains → Default → Groups → create `neusis-admins`.
3. Users → create `neusis-tf` (no console password needed) → add to `neusis-admins`. (Or use
   your own user; a separate one is cleaner to rotate and revoke.)
4. Policies → create `neusis-tf` in the **root** compartment with:

   ```
   Allow group 'Default'/'neusis-admins' to manage all-resources in compartment neusis
   Allow group 'Default'/'neusis-admins' to inspect compartments in tenancy
   Allow group 'Default'/'neusis-admins' to inspect compute-global-image-capability-schema in tenancy
   Allow group 'Default'/'neusis-admins' to inspect backup-policies in tenancy
   ```

   Line 1 is everything the stacks create (network, instance, volumes, bucket and object,
   custom image, its capability schema). Line 2 is `ListAvailabilityDomains` (there is no
   `availability-domains` resource type; a statement naming one invalidates the whole policy).
   Line 3 is the tenancy-level global schema the image stack reads, line 4 the Oracle-defined
   `bronze` backup policy the instance stack looks up. `'Default'/` is the identity-domain
   qualifier. If a `plan` later fails with `NotAuthorizedOrNotFound`, widen lines 2 to 4, not
   line 1.

**API key** (console → `neusis-tf` → API keys → Add API key). Choose *Generate API key pair*,
download the private key, and copy the *Configuration file preview* (`user`, `fingerprint`,
`tenancy`, `region`). Keep both files out of the repo.

**Secrets**, each with `agenix edit fleet/secrets/ank/<name>.age`, then `agenix rekey`; the
home bundle delivers them:

| Secret | Holds |
|---|---|
| `ociApiKey` | the private key PEM |
| `ociConfig` | the config preview as the `[DEFAULT]` profile |
| `ociTfEnv` | `TF_VAR_compartment_ocid=…`, `TF_VAR_region=…` and `TF_VAR_state_passphrase=…` (`openssl rand -base64 32`) |

## 2. Define the machine (before anything exists)

1. Generate the host key locally and store it encrypted to the master
   identity: `fleet/secrets/bootstrap/<host>/etc/ssh/ssh_host_ed25519_key.age`
   (+ the `.pub` next to it). `hostPubkey` in the machine file is this
   public half, so `agenix rekey` prepares the host's secrets up front.
2. `fleet/labs/anklab/machines/<host>.nix`: `system`, `hostPubkey`, and a `module` that
   imports `nixosModules.oci-guest` and `nixosModules.secrets` and enables `neusis.nix`,
   `neusis.builds.client` and `neusis.tailscale`. Optionally `builder`, to build for the
   lab's other machines. Its accounts come from the lab's `access`, and the homes on it
   from each user's `homes.<host>`.
3. `agenix rekey`, then **`git add` the new `fleet/secrets/rekeyed/<host>/`
   files** — a git flake only sees tracked files; an untracked rekeyed
   dir fails eval with "Rekeyed secret … not found". This covers
   the lab's `initialHashedPassword` too: on a host that imports `secrets`,
   the lib declares it as a `rekeyFile`. Rekey *before* the first
   switch, or the seeded password never lands and the account stays
   locked (`passwd -S` → `L`; NixOS keeps an existing shadow entry when
   `users.mutableUsers = true`).
4. Verify: `nix run .#neusis-test`, `nix eval .#checks.aarch64-linux.nixos-<host>.drvPath`.

## 3. Bake and import the base image (`oci-images`)

Only needed when no image for the architecture exists yet, or you want a
newer one for *future* hosts (existing instances ignore image changes).

- The image build (`make-disk-image`) runs in a VM with virtiofsd and
  cannot run under binfmt emulation. Build it on a native builder for the
  architecture: ghost001 itself once it exists (`nix build
  .#packages.aarch64-linux.oci-base-image` offloads there), or the ad-hoc
  VM below.
- `nix run .#oci-images.plan`, then `.apply`: uploads the qcow2 to the
  `neusis-images` bucket (object `<name>-<storehash>.qcow2`, ≈70 s for
  2.6 GB) and imports it as a custom image with the Arm/UEFI capability
  schema. The image is looked up by display name later, never by OCID.

### Baking without a native builder

`make-disk-image` installs the bootloader inside `vmTools.runInLinuxVM`, whose host-side
virtiofsd must be a native binary: under binfmt (qemu-user, as on an x86_64 builder) it gets no
mount ID from `statx` ("mount ID (0) does not match expected value") and the build fails
whatever the sandbox settings. With no aarch64 Linux builder at hand, bake on a Mac with
nixpkgs' ad-hoc builder VM; it needs no configuration change:

```bash
# 1. a native aarch64 VM (8 GB, 4 vCPU; key lands in ./keys, ssh on :31022)
mkdir -p ~/tmp/linux-builder && cd ~/tmp/linux-builder
QEMU_OPTS="-m 8G -smp 4" nix run nixpkgs#darwin.linux-builder   # leave running
# 2. from the repo, ship the derivation in and build it there (TCG, no KVM)
export NIX_SSHOPTS="-p 31022 -i ~/tmp/linux-builder/keys/builder_ed25519 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null"
DRV=$(nix eval --raw .#packages.aarch64-linux.oci-base-image.drvPath)
nix copy --derivation --to ssh-ng://builder@localhost "$DRV"
ssh $NIX_SSHOPTS builder@localhost "NIX_CONFIG='experimental-features = nix-command' \
  nix build --option system-features kvm --no-link --print-out-paths '$DRV^out'"
# 3. bring the output back (unsigned; ank is a trusted user on rogue)
nix copy --no-check-sigs --from ssh-ng://builder@localhost <printed out path>
```

Afterwards `nix build .#packages.aarch64-linux.oci-base-image` resolves to the store path
without rebuilding, and `nix run .#oci-images.apply` uses it. About 10 minutes end to end on an
M3 Max; the result is a 2.6 GB qcow2 with an 8 GiB virtual disk.

## 4. Provision (`oci-anklab`)

1. Declare the network and the instance in `fleet/infra/oci-anklab.nix`
   (`neusis.oci.network.<n>`, `neusis.oci.instances.<host>` bound to
   `self.neusis.machines.<host>`; shape must match the machine's
   architecture — an assertion checks).
2. `nix run .#oci-anklab.plan` → read it (look for `-/+ replace` on
   instances) → `nix run .#oci-anklab.apply`. ≈1 min for an A1 instance.
3. IPs: `nix run .#oci-anklab.terraform -- output -json`.
4. Commit `infra/oci-anklab/terraform.tfstate` (encrypted) with the change.

## 5. Bootstrap (first switch)

```bash
nix develop -c neusis machine bootstrap <host> \
  --stack oci-anklab --host-keys fleet/secrets/bootstrap   # from the repo root
```

Reads the IP from the stack output, waits for SSH, pushes the host key
from `fleet/secrets/bootstrap/<host>/` (decrypted with your master
identity), restarts sshd, verifies the host key, then
`nixos-rebuild switch --flake .#<host> --target-host root@<ip>` (built
locally / on the lab builders, copied over). Finish with a reboot: a
switch does not change the kernel hostname, so until then the host still
calls itself `oci-base` (and tailscale would register that name).

Smoke check afterwards: `tailscale status` shows the host under its own
name, `/run/agenix/` holds its secrets, `systemctl --failed` is empty,
`nixos-version` matches the flake revision, `passwd -S <user>` → `P`.

## 6. Day 2

- **OS change** (the common case): edit, then
  `nix develop -c neusis machine deploy <host>` (over the tailnet; `--target
  root@<public-ip>` works too). No terranix involved.
- **Infra change** (rules, volumes, shape): `plan` → review → `apply`,
  commit the state.
- **Drift check**: `nix run .#<stack>.plan -- -detailed-exitcode`; exit 0
  = no drift, 2 = changes pending, 1 = error. Read-only; safe any time.
- **Lock down**: `publicSsh = false` on the network + `apply` removes the
  TCP 22 ingress rule (propagates in a few seconds); SSH then only over
  tailscale (break-glass: the OCI serial console). Exercised on
  2026-10-24 and reverted; the default stays open (decision §12.8).
- **Data volume**: `dataVolumeGb` attaches a block volume that survives
  instance replacement. NixOS does not format it: once, `mkfs.ext4 -L
  data /dev/sdb` on the host, then mount it declaratively
  (`fileSystems."/srv"` by label with `nofail`, see `ghost001.nix`).
- **Builder**: a host with a `builder` entry is reachable by its peers
  only over a shared tailnet (rogue ↔ ghost001 over cslab). Probe through
  the daemon: `nix build --max-jobs 0 --builders 'ssh-ng://nixremote@<host>
  aarch64-linux /etc/nix/remote-build-key' --expr '<trivial derivation>'`.
- **Secrets**: `agenix edit fleet/secrets/<dir>/<n>.age`, `agenix
  rekey`, `git add` the rekeyed files, deploy.

## 7. Reprovision, rotate, decommission

- **Replace the instance** (new base image wanted, corrupted root):
  `nix run .#oci-anklab.terraform -- apply -replace=oci_core_instance.<host>`,
  then §5 again. Host key, secrets, reserved IP and data volume survive;
  no rekey. State on the root disk does not: for ghost001,
  `scripts/reprovision-ghost001.sh` saves nitya's, grafana's, ntfy's and ank's sandhi
  identity to `/srv` first, replaces the instance, bootstraps from a clean copy of a git
  ref, restores, reboots and runs the smoke checks. Run it from rogue, not from a session
  that goes through ghost001's saarthi hub. It needs the system already in rogue's store,
  built while ghost001 still exists: rogue has no other aarch64-linux builder.
- **Hosts from images before 2026-11-16** have a 249 MB ESP. GRUB copies each generation's
  ~90 MB kernel and initrd there, so it holds two and a kernel update fails to install the
  bootloader ("No space left on device"; ghost001, 2026-12-11). comin's `testing-<host>`
  branches still deploy (`switch-to-configuration test` leaves the bootloader alone). The
  fix is a reprovision from a current image (1 GiB ESP); Always Free storage stays 200 GB.
- **Rotate the host key**: new key → replace the bootstrap `.age` +
  `hostPubkey` → `agenix rekey` → bootstrap against the live host.
- **Rotate the OCI API key**: new key in the console → `agenix edit` the
  three `oci*` secrets → `agenix rekey` → `home-manager switch`.
- **Rotate the state passphrase**: OpenTofu `fallback` key provider —
  new passphrase as primary, old as fallback, `apply`, drop the fallback.
- **Decommission**: remove the instance from the stack → `plan`/`apply`
  (or `.destroy` for the whole stack); remove the machine and builder
  entries, `fleet/secrets/bootstrap/<host>/` and
  `fleet/secrets/rekeyed/<host>/`, `agenix rekey`, delete the node
  from the tailnet, log it with `yajna log`.

## 8. Consumers

A consumer takes the parts from its `neusis` input: `inputs.neusis.terranixModules.*`,
`inputs.neusis.nixosModules.oci-guest`, and `inputs.neusis.neusis.lib.cloud.mkOciBaseImage`
and `.mkValidateCheck`. Import `flakeModules.terranix` for the stack runner (OpenTofu with
the pinned providers, the repo-root guard and the `tf.env` sourcing; it brings terranix
itself), then write `perSystem.terranix.terranixConfigurations.<stack>.modules` as
`fleet/infra/oci-anklab.nix` does.

## 9. Public hostnames via Cloudflare Tunnel (`cloudflare-leoank`)

Services on a cloud host get a public `*.leoank.me` name without opening
any inbound port: the host runs `cloudflared` for a tunnel whose ingress
rules are managed remotely, both declared in the `cloudflare-leoank`
stack. Adding a service is one attribute + `apply`; the host config does
not change.

```nix
# fleet/infra/cloudflare-leoank.nix
neusis.cloudflare.tunnels.ghost001.services.whoami = {
  hostname = "whoami.leoank.me";          # must fall under neusis.cloudflare.zones
  service = "http://localhost:8080";      # the origin as seen on ghost001
  # originRequest.no_tls_verify = true;   # extra origin_request settings
};
```

Each service becomes an ingress rule (ordered, with a `http_status:404`
catch-all last) and a proxied CNAME `<hostname> → <tunnel-id>.cfargotunnel.com`
in the zone the hostname falls under (longest declared zone wins; a
hostname outside every zone fails an assertion at eval).

**Secrets (one-time):**

1. In the operator tf.env (`agenix edit fleet/secrets/ank/ociTfEnv.age`,
   then `agenix rekey` + `home-manager switch`), add
   `TF_VAR_cloudflare_api_token=…` — an API token with *Zone › Zone › Read*
   and *Zone › DNS › Edit* on leoank.me plus *Account › Cloudflare Tunnel ›
   Edit* — and `TF_VAR_cloudflare_account_id=…` (dashboard → account
   overview).
2. `nix run .#cloudflare-leoank.plan` → `.apply` creates the tunnel (and
   the records, once services exist). Commit `infra/cloudflare-leoank/terraform.tfstate`.
3. The host's tunnel token, from the stack into an agenix secret without
   touching the terminal:

   ```bash
   nix run .#cloudflare-leoank.terraform -- output -raw tunnel_token_ghost001 > /tmp/t \
     && agenix edit -i /tmp/t fleet/secrets/ank/cfTunnelGhost001.age && rm -f /tmp/t
   agenix rekey && git add fleet/secrets/rekeyed
   nix develop -c neusis machine deploy ghost001
   ```
   (`cfTunnelGhost001.age` holds a placeholder until then, so the config
   evaluates; the `cloudflared-tunnel` unit just restarts until the real
   token lands.)

Afterwards `systemctl status cloudflared-tunnel` on the host shows the
connector registered, and the Zero Trust dashboard lists the tunnel as
healthy. Day 2: edit services → `plan`/`apply`; rotating the token means
rotating the tunnel (`apply -replace=cloudflare_zero_trust_tunnel_cloudflared.ghost001`)
and repeating step 3.
