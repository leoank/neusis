# `rebelfleet.nitya.server`: nitya's server (nitya ADR-0016), wired for ank's fleet (NixOS).
#
# The service comes from the nitya flake (`nixosModules.server`; the input is declared in
# fleet/fleet/nitya/token-probe.nix). It joins anklab's leoank tailnet as `nitya`
# (port 7300 there, nothing on the host) and keeps its state in /var/lib/nitya. The
# leoank auth key, nitya's sync-delegate key and Google's OAuth client (with which it
# syncs Google calendars, nitya ADR-0018) reach it as systemd credentials from agenix. A
# machine that enables it defines the three
# `age.secrets.nitya*` secrets below (fleet/labs/anklab/machines/ghost001.nix does). Admin commands:
# `nitya-admin enroll-code --account ank`, `nitya-admin devices`, `nitya-admin revoke N`.
{ inputs, ... }:
{
  flake.neusis.modules.nixos.nitya =
    { config, lib, ... }:
    {
      imports = [ inputs.nitya.nixosModules.server ];

      options.rebelfleet.nitya.server.enable = lib.mkEnableOption "nitya's server on the leoank tailnet";

      config.services.nitya-server = lib.mkIf config.rebelfleet.nitya.server.enable {
        enable = true;
        authKeyFile = config.age.secrets.nityaServerTsAuthKey.path;
        delegateKeyFile = config.age.secrets.nityaDelegateKey.path;
        googleClientFile = config.age.secrets.nityaGoogleClient.path;
      };
    };
}
