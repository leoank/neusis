# Tests for flake.homeModules.supercharged-git
# (neusis.supercharged-git.tools.mergiraf), through the umbrella.
{ self, ... }:
{
  tests =
    {
      t,
      lib,
      pkgs,
      ...
    }:
    let
      f = t.fixtures;

      withTool =
        extra:
        t.eval.home {
          modules = [
            self.homeModules.supercharged-git
            f.gitIdentity
            {
              neusis.supercharged-git.tools.mergiraf = {
                enable = true;
              }
              // extra;
            }
          ];
        };

      home = withTool { };
      off = t.eval.home {
        modules = [
          self.homeModules.supercharged-git
          f.gitIdentity
        ];
      };
    in
    {
      test-installs-mergiraf-as-git-merge-driver = {
        expr =
          let
            m = home.programs.git.settings.merge.mergiraf;
          in
          {
            pkg = t.hasPkg "mergiraf" home.home.packages;
            name = m.name;
            driverFlags = lib.hasSuffix "/bin/mergiraf merge --git %O %A %B -s %S -x %X -y %Y -p %P" m.driver;
            recursive = m.recursive;
            off = off.programs.git.settings ? merge;
          };
        expected = {
          pkg = true;
          name = "mergiraf";
          driverFlags = true;
          recursive = "binary";
          off = false;
        };
      };
    };
}
