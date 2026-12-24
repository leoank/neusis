# Tests for ollama: on loopback, and with its models in the shared data, in its group and after it.
{ self, ... }:
{
  tests =
    { t, lib, ... }:
    let
      eval =
        modelsDir:
        t.eval.nixos {
          modules = [
            self.nixosModules.default
            {
              neusis.shared-data = {
                enable = true;
                root = "/work";
                group = {
                  name = "shared";
                  gid = 2000;
                };
              };
              neusis.ollama = {
                enable = true;
                inherit modelsDir;
              };
            }
          ];
        };
      of = cfg: {
        host = cfg.services.ollama.host;
        open = cfg.networking.firewall.allowedTCPPorts;
        models = cfg.services.ollama.modelsDir;
        groups = cfg.users.users.ollama.extraGroups;
        owns = cfg.neusis.shared-data.services;
        waits = lib.elem "neusis-shared-data.service" cfg.systemd.services.ollama.after;
      };
    in
    {
      test-models-of-its-own = {
        expr = of (eval null);
        expected = {
          host = "127.0.0.1";
          open = [ ];
          models = "/var/lib/ollama/models";
          groups = [ ];
          owns = { };
          waits = false;
        };
      };

      test-models-in-the-shared-data = {
        expr = of (eval "/work/tools/ollama");
        expected = {
          host = "127.0.0.1";
          open = [ ];
          models = "/work/tools/ollama";
          groups = [ "shared" ];
          owns."/work/tools/ollama" = "ollama";
          waits = true;
        };
      };

      # nothing would make the directory above it, and ollama would not start
      test-models-too-deep-in-the-shared-data-are-an-error = {
        expr = t.failedAssertions (eval "/work/tools/ai/ollama");
        expected = [
          "neusis.shared-data.services: `/work/tools/ai/ollama` is not directly in datasets, tools, scratch or users under /work, so nothing would make it"
        ];
      };

      test-works-without-the-shared-data-module = {
        expr =
          (t.eval.nixos {
            modules = [
              self.nixosModules.ollama
              { neusis.ollama.enable = true; }
            ];
          }).services.ollama.enable;
        expected = true;
      };
    };
}
