# Which machines run rebelfleet's CI, how many jobs at a time, and what a workflow finds them by.
{ self, ... }:
{
  tests =
    { lib, ... }:
    {
      test-who-runs-ci = {
        expr = lib.mapAttrs (
          _: h:
          let
            r = h.config.neusis.runner;
          in
          "${toString r.count} ${lib.concatStringsSep "," r.labels} ${r.name} ${r.url}"
        ) (lib.filterAttrs (_: h: h.config.neusis.runner.enable) self.homeConfigurations);
        expected =
          let
            of =
              count: system: host:
              lib.nameValuePair "ank@${host}" "${toString count} ${system} ${host} https://github.com/leoank/rebelfleet";
          in
          lib.listToAttrs [
            (of 3 "x86_64-linux" "spirit")
            (of 1 "aarch64-linux" "lgspark1")
            (of 1 "aarch64-linux" "lgspark3")
            (of 1 "aarch64-linux" "lgspark4")
            (of 1 "aarch64-linux" "lgspark5")
            (of 1 "aarch64-linux" "curiosity")
            (of 1 "aarch64-darwin" "rogue")
          ];
      };
    };
}
