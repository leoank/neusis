# ank's tailnet administration from rogue: the all-permission OAuth clients of
# the runxi and leoank tailnets (every machine's tailscale scripts use the
# devices:core clients instead), and the programs that use them
# (`neusis.tailscale.admin`).
{ ... }:
let
  profiles = [
    "runxi"
    "leoank"
  ];
in
{
  flake.neusis.users.ank.bundles.tailnet-admin =
    { config, lib, ... }:
    let
      dir = config.neusis.tailscale.admin.credentialsDir;
    in
    {
      neusis.tailscale.admin = {
        enable = true;
        inherit profiles;
        # a symlink to fleet/secrets/anklab until phase 6, so the programs do not change
        secretsDir = "modules/secrets/anklab";
      };

      age.secrets = lib.listToAttrs (
        lib.concatMap (
          p:
          map
            (
              k:
              lib.nameValuePair "${p}Ts${k}" {
                rekeyFile = ../../../secrets/anklab + "/${p}Ts${k}.age";
                path = "${dir}/${p}Ts${k}";
              }
            )
            [
              "ClientId"
              "ClientSecret"
            ]
        ) profiles
      );
    };
}
