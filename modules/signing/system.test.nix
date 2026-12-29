# Tests for flake.systemModules.signing (ADR-0022, ADR-0033): programs registered in
# `neusis.signing.programs` are signed by one launchd daemon with the machine's key, each into
# `<dir>/<identifier>/<name>`, and their `restart` daemons reloaded; NixOS has the options
# and no job.
{ self, ... }:
{
  tests =
    { t, lib, ... }:
    let

      programs = {
        neusis.signing.programs = {
          tool = {
            identifier = "dev.example.tool";
            program = "/nix/store/00000000000000000000000000000000-tool/bin/tool";
            restart = [ "org.example.tool" ];
          };
          other = {
            identifier = "dev.example.other";
            program = "/nix/store/00000000000000000000000000000000-other/bin/.other-wrapped";
          };
        };
      };
      key = {
        neusis.signing = {
          keyFile = "/run/agenix/codesign";
          certFile = ../testing/_fixtures/placeholder.age;
        };
      };
      darwin =
        modules:
        t.eval.darwin {
          modules = [ self.darwinModules.signing ] ++ modules;
        };
      # a module registering a program imports the signing module itself; twice is once
      twice = darwin [
        self.darwinModules.signing
        programs
        key
      ];
      signed = darwin [
        programs
        key
      ];
      job = signed.launchd.daemons.neusis-sign;
      script = builtins.unsafeDiscardStringContext job.script;
      has = s: lib.hasInfix s script;
      # the part of the script that signs `name`, up to the next program's
      part =
        name:
        let
          after = lib.last (
            lib.splitString "dest=${lib.escapeShellArg "/Library/Application Support/neusis/signed/dev.example.${name}/${name}"}" script
          );
        in
        builtins.head (lib.splitString "dest=" after);
    in
    {
      test-darwin-one-job-signs-every-program = {
        expr = {
          label = job.serviceConfig.Label;
          runAtLoad = job.serviceConfig.RunAtLoad;
          log = job.serviceConfig.StandardErrorPath;
          oneShot = !(job.serviceConfig ? KeepAlive) || job.serviceConfig.KeepAlive == null;
          jobs = lib.filter (lib.hasInfix "sign") (builtins.attrNames signed.launchd.daemons);
          paths = lib.mapAttrs (_: p: p.path) signed.neusis.signing.programs;
          # each from its store path, with its identifier and the machine's key, no
          # time-stamp server
          signsTool = has "program=/nix/store/00000000000000000000000000000000-tool/bin/tool";
          signsOther = has "program=/nix/store/00000000000000000000000000000000-other/bin/.other-wrapped";
          identifiers =
            has "--binary-identifier dev.example.tool " && has "--binary-identifier dev.example.other ";
          key = has "key=/run/agenix/codesign";
          offline = has "--timestamp-url none";
          # each in a subshell, as the signing step exits
          subshells = lib.length (lib.filter (l: l == "(") (lib.splitString "\n" script));
          failed = t.failedAssertions signed;
          importedTwice = t.failedAssertions twice;
        };
        expected = {
          label = "org.neusis.sign";
          runAtLoad = true;
          log = "/Library/Logs/neusis-sign.log";
          oneShot = true;
          jobs = [ "neusis-sign" ];
          paths = {
            other = "/Library/Application Support/neusis/signed/dev.example.other/other";
            tool = "/Library/Application Support/neusis/signed/dev.example.tool/tool";
          };
          signsTool = true;
          signsOther = true;
          identifiers = true;
          key = true;
          offline = true;
          subshells = 2;
          failed = [ ];
          importedTwice = [ ];
        };
      };

      # A new copy reloads only its own program's daemons, by bootout and bootstrap from the
      # plist, bounded: a kickstart hangs on a daemon launchd parked before its copy existed
      # (kanata, 2026-11-27). The bootstrap is tried again, a bounded number of times: launchd
      # can refuse it while it still stops the old daemon, which then stays down (comin,
      # 2026-12-28).
      test-darwin-reloads-only-the-programs-own-daemons = {
        expr = {
          tool =
            lib.hasInfix "timeout 20 /bin/launchctl bootout \"system/org.example.tool\"" (part "tool")
            && lib.hasInfix "/bin/launchctl bootstrap \"system\" /Library/LaunchDaemons/org.example.tool.plist" (
              part "tool"
            );
          retries =
            lib.hasInfix "until /nix/store" (part "tool") && lib.hasInfix "[ \"$n\" -ge 45 ]" (part "tool");
          other = lib.hasInfix "launchctl" (part "other");
          kickstart = has "kickstart";
        };
        expected = {
          tool = true;
          retries = true;
          other = false;
          kickstart = false;
        };
      };

      test-darwin-programs-without-a-key-are-refused = {
        expr = t.failedAssertions (darwin [ programs ]);
        expected = [ "neusis.signing: programs to sign (other, tool) but no keyFile and certFile." ];
      };

      test-darwin-no-programs-no-job = {
        expr = (darwin [ key ]).launchd.daemons ? neusis-sign;
        expected = false;
      };

      # The options exist on NixOS, so an agnostic module registers without asking the
      # platform; nothing runs.
      test-nixos-ignores-the-programs = {
        expr =
          let
            cfg = t.eval.nixos {
              modules = [
                self.nixosModules.signing
                programs
              ];
            };
          in
          {
            programs = builtins.attrNames cfg.neusis.signing.programs;
            failed = t.failedAssertions cfg;
          };
        expected = {
          programs = [
            "other"
            "tool"
          ];
          failed = [ ];
        };
      };
    };
}
