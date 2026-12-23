# Pins the trusted commit signers of ank's three labs (_ank.nix):
# ank's signing key, read from his public key file without its comment,
# and the CI bot's, under its commit address.
{ self, ... }:
{
  perSystem =
    { lib, ... }:
    {
      tests.labs-signers = {
        test-every-lab-has-the-same-two = {
          expr = lib.mapAttrs (_: l: self.neusis.lib.autoUpdate.allowedSigners l.signers) self.neusis.labs;
          expected = lib.genAttrs [ "anklab" "cslab" "lmb" ] (_: ''
            ank@leoank.me namespaces="git" ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFH40XzfXPtcTwJ8FHxHXCaEteylFOwtuw5TaY5CZ5NS
            349938074+neusis-auto-updates-ci-bot[bot]@users.noreply.github.com namespaces="git" ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFLdFoEW0iv7jNftCkoEUdJR5nujWkLjpu+WqZg5UZ6B
          '');
        };
      };
    };
}
