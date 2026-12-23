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
        secretsDir = "fleet/secrets/anklab";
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
