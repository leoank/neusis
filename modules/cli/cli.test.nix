# The core is installed by `neusis.cli.enable`, on each class; an extension comes with its
# capability and brings the core.
{ self, ... }:
{
  # T2: `neusis` lists every extension that is a package, with the first line of its help, and none
  # of them fails to answer. (`neusis smb` is made from a machine's shares.) `neusis --help` lists
  # them too, and zsh, with the installed file alone, completes them and their own commands.
  perSystem =
    { pkgs, config, ... }:
    {
      checks.run-neusis-extensions =
        pkgs.runCommand "run-neusis-extensions"
          {
            nativeBuildInputs = [
              config.packages.neusis
              config.packages.neusis-access
              config.packages.neusis-builders
              config.packages.neusis-machine
              config.packages.neusis-music
              config.packages.neusis-notify
              config.packages.neusis-photos
              config.packages.neusis-test
              config.packages.neusis-ts
              config.packages.neusis-update
              pkgs.zsh
            ];
          }
          ''
            export HOME=$TMPDIR
            neusis | tee listing
            for name in access builders machine music notify photos test ts update; do
              grep -E "^  neusis $name +[A-Z]" listing
            done
            if grep "does not answer" listing; then exit 1; fi

            neusis --help | tee help
            for name in access builders machine music notify photos test ts update; do
              grep -E "^ +$name +[A-Z]" help
            done

            neusis __complete t | tee words
            grep -P "^ts\t" words && grep -P "^test\t" words
            neusis __complete update "" | grep -P "^promote\t"
            neusis __complete builders "" | grep -P "^list\t"
            for f in zsh/site-functions/_neusis bash-completion/completions/neusis.bash fish/vendor_completions.d/neusis.fish; do
              test -s ${config.packages.neusis}/share/$f
            done
            zsh -fc 'fpath=(${config.packages.neusis}/share/zsh/site-functions $fpath)
              autoload -Uz compinit && compinit -u -D && [[ $_comps[neusis] = _neusis ]]'
            touch $out
          '';
    };

  tests =
    { t, ... }:
    {
      # What the wizard explains is the schema of today. When this fails:
      #   nix eval --json .#neusis.lib.cli.schema > cli/internal/schema/v2/schema.json
      test-the-wizard-knows-the-schema = {
        expr = builtins.fromJSON (builtins.readFile ../../cli/internal/schema/v2/schema.json);
        expected = self.neusis.lib.cli.schema;
      };

      test-enabled-installs-the-core = {
        expr =
          let
            modules = [ { neusis.cli.enable = true; } ];
          in
          {
            nixos =
              t.hasPkg "neusis"
                (t.eval.nixos { modules = modules ++ [ self.nixosModules.cli ]; }).environment.systemPackages;
            darwin =
              t.hasPkg "neusis"
                (t.eval.darwin { modules = modules ++ [ self.darwinModules.cli ]; }).environment.systemPackages;
            home =
              t.hasPkg "neusis"
                (t.eval.home { modules = modules ++ [ self.homeModules.cli ]; }).home.packages;
          };
        expected = {
          nixos = true;
          darwin = true;
          home = true;
        };
      };
    };
}
