# `neusis update` (neusis-update.sh): installed by a machine or a home that updates itself, and
# run by CI (`nix run .#neusis-update -- promote`).
#
# Its commands are programs of their own, whose rules and interface are in the header of each
# script, and which a unit or a hook calls by store path: `neusis-update.check` before a manual
# switch, `neusis-update.follow` from a home's timer or a proot home's cron tick.
{ ... }:
{
  perSystem =
    { pkgs, ... }:
    let
      program =
        name: runtimeInputs:
        pkgs.writeShellApplication {
          name = "neusis-update-${name}";
          inherit runtimeInputs;
          text = builtins.readFile ./${name}.sh;
        };
      programs = {
        check = program "check" [
          pkgs.coreutils
          pkgs.gawk
          pkgs.git
          pkgs.openssh
        ];
        follow = program "follow" [
          pkgs.git
          pkgs.openssh
          pkgs.coreutils
          pkgs.findutils
          pkgs.gawk
        ];
        promote = program "promote" [
          pkgs.coreutils
          pkgs.gawk
          pkgs.git
          pkgs.jq
          pkgs.openssh
        ];
        watch = program "watch" [ pkgs.nix-output-monitor ];
      };
    in
    {
      packages.neusis-update = pkgs.writeShellApplication {
        name = "neusis-update";
        runtimeInputs = builtins.attrValues programs;
        text = builtins.readFile ./neusis-update.sh;
        passthru = programs;
        meta.description = "Follow, check and promote the commits a fleet's machines update to";
      };
    };
}
