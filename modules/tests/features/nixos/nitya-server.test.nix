# Tests for rebelfleet.nitya.server: it turns on nitya's server with the
# leoank auth key, the delegate key and the Google client as systemd credentials from the
# three nitya agenix secrets. agenix is stubbed (the machine test exercises it with agenix present).
{ self, ... }:
{
  perSystem =
    { lib, ... }:
    let
      t = self.neusis.lib.tests;
      stubAgenix =
        { lib, ... }:
        {
          options.age.secrets = lib.mkOption {
            default = { };
            type = lib.types.attrsOf (
              lib.types.submodule (
                { name, ... }:
                {
                  options = {
                    rekeyFile = lib.mkOption { type = lib.types.path; };
                    path = lib.mkOption {
                      type = lib.types.str;
                      default = "/run/agenix/${name}";
                    };
                  };
                }
              )
            );
          };
          # the three secrets a machine defines (ghost001 does)
          config.age.secrets =
            lib.genAttrs
              [
                "nityaServerTsAuthKey"
                "nityaDelegateKey"
                "nityaGoogleClient"
              ]
              (_: {
                rekeyFile = ./nitya-server.test.nix;
              });
        };
      cfg = t.evalNixos {
        system = "aarch64-linux";
        modules = [
          stubAgenix
          self.neusis.modules.nixos.nitya
          { rebelfleet.nitya.server.enable = true; }
        ];
      };
      s = cfg.systemd.services.nitya-server.serviceConfig;
    in
    {
      tests.fleet-nitya-server = {
        test-wires-server-to-agenix-secrets = {
          expr = {
            on = cfg.services.nitya-server.enable;
            creds = s.LoadCredential;
            user = s.User;
            state = s.StateDirectory;
            flags =
              let
                e = builtins.unsafeDiscardStringContext s.ExecStart;
              in
              lib.hasInfix "--hostname nitya --port 7300 " e
              && lib.hasSuffix "--authkey-file %d/authkey --delegate-key %d/delegate-key --google-client %d/google-client" e;
            admin = builtins.any (p: (p.name or "") == "nitya-admin") cfg.environment.systemPackages;
          };
          expected = {
            on = true;
            creds = [
              "authkey:/run/agenix/nityaServerTsAuthKey"
              "delegate-key:/run/agenix/nityaDelegateKey"
              "google-client:/run/agenix/nityaGoogleClient"
            ];
            user = "nitya";
            state = "nitya";
            flags = true;
            admin = true;
          };
        };
      };
    };
}
