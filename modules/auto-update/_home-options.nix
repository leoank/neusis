# Where a standalone home that updates itself pulls from: what `neusis.auto-update` and
# `neusis.proot-home.autoUpdate` both declare. `lab` is the machine's lab (`config.neusis.lab`)
# or null, `cfg` the config of these options and `prefix` their path, for the messages.
{
  lib,
  lab,
  cfg,
  prefix,
}:
let
  unset = option: throw "${prefix}.${option}: not set, and there is no lab to take it from";
  url = if lab != null && lab.repo.url != null then lab.repo.url else unset "url";
in
{
  url = lib.mkOption {
    type = lib.types.str;
    default = url;
    defaultText = lib.literalMD "the lab's `repo.url`";
    description = "The git remote `flake` comes from, for the branches' heads and their signatures.";
  };

  flake = lib.mkOption {
    type = lib.types.str;
    default =
      let
        github = builtins.match "https://github.com/(.+)" (lib.removeSuffix ".git" cfg.url);
      in
      if github != null then "github:${lib.head github}" else unset "flake";
    defaultText = lib.literalMD "`url` as a `github:` reference";
    description = "The flake to build from, given a revision as `<flake>/<rev>` (as `github:` takes one).";
  };

  signers = lib.mkOption {
    type = lib.types.listOf (
      lib.types.submodule {
        options = {
          principal = lib.mkOption {
            type = lib.types.str;
            description = "The committer email the key signs as.";
          };
          key = lib.mkOption {
            type = lib.types.str;
            description = "`<type> <base64>` of the ssh public key.";
          };
        };
      }
    );
    default = if lab == null then [ ] else lab.signers;
    defaultText = lib.literalMD "the lab's `signers`";
    description = "Who may sign a head the home switches to (`git verify-commit`, ssh keys).";
  };
}
