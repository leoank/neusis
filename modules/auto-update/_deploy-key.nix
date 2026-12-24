# How a machine or a home that updates itself reads a private repository: with one ssh key that
# may read that repository and nothing else (EXP-20261224-fmgs09). `deployKeyFile` and
# `knownHosts`, which `neusis.auto-update` and `neusis.proot-home.autoUpdate` both declare, and
# what the programs that call git are given. `age` is the config's `age`, or null without agenix.
{
  lib,
  pkgs,
  lab,
  cfg,
  age,
  prefix,
}:
let
  fromLab = lab != null && lab.repo.deployKeyFile != null;
  knownHostsFile = pkgs.writeText "neusis-known-hosts" cfg.knownHosts;
in
{
  options = {
    deployKeyFile = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default =
        if !fromLab then
          null
        else
          (age.secrets.fleetDeployKey or (throw ''
            ${prefix}.deployKeyFile: the lab's repository is private (`repo.deployKeyFile`), and there
            are no secrets here to give its key with; import neusis's `secrets` module'')
          ).path;
      defaultText = lib.literalMD "the lab's `repo.deployKeyFile`, decrypted";
      example = "/run/agenix/fleetDeployKey";
      description = ''
        For a private repository, whose `url` is then an ssh one: the private key that may read
        it, at runtime. `null` reads without a credential.
      '';
    };
    knownHosts = lib.mkOption {
      type = lib.types.lines;
      default = if lab == null then "" else lab.repo.knownHosts;
      defaultText = lib.literalMD "the lab's `repo.knownHosts`";
      description = "The host keys of `url`'s server, as in ssh's `known_hosts`, for `deployKeyFile`.";
    };
  };

  inherit knownHostsFile;

  # The lab's key as a secret, for whoever has agenix.
  secrets = lib.optionalAttrs fromLab { fleetDeployKey.rekeyFile = lab.repo.deployKeyFile; };

  # A line of shell that has git use the key and nothing of the user's: no agent, no
  # configuration. git runs the command through a shell, so a variable in the key's path, as
  # agenix's default for a home has one, is expanded there.
  gitEnvironment = lib.optionalString (cfg.deployKeyFile != null) ''
    export GIT_SSH_COMMAND=${lib.escapeShellArg "${pkgs.openssh}/bin/ssh -F /dev/null -i \"${cfg.deployKeyFile}\" -o IdentitiesOnly=yes -o IdentityAgent=none -o BatchMode=yes -o ConnectTimeout=15 -o StrictHostKeyChecking=yes -o UserKnownHostsFile=${knownHostsFile} -o GlobalKnownHostsFile=/dev/null"}
  '';
}
