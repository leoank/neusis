# What is wrong with a flake's `flake.neusis`: errors, which also stop its configurations from
# being built (_build.nix), and warnings, which only `neusis repo doctor` shows. Everything here is
# seen by evaluating, so nothing outside reads the flake's files.
{ ... }:
{
  self,
  inputs,
  lib,
  ...
}:
let
  cfg = self.neusis;
  labs = self.neusis.lib.labs;
  item = severity: where: message: { inherit severity where message; };

  isDarwin = m: lib.hasSuffix "darwin" m.system;
  usernames = lib.mapAttrsToList (_: u: u.username) cfg.users;

  # An ssh public key, and not the run of A's a scaffold leaves for one.
  isKey = key: builtins.match "(ssh|ecdsa|sk)-[a-z0-9@.-]+ [A-Za-z0-9+/]{40,}=*( .*)?" key != null;
  isPlaceholder = key: builtins.match ".*A{30}.*" key != null;
  # as text or read from a file, which ends in a newline
  keyProblem =
    text:
    let
      key = lib.trim text;
    in
    if !isKey key then
      "is not an SSH public key"
    else if isPlaceholder key then
      "is a placeholder"
    else
      null;

  ofLab =
    name: l:
    map (item "error" "labs.${name}") (labs.problemsIn name)
    ++ lib.optional (l.deployGroups != { } && l.signers == [ ]) (
      item "warning" "labs.${name}.signers"
        "nobody: machines and homes that update themselves deploy any commit on their branch"
    )
    ++ lib.concatMap (
      master:
      let
        problem = keyProblem master.pubkey;
      in
      lib.optional (lib.hasPrefix "ssh-" (master.pubkey or "") && problem != null) (
        item "warning" "labs.${name}.secrets.masterIdentities"
          "the public key of `${toString master.identity}` ${problem}: no secret can be read back"
      )
    ) (if l.secrets == null then [ ] else l.secrets.masterIdentities);

  ofMachine =
    name: m:
    let
      problem = keyProblem m.hostPubkey;
      at = "labs.${m.lab}.machines.${name}";
    in
    lib.optional (problem != null) (
      item "warning" "${at}.hostPubkey"
        "${problem}: put the machine's own (`ssh-keyscan -t ed25519 ${name}`), which its secrets are encrypted to"
    )
    ++ lib.optional (isDarwin m && m.manage == "system" && !(inputs ? darwin)) (
      item "error" at "is nix-darwin, and the flake has no input `darwin`"
    )
    ++ lib.optional (m.primaryUser != null && !(lib.elem m.primaryUser usernames)) (
      item "warning" "${at}.primaryUser" "`${m.primaryUser}` is no user of flake.neusis.users"
    );

  ofUser =
    name: u:
    let
      at = "users.${name}";
      bound = lib.any (l: lib.any (b: lib.elem name b.users) l.access.bindings) (lib.attrValues cfg.labs);
    in
    map (host: item "error" "${at}.homes" "names the machine `${host}`, which no lab has") (
      lib.subtractLists (lib.attrNames cfg.machines) (lib.attrNames u.homes)
    )
    ++ lib.optional (u.homes != { } && !(inputs ? home-manager)) (
      item "error" "${at}.homes" "needs home-manager, and the flake has no input `home-manager`"
    )
    ++ map (
      key: item "error" "${at}.sshKeys" "names the file `${toString key}`, which does not exist"
    ) (lib.filter (key: !(builtins.pathExists key)) u.sshKeys)
    ++ lib.optional (!bound && u.homes == { }) (
      item "warning" at "is in no lab's `access.bindings` and has no home: nothing is built for them"
    );
in
{
  flake.neusis.doctor =
    lib.concatLists (lib.mapAttrsToList ofLab cfg.labs)
    ++ lib.concatLists (lib.mapAttrsToList ofMachine cfg.machines)
    ++ lib.concatLists (lib.mapAttrsToList ofUser cfg.users);
}
