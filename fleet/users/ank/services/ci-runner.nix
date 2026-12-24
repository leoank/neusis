# The fleet's CI on ank's machines (Ank, 2026-12-24; neusis ADR-0054): GitHub's runner for
# rebelfleet, which is private, as a service of his account. spirit runs the tests, the sparks and
# curiosity build the aarch64-linux systems, and rogue its own while it is awake. Not ghost001, and
# not oppy or karkinos.
#
# A machine takes jobs once it is registered, by hand (`neusis runner --help`):
#
#   gh api -X POST repos/leoank/rebelfleet/actions/runners/registration-token --jq .token |
#     ssh spirit neusis runner register
#
# on a spark `ssh lgspark1 "~/.neusis/hosts/lgspark1/bin/launcher -c 'neusis runner register'"`.
#
# A job can read what the account can. Only ank and the bot push to rebelfleet; the jobs that hold
# the bot's keys do not run here but on GitHub's own runners, since others administer spirit.
{ ... }:
{
  flake.neusis.users.ank.bundles.ci-runner = {
    neusis.runner = {
      enable = true;
      url = "https://github.com/leoank/rebelfleet";
    };
  };
}
