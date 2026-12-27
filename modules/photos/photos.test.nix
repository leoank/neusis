# Tests for homeModules.photos: the command is there with `neusis`, and finds its folders.
{ self, ... }:
{
  tests =
    { t, ... }:
    let
      photos =
        extra:
        t.eval.home {
          modules = [
            self.homeModules.photos
            {
              neusis.photos = {
                enable = true;
              }
              // extra;
            }
          ];
        };
      settings = home: builtins.fromJSON home.xdg.configFile."neusis/photos.json".text;
      plain = photos { };
    in
    {
      test-the-command-and-its-library = {
        expr = {
          command = t.hasPkg "neusis-photos" plain.home.packages;
          core = t.hasPkg "neusis" plain.home.packages;
          settings = settings plain;
          failed = t.failedAssertions plain;
        };
        expected = {
          command = true;
          core = true;
          settings.library = "${plain.home.homeDirectory}/Pictures";
          failed = [ ];
        };
      };

      test-the-folders-can-be-set = {
        expr = settings (photos {
          library = "/srv/photos";
          backup = "/mnt/second";
        });
        expected = {
          library = "/srv/photos";
          backup = "/mnt/second";
        };
      };
    };
}
