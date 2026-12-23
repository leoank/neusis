# Tests for neusis.tailscale.admin: the three programs of someone who administers tailnets, for
# the profiles given, with their files where the options say.
{ self, ... }:
{
  tests =
    { t, lib, ... }:
    let
      home = t.eval.home {
        modules = [
          self.homeModules.tailscale
          self.homeModules.secrets
          {
            neusis.secrets = {
              enable = true;
              storageBaseDir = /tmp/consumer/secrets/rekeyed;
              userPubkey = t.fixtures.hostPubkey;
              masterIdentities = [
                {
                  identity = "/home/alice/.ssh/id_ed25519";
                  pubkey = t.fixtures.hostPubkey;
                }
              ];
            };
            neusis.tailscale.admin = {
              enable = true;
              profiles = [
                "work"
                "home"
              ];
              secretsDir = "secrets/lab";
            };
          }
        ];
      };
      program = name: lib.findFirst (p: lib.getName p == name) null home.home.packages;
      has = name: s: lib.hasInfix s (builtins.unsafeDiscardStringContext (program name).text);
    in
    {
      test-the-programs-know-the-profiles-and-the-files = {
        expr = {
          usage = lib.genAttrs [ "neusis-ts-authkey" "neusis-ts-routes" "neusis-ts-devices" ] (
            name: has name "usage: ${name} <work|home>"
          );
          clients = has "neusis-ts-devices" "/.config/tailscale-admin/\${profile}TsClientId";
          key = has "neusis-ts-authkey" "$root/secrets/lab/\${profile}TsAuthKey.age";
          encryptedTo = has "neusis-ts-authkey" t.fixtures.hostPubkey;
          failed = t.failedAssertions home;
        };
        expected = {
          usage = {
            neusis-ts-authkey = true;
            neusis-ts-routes = true;
            neusis-ts-devices = true;
          };
          clients = true;
          key = true;
          encryptedTo = true;
          failed = [ ];
        };
      };
    };
}
