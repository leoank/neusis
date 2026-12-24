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
      program = name: home.xdg.configFile."neusis/ts/${name}".source;
      has = name: s: lib.hasInfix s (builtins.unsafeDiscardStringContext (program name).text);
    in
    {
      test-the-programs-know-the-profiles-and-the-files = {
        expr = {
          usage = lib.genAttrs [ "authkey" "routes" "devices" ] (
            name: has name "usage: neusis ts ${name} <work|home>"
          );
          clients = has "devices" "/.config/tailscale-admin/\${profile}TsClientId";
          key = has "authkey" "$root/secrets/lab/\${profile}TsAuthKey.age";
          encryptedTo = has "authkey" t.fixtures.hostPubkey;
          # the block the live policies have, whatever the command is called
          marker = has "routes" "// neusis-ts-routes $router begin";
          onPath = map (n: t.hasPkg n home.home.packages) [
            "neusis"
            "neusis-ts"
          ];
          failed = t.failedAssertions home;
        };
        expected = {
          usage = {
            authkey = true;
            routes = true;
            devices = true;
          };
          clients = true;
          key = true;
          encryptedTo = true;
          marker = true;
          onPath = [
            true
            true
          ];
          failed = [ ];
        };
      };
    };
}
