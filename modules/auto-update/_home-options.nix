# Where a standalone home that updates itself pulls from: what `neusis.auto-update` and
# `neusis.proot-home.autoUpdate` both declare. `lab` is the machine's lab (`config.neusis.lab`)
# or null, `host` its entry there (`config.neusis.host`) or null, `cfg` the config of these
# options and `prefix` their path, for the messages. The key to a private repository is beside
# them, in _deploy-key.nix.
{
  lib,
  lab,
  cfg,
  prefix,
  host,
}:
let
  unset = option: throw "${prefix}.${option}: not set, and there is no lab to take it from";
  url = if lab != null && lab.repo.url != null then lab.repo.url else unset "url";
  groupBranch =
    if lab == null || host == null || host.deployGroup or null == null then
      null
    else
      lab.deployGroups.${host.deployGroup}.branch;
in
{
  url = lib.mkOption {
    type = lib.types.str;
    default = url;
    defaultText = lib.literalMD "the lab's `repo.url`";
    description = "The git remote holding the flake.";
  };

  branch = lib.mkOption {
    type = lib.types.nullOr lib.types.str;
    default = groupBranch;
    defaultText = lib.literalMD "the branch of the machine's deploy group, or `null`";
    example = "deploy/canary";
    description = "The deploy branch to follow.";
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
