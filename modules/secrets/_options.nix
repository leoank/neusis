# What the system and the home `secrets` modules both declare under `neusis.secrets`: whose key
# reads the `rekeyFile`s and where their re-encrypted copies are kept. `lab` is the machine's lab
# (`config.neusis.lab`) or null; with no lab, or one without secrets, both must be set.
{ lib, lab }:
let
  # Decided in the value, not in whether there is a `default`: the options must not depend on
  # `config`.
  fromLab = field: option: {
    default =
      if lab != null && lab.secrets != null then
        lab.secrets.${field}
      else
        throw "neusis.secrets.${option}: not set, and there is no lab with `secrets` to take it from";
    defaultText = lib.literalMD "the lab's `secrets.${field}`";
  };
in
{
  masterIdentities = lib.mkOption (
    fromLab "masterIdentities" "masterIdentities"
    // {
      type = lib.types.listOf lib.types.raw;
      example = lib.literalExpression ''
        [ { identity = "/Users/you/.ssh/id_ed25519"; pubkey = "ssh-ed25519 AAAA... you@host"; } ]
      '';
      description = ''
        agenix-rekey master identities: the keys that decrypt `rekeyFile`s and re-encrypt them
        per host or home on `agenix rekey`. Prefer the `{ identity; pubkey; }` form with
        `identity` as a STRING path to the private key, so it is read at rekey time on the
        operator's machine and never copied into the nix store.
      '';
    }
  );

  storageBaseDir = lib.mkOption (
    fromLab "rekeyedDir" "storageBaseDir"
    // {
      type = lib.types.path;
      example = lib.literalExpression "../secrets/rekeyed";
      description = ''
        Base directory of the rekeyed secrets (`storageMode = "local"`): a system's are in
        `<hostname>` under it, a home's in `hm/<username>`.

        A path inside the consumer's own repo, so rekeyed outputs land in their tree.
      '';
    }
  );
}
