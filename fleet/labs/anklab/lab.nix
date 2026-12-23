# anklab: the machines whose systems are ank's own. Each is in machines/<host>.nix.
{ lib, ... }:
let
  # A tailnet's secrets are in secrets/anklab/, named after its profile: `<profile>TsAuthKey` to
  # join, and an OAuth client of that tailnet for the hostname force-claim and the non-expiring
  # key. Where the tailnet has a client limited to devices:core, `<profile>DeviceTsClientId` /
  # `<profile>DeviceTsClientSecret`, the machines use that one; the all-permission
  # `<profile>TsClientId` / `<profile>TsClientSecret` are for rogue only (rogue.nix). Edit with
  # `agenix edit fleet/secrets/anklab/<name>.age`, then `agenix rekey`.
  tailnet = profile: client: {
    authKeyFile = ../../secrets/anklab + "/${profile}TsAuthKey.age";
    clientIdFile = ../../secrets/anklab + "/${profile}${client}TsClientId.age";
    clientSecretFile = ../../secrets/anklab + "/${profile}${client}TsClientSecret.age";
    # the subnet routes (runxi's lab networks) reach every machine
    acceptRoutes = true;
  };
in
{
  flake.neusis.labs.anklab = lib.recursiveUpdate (import ../_ank.nix { inherit lib; }) {
    # Deploy groups (docs/auto-update-spec.md §4). A group's machines follow `deploy/<group>`,
    # which CI fast-forwards to a commit on main once the shared gates and the group's own
    # builds pass. `stable` only receives commits `canary` has run for a day. rogue, the machine
    # watched most closely, is the canary; the server ghost001 only gets what rogue has run for
    # a day. curiosity follows canary too, but CI neither builds nor gates it.
    deployGroups = {
      # the branches from before a lab was in their name
      canary.branch = "deploy/canary";
      stable = {
        branch = "deploy/stable";
        after = "canary";
        soakHours = 24;
      };
    };

    # Failures only: success pings go to ntfy, which does not exist yet
    # (docs/auto-update-spec.md §6.4).
    notify = {
      environmentFile = ../../secrets/common/auto-update-notify.age;
      emailFrom = "ghcibot@leoank.me";
      emailTo = [ "leoank98@gmail.com" ];
    };

    builds = {
      keyFile = ../../secrets/common/remote-build-key.age;
      publicKeyFile = ../../secrets/common/remote-build.pub;
      from = [
        "anklab"
        "cslab"
        "lmb"
      ];
    };

    # Named after their tailnets: `runxi` (runxi-shen.github, CSLab's current tailnet, which ank
    # may join), `leoank` (ank's own, also where the saarthi hub and nodes meet) and `shntnu`
    # (shntnu.github, CSLab's previous tailnet, kept while machines move off it).
    tailnets = {
      runxi = tailnet "runxi" "Device" // {
        default = true;
      };
      leoank = tailnet "leoank" "Device";
      # the tailnet's only client
      shntnu = tailnet "shntnu" "";
    };
  };
}
