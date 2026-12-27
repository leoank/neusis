# Tests for homeModules.music: the command is there with `neusis`, and finds its library.
{ self, ... }:
{
  tests =
    { t, ... }:
    let
      music =
        extra:
        t.eval.home {
          modules = [
            self.homeModules.music
            {
              neusis.music = {
                enable = true;
              }
              // extra;
            }
          ];
        };
      settings = home: builtins.fromJSON home.xdg.configFile."neusis/music.json".text;
      plain = music { };
    in
    {
      test-the-command-and-its-library = {
        expr = {
          command = t.hasPkg "neusis-music" plain.home.packages;
          core = t.hasPkg "neusis" plain.home.packages;
          settings = settings plain;
          failed = t.failedAssertions plain;
        };
        expected = {
          command = true;
          core = true;
          settings.library = "${plain.home.homeDirectory}/Music";
          failed = [ ];
        };
      };

      test-the-library-can-be-set = {
        expr = settings (music {
          library = "/srv/songs";
        });
        expected.library = "/srv/songs";
      };
    };
}
