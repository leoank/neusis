# The server as the fleet builds it: `nix run .#neusis-test`.
{ self, ... }:
let
  site = import ./site.nix;
in
{
  tests =
    { lib, ... }:
    let
      cfg = self.nixosConfigurations.${site.hostName}.config;
      user = name: cfg.users.users.${name};
    in
    {
      test-each-role-has-what-it-may-do = {
        expr = lib.genAttrs [ "alice" "bob" "carol" "dave" ] (
          name:
          lib.sort lib.lessThan (
            lib.filter (
              g:
              lib.elem g [
                "wheel"
                site.group.name
                "libvirtd"
                "ipmiusers"
              ]
            ) (user name).extraGroups
          )
        );
        expected = {
          alice = [
            "imaging"
            "ipmiusers"
            "libvirtd"
            "wheel"
          ];
          bob = [ "imaging" ];
          carol = [ "imaging" ];
          dave = [ ];
        };
      };

      test-who-left-is-closed = {
        expr = {
          keys = (user "carol").openssh.authorizedKeys.keyFiles;
          shell = lib.hasSuffix "/bin/nologin" (toString (user "carol").shell);
        };
        expected = {
          keys = [ ];
          shell = true;
        };
      };

      # the shared data answers no network but the cable, and the metrics only the tailnet
      test-only-ssh-answers-everywhere = {
        expr = {
          everywhere = cfg.networking.firewall.allowedTCPPorts;
          cable = cfg.networking.firewall.interfaces.${site.link.interface}.allowedTCPPorts;
          tailnet = lib.sort lib.lessThan cfg.networking.firewall.interfaces.tailscale0.allowedTCPPorts;
        };
        expected = {
          everywhere = [ 22 ];
          cable = [ 2049 ];
          tailnet = [
            9100
            9134
            9290
            9835
          ];
        };
      };
    };
}
