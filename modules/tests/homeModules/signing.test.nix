# Tests for flake.homeModules.signing (ADR-0022, ADR-0033): a home's registered programs are
# signed by one launchd agent with the home's key, into ~/Library/Application Support/neusis/
# signed/<identifier>/<name>, and their `restart` agents reloaded; `launcher` runs the copy.
# Only on macOS: elsewhere `enable` is off and there is no job.
{ self, ... }:
{
  perSystem =
    { lib, testPkgs, ... }:
    let
      t = self.neusis.lib.tests;
      isDarwin = testPkgs.stdenv.hostPlatform.isDarwin;

      tool = {
        neusis.signing.programs.tool = {
          identifier = "dev.example.tool";
          program = "/nix/store/00000000000000000000000000000000-tool/bin/tool";
          restart = [ "org.nix-community.home.tool" ];
        };
      };
      key = {
        neusis.signing = {
          keyFile = "/Users/alice/.config/neusis/codesign.pem";
          certFile = ../../testing/_fixtures/placeholder.age;
        };
      };
      hm =
        modules:
        t.evalHm {
          pkgs = testPkgs;
          modules = [ self.homeModules.signing ] ++ modules;
        };
      signed = hm [
        tool
        key
      ];
      copy = "${signed.home.homeDirectory}/Library/Application Support/neusis/signed/dev.example.tool/tool";
    in
    {
      tests.hm-signing = {
        test-darwin-one-agent-signs-and-reloads =
          let
            job = signed.launchd.agents.neusis-sign;
            script = builtins.unsafeDiscardStringContext (lib.last job.config.ProgramArguments);
            has = s: lib.hasInfix s script;
          in
          {
            expr =
              if isDarwin then
                {
                  inherit (signed.neusis.signing) enable;
                  path = signed.neusis.signing.programs.tool.path;
                  runAtLoad = job.config.RunAtLoad;
                  log = job.config.StandardErrorPath;
                  signs =
                    has "program=/nix/store/00000000000000000000000000000000-tool/bin/tool"
                    && has "--binary-identifier dev.example.tool ";
                  key = has "key=/Users/alice/.config/neusis/codesign.pem";
                  # in the user's own launchd domain, from home-manager's plist
                  reloads =
                    has "/bin/launchctl bootout \"gui/$(id -u)/org.nix-community.home.tool\""
                    && has "/bin/launchctl bootstrap \"gui/$(id -u)\" ${lib.escapeShellArg "${signed.home.homeDirectory}/Library/LaunchAgents/org.nix-community.home.tool.plist"}";
                  failed = t.failedAssertions signed;
                }
              else
                {
                  inherit (signed.neusis.signing) enable;
                  job = signed.launchd.agents ? neusis-sign;
                };
            expected =
              if isDarwin then
                {
                  enable = true;
                  path = copy;
                  runAtLoad = true;
                  log = "${signed.home.homeDirectory}/Library/Logs/neusis-sign.log";
                  signs = true;
                  key = true;
                  reloads = true;
                  failed = [ ];
                }
              else
                {
                  enable = false;
                  job = false;
                };
          };

        # The launcher runs the signed copy, or the store program before the first signing; it
        # names the program, so a new build changes whatever runs it.
        test-launcher-runs-the-copy-or-the-build = {
          expr =
            let
              launcher = signed.neusis.signing.programs.tool.launcher;
              text = launcher.drvAttrs.text;
            in
            {
              inherit (launcher.meta) mainProgram;
              copyFirst = lib.hasInfix "copy=${lib.escapeShellArg copy}" text && lib.hasInfix ''[ -x "$copy" ] && exec "$copy" "$@"'' text;
              fallsBack = lib.hasInfix "exec /nix/store/00000000000000000000000000000000-tool/bin/tool \"$@\"" text;
            };
          expected = {
            mainProgram = "tool";
            copyFirst = true;
            fallsBack = true;
          };
        };

        # A home without a key is off, so a module signs only where it can
        # (`neusis.signing.enable`); registering anyway is refused (home-manager throws on a
        # failed assertion rather than listing it).
        test-darwin-without-a-key = {
          expr = {
            enable = (hm [ ]).neusis.signing.enable;
            refused = isDarwin && !(builtins.tryEval (t.failedAssertions (hm [ tool ]))).success;
          };
          expected = {
            enable = false;
            refused = isDarwin;
          };
        };
      };
    };
}
