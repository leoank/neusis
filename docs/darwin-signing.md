# Stable code signatures on darwin

macOS keeps a privacy grant (Input Monitoring, Local Network, …) per program, keyed by its
code signature. Nix builds are ad-hoc signed, so every rebuild is a new program to macOS and
the grant is lost. [ADR-0022](decisions/ADR-0022-stable-darwin-code-signing-from-agenix-keys.md)
fixes this by running such programs from a copy signed with a fixed, self-signed identity
whose key lives in agenix. A grant given once then survives rebuilds.

## How it works

A module registers the program it runs in `neusis.signing.programs.<name>`
([ADR-0033](decisions/ADR-0033-one-signing-job-per-scope-with-a-registry-of-programs.md)) and
runs the signed copy, `neusis.signing.programs.<name>.path`, or `.launcher`, a `bin/<name>`
that runs the copy (the store build before the first signing). There are two scopes, each
with its key, set once, and one launchd job:

| Scope | Module | Key | Job | Log |
|---|---|---|---|---|
| the system's daemons | `signing/system.nix` | `neusisCodesignSystem`, root-only | `org.neusis.sign` | `/Library/Logs/neusis-sign.log` |
| a home's agents | `signing/home.nix` | the home's, ank's `neusisCodesignAnk` | `org.nix-community.home.neusis-sign` | `~/Library/Logs/neusis-sign.log` |

The job is not an activation step: nix-darwin's agenix decrypts secrets in its own launchd
job, beside activation, so the key may appear a moment later. Its script names every
program, so a new build of any of them reloads the job. For each program it signs with
`rcodesign` from the PEM key and certificate into `<dir>/<identifier>/<name>`, only when the
store program changed (a stamp beside the copy), then reloads the program's `restart` jobs
onto the copy (bootout and bootstrap, bounded). It never fails a switch: with no key it keeps
the previous signed copy, or runs the program unsigned, and warns in the log. The step itself
is `neusis.lib.darwinSigning.mkSignScript` (`modules/signing/lib.nix`).

Programs signed on rogue:

| Program | Runs as | Grant | Registered by | Key |
|---|---|---|---|---|
| kanata | root daemon | Input Monitoring, Accessibility | `neusis.kanata.darwin.signing` | system |
| comin | root daemon | App Management | `neusis.auto-update.darwin.signing` | system |
| saarthi's node | ank's agent | Local Network | the `saarthi-node-secrets` bundle (`fleet/users/ank/services/saarthi.nix`) | ank's |
| sandhi | ank's agent | Local Network | the `sandhi` bundle (`fleet/users/ank/services/sandhi.nix`) | ank's |
| deskflow-core | ank's agent | Accessibility | `neusis.deskflow.darwin.signing` (`fleet/users/ank/services/deskflow.nix`) | ank's |

## Sign another program

```nix
neusis.signing.programs.<name> = lib.mkIf config.neusis.signing.enable {   # a home; a system module checks its own option
  identifier = "dev.leoank.<name>";        # fixed once: the grant is tied to it
  program = lib.getExe pkgs.<package>;    # the real binary, not a wrapper script
  restart = [ "org.nix-community.home.<agent>" ];
};
# and run config.neusis.signing.programs.<name>.path (or .launcher) instead of the store binary
```

Grant the copy once after the first switch; later builds keep the grant.

Sign the binary the process runs, not a wrapper in front of it. comin's and nixpkgs'
deskflow `deskflow-core` are wrappers that set the environment and exec the real binary
(`.comin-wrapped`, `.deskflow-core-wrapped`); macOS sees that one. The modules sign it and
start it themselves with the same environment.

launchd must start the signed copy itself, as kanata's daemon does. macOS judges the grant
on the program launchd starts: deskflow started through a bash launcher that exec'd the
signed copy stayed untrusted with the copy granted Accessibility, and the same copy
started directly by launchd was trusted (2026-12-09). saarthi's node still starts through
`/bin/sh` and bash (its module builds the command); its Local Network dialog named saarthi,
but whether that grant holds is EXP-20261207-spatnj.

## Create the system signing key (once)

The key for system daemons is root-only on the machine. Create it from the neusis checkout;
the private key goes straight into agenix and is never committed in plaintext:

```bash
d=$(mktemp -d)
nix shell nixpkgs#openssl -c openssl req -x509 -newkey rsa:2048 -nodes -days 7300 \
  -keyout "$d/key.pem" -out fleet/secrets/common/neusisCodesignSystem.crt \
  -subj "/CN=neusis-codesign-system" \
  -addext "keyUsage=critical,digitalSignature" \
  -addext "extendedKeyUsage=critical,codeSigning" \
  -addext "basicConstraints=critical,CA:false"
nix develop -c agenix edit -i "$d/key.pem" fleet/secrets/common/neusisCodesignSystem.age
rm -rf "$d"
```

The certificate (`neusisCodesignSystem.crt`) is public and is committed. Its root hash is
part of every grant, so replacing it costs one re-grant per program.

## Turn it on for a machine

```nix
age.secrets.neusisCodesignSystem.rekeyFile = ../secrets/common/neusisCodesignSystem.age;
neusis.signing = {
  keyFile = config.age.secrets.neusisCodesignSystem.path;
  certFile = ../secrets/common/neusisCodesignSystem.crt;
};
neusis.kanata.darwin.signing.enable = true;
```

Then `agenix rekey -a`, commit, and switch.

## Grant once, then check

1. The job's log is `/Library/Logs/neusis-sign.log`; after the switch it says
   `signed /nix/store/…-kanata-…/bin/kanata`.
2. `codesign -d -r- "/Library/Application Support/neusis/signed/dev.leoank.kanata/kanata"`
   shows `identifier "dev.leoank.kanata" and certificate root = H"…"`, with no cdhash.
3. System Settings → Privacy & Security → Input Monitoring: remove any old kanata entry, add
   the signed copy above (⇧⌘G for the path). The same under Accessibility, which kanata needs
   since 1.12: without it, it ends at every start and says so in
   `/Library/Logs/kanata-default.err.log`. Then
   `sudo launchctl kickstart -k system/org.nixos.kanata-default`.
4. After the next kanata rebuild the keys keep working with no trip to System Settings.

## saarthi's node (ank's key)

The node is ank's launchd agent, so it is signed by his home's job with a home secret,
`neusisCodesignAnk` (ADR-0022: any process of ank's can read it, which is accepted for Local
Network but not for kanata's Input Monitoring; the `secrets` bundle sets it as the home's
key). The job signs `saarthi-node` as `dev.leoank.saarthi` into
`~/Library/Application Support/neusis/signed/dev.leoank.saarthi/saarthi-node` and reloads the
node. `services.saarthi-node.package` holds the registered program's launcher as
`bin/saarthi-node`, so the node and the shell holder run the signed copy.

Create the key once, from the neusis checkout (the same recipe as the system key, with a
home secret; the private key goes straight into agenix):

```bash
d=$(mktemp -d)
nix shell nixpkgs#openssl -c openssl req -x509 -newkey rsa:2048 -nodes -days 7300 \
  -keyout "$d/key.pem" -out fleet/secrets/ank/neusisCodesignAnk.crt \
  -subj "/CN=neusis-codesign-ank" \
  -addext "keyUsage=critical,digitalSignature" \
  -addext "extendedKeyUsage=critical,codeSigning" \
  -addext "basicConstraints=critical,CA:false"
nix develop -c agenix edit -i "$d/key.pem" fleet/secrets/ank/neusisCodesignAnk.age
rm -rf "$d"
nix develop -c agenix rekey -a
```

Then switch. Check:

1. `~/Library/Logs/neusis-sign.log` says `signed /nix/store/…-saarthi-…/bin/saarthi-node`.
2. `codesign -d -r- ~/Library/Application\ Support/neusis/signed/dev.leoank.saarthi/saarthi-node`
   shows `identifier "dev.leoank.saarthi" and certificate root = H"…"`.
3. If macOS asks for Local Network, allow it once. After the next saarthi update it should
   not ask again (EXP-20261207-spatnj in the notebook).

## comin (App Management)

home-manager copies GUI apps into `~/Applications/Home Manager Apps`. Once an app there has
run, macOS locks it, and only a process with App Management may change it; comin's root
daemon has none, so a deploy that updated an opened app failed in the copy (2026-12-08).
With `neusis.auto-update.darwin.signing`, the system's signing job signs comin as
`dev.leoank.comin` into `/Library/Application Support/neusis/signed/dev.leoank.comin/comin`,
and comin's daemon starts that copy directly, with the git config and PATH comin's wrapper
would set; after signing a new build the job reloads comin onto it.

Grant it once: System Settings → Privacy & Security → App Management, `+`, ⇧⌘G, the path
above. The log is `/Library/Logs/neusis-sign.log`. Whether the grant covers the copy that
comin's activation runs, and survives comin updates, is EXP-20261209-0daxns.

## deskflow-core (Accessibility)

With `neusis.deskflow.darwin.signing`, deskflow-core comes from nixpkgs instead of the
cask's app (unnotarized, which Gatekeeper refused on 2026-12-08). The home's signing job
signs `.deskflow-core-wrapped` as `dev.leoank.deskflow` into
`~/Library/Application Support/neusis/signed/dev.leoank.deskflow/deskflow-core` and reloads
the service, which starts that copy directly with the wrapper's QT_PLUGIN_PATH. Grant that path Accessibility once; the log is
`~/Library/Logs/neusis-sign.log`.

## sandhi (Local Network)

sandhi's agent (`sandhi up`) talks to peers on the local network, and every sandhi build
asked for Local Network again. The `sandhi` bundle registers it as `dev.leoank.sandhi`;
`services.sandhi.package` is its launcher, so the agent and ssh's `ProxyCommand sandhi connect`
run `~/Library/Application Support/neusis/signed/dev.leoank.sandhi/sandhi`, and the job reloads
the agent onto each new copy. Allow Local Network once after the first switch.
