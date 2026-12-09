# Stable code signatures on darwin

macOS keeps a privacy grant (Input Monitoring, Local Network, …) per program, keyed by its
code signature. Nix builds are ad-hoc signed, so every rebuild is a new program to macOS and
the grant is lost. [ADR-0022](decisions/ADR-0022-stable-darwin-code-signing-from-agenix-keys.md)
fixes this by running such programs from a copy signed with a fixed, self-signed identity
whose key lives in agenix. A grant given once then survives rebuilds.

The signing step is `neusis.lib.darwinSigning.mkSignScript` (`modules/lib/darwin-signing.nix`).
It runs in a launchd job of its own, because nix-darwin's agenix decrypts secrets in its
`activate-agenix` launchd daemon rather than during activation. It signs with `rcodesign`
from the PEM key and certificate, re-signs only when the store program changed, and never
fails a switch: with no key it keeps the previous signed copy, or runs the program unsigned
and warns in the job's log.

Programs using it on rogue:

| Program | Runs as | Grant | Option | Key |
|---|---|---|---|---|
| kanata | root daemon | Input Monitoring | `neusis.services.kanata.darwin.signing` | system |
| comin | root daemon | App Management | `neusis.services.auto-update.darwin.signing` | system |
| saarthi's node | ank's agent | Local Network | the `saarthi-node-secrets` bundle (`users/ank/services/saarthi.nix`) | ank's |
| deskflow-core | ank's agent | Accessibility | `neusis.deskflow.darwin.signing` (`users/ank/services/deskflow.nix`) | ank's |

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
  -keyout "$d/key.pem" -out modules/secrets/common/neusisCodesignSystem.crt \
  -subj "/CN=neusis-codesign-system" \
  -addext "keyUsage=critical,digitalSignature" \
  -addext "extendedKeyUsage=critical,codeSigning" \
  -addext "basicConstraints=critical,CA:false"
nix develop -c agenix edit -i "$d/key.pem" modules/secrets/common/neusisCodesignSystem.age
rm -rf "$d"
```

The certificate (`neusisCodesignSystem.crt`) is public and is committed. Its root hash is
part of every grant, so replacing it costs one re-grant per program.

## Turn it on for a machine

```nix
age.secrets.neusisCodesignSystem.rekeyFile = ../secrets/common/neusisCodesignSystem.age;
neusis.services.kanata.darwin.signing = {
  enable = true;
  keyFile = config.age.secrets.neusisCodesignSystem.path;
  certFile = ../secrets/common/neusisCodesignSystem.crt;
};
```

Then `agenix rekey -a`, commit, and switch.

## Grant once, then check

1. The job's log is `/Library/Logs/kanata-sign.log`; after the switch it says
   `signed /nix/store/…-kanata-…/bin/kanata`.
2. `codesign -d -r- "/Library/Application Support/neusis/signed/dev.leoank.kanata/kanata"`
   shows `identifier "dev.leoank.kanata" and certificate root = H"…"`, with no cdhash.
3. System Settings → Privacy & Security → Input Monitoring: remove any old kanata entry, add
   the signed copy above (⇧⌘G for the path), then
   `sudo launchctl kickstart -k system/org.nixos.kanata-default`.
4. After the next kanata rebuild the keys keep working with no trip to System Settings.

## saarthi's node (ank's key)

The node is ank's launchd agent, so it is signed by an agent of his with a home secret,
`neusisCodesignAnk` (ADR-0022: any process of ank's can read it, which is accepted for Local
Network but not for kanata's Input Monitoring). The agent `saarthi-sign` signs the saarthi
build as `dev.leoank.saarthi` into
`~/Library/Application Support/neusis/signed/dev.leoank.saarthi/saarthi` and restarts the
node. `services.saarthi-node.package` is a small wrapper whose `bin/saarthi` execs that copy
(the store build until the first signing), so the node, the shell holder and `saarthi` on
PATH all run the signed copy.

Create the key once, from the neusis checkout (the same recipe as the system key, with a
home secret; the private key goes straight into agenix):

```bash
d=$(mktemp -d)
nix shell nixpkgs#openssl -c openssl req -x509 -newkey rsa:2048 -nodes -days 7300 \
  -keyout "$d/key.pem" -out modules/secrets/ank/neusisCodesignAnk.crt \
  -subj "/CN=neusis-codesign-ank" \
  -addext "keyUsage=critical,digitalSignature" \
  -addext "extendedKeyUsage=critical,codeSigning" \
  -addext "basicConstraints=critical,CA:false"
nix develop -c agenix edit -i "$d/key.pem" modules/secrets/ank/neusisCodesignAnk.age
rm -rf "$d"
nix develop -c agenix rekey -a
```

Then switch. Check:

1. `~/Library/Logs/saarthi-sign.log` says `signed /nix/store/…-saarthi-…/bin/saarthi`.
2. `codesign -d -r- ~/Library/Application\ Support/neusis/signed/dev.leoank.saarthi/saarthi`
   shows `identifier "dev.leoank.saarthi" and certificate root = H"…"`.
3. If macOS asks for Local Network, allow it once. After the next saarthi update it should
   not ask again (EXP-20261207-spatnj in the notebook).

## comin (App Management)

home-manager copies GUI apps into `~/Applications/Home Manager Apps`. Once an app there has
run, macOS locks it, and only a process with App Management may change it; comin's root
daemon has none, so a deploy that updated an opened app failed in the copy (2026-12-08).
With `neusis.services.auto-update.darwin.signing`, the `comin-sign` daemon signs comin as
`dev.leoank.comin` into `/Library/Application Support/neusis/signed/dev.leoank.comin/comin`,
and comin's daemon starts that copy directly, with the git config and PATH comin's wrapper
would set; after signing a new build the job reloads comin onto it.

Grant it once: System Settings → Privacy & Security → App Management, `+`, ⇧⌘G, the path
above. The log is `/Library/Logs/comin-sign.log`. Whether the grant covers the copy that
comin's activation runs, and survives comin updates, is EXP-20261209-0daxns.

## deskflow-core (Accessibility)

With `neusis.deskflow.darwin.signing`, deskflow-core comes from nixpkgs instead of the
cask's app (unnotarized, which Gatekeeper refused on 2026-12-08). The `deskflow-sign` agent
signs `.deskflow-core-wrapped` as `dev.leoank.deskflow` into
`~/Library/Application Support/neusis/signed/dev.leoank.deskflow/deskflow-core` and reloads
the service, which starts that copy directly with the wrapper's QT_PLUGIN_PATH. Grant that path Accessibility once; the log is
`~/Library/Logs/deskflow-sign.log`.
