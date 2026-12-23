# What ank's machines share: nix as neusis sets it, the lab's builders, tailnets and update
# branch, and the binary caches they fetch from.
{
  neusis.nix.enable = true;

  # Each builds for the others and offloads to them and the lab's builders. The list is edited
  # at runtime with `neusis builders`, as the tailnets change under the builders.
  neusis.builds.server.enable = true;
  neusis.builds.client = {
    enable = true;
    runtimeFile = "/etc/nix/builders";
  };

  # anklab's tailnets, runxi first (fleet/labs/anklab/lab.nix)
  neusis.tailscale.enable = true;

  # comin follows the machine's deploy group and `testing-<host>`, deploys signed heads only and
  # emails failures (docs/auto-update-guide.md).
  neusis.auto-update.enable = true;

  nix.settings = {
    substituters = [
      "https://cache.flox.dev"
      "https://nix-community.cachix.org"
      "https://devenv.cachix.org"
      "https://nix-gaming.cachix.org"
      "https://ai.cachix.org"
      "https://numtide.cachix.org"
      "https://cache.numtide.com"
    ];
    trusted-public-keys = [
      "flox-cache-public-1:7F4OyH7ZCnFhcze3fJdfyXYLQw/aV7GEed86nQ7IsOs="
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
      "devenv.cachix.org-1:w1cLUi8dv3hnoSPGAuibQv+f9TZLr6cv/Hm9XgU50cw="
      "nix-gaming.cachix.org-1:nbjlureqMbRAxR1gJ/f3hxemL9svXaZF/Ees8vCUUs4="
      "ai.cachix.org-1:N9dzRK+alWwoKXQlnn0H6aUx0lU/mspIoz8hMvGvbbc="
      "numtide.cachix.org-1:2ps1kLBUWjxIneOy1Ik6cQjb41X0iXVXeHigGmycPPE="
      "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
    ];
  };
}
