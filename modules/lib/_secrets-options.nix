# What the system and the home `secrets` modules both declare under `neusis.secrets`: whose key
# reads the `rekeyFile`s and where their re-encrypted copies are kept.
{ lib }:
{
  masterIdentities = lib.mkOption {
    type = lib.types.listOf lib.types.raw;
    # No default: the consumer states its own master identity, whose private half decrypts
    # every secret.
    example = lib.literalExpression ''
      [ { identity = "/Users/you/.ssh/id_ed25519"; pubkey = "ssh-ed25519 AAAA... you@host"; } ]
    '';
    description = ''
      agenix-rekey master identities: the keys that decrypt `rekeyFile`s and re-encrypt them
      per host or home on `agenix rekey`. Prefer the `{ identity; pubkey; }` form with
      `identity` as a STRING path to the private key, so it is read at rekey time on the
      operator's machine and never copied into the nix store.
    '';
  };

  storageBaseDir = lib.mkOption {
    type = lib.types.path;
    example = lib.literalExpression "../secrets/rekeyed";
    description = ''
      Base directory of the rekeyed secrets (`storageMode = "local"`): a system's are in
      `<hostname>` under it, a home's in `hm/<username>`.

      No default: a path inside the consumer's own repo, so rekeyed outputs land in their
      tree (a default would point into neusis's source).
    '';
  };
}
