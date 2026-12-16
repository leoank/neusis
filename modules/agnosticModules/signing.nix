# Stable code signatures for the system's programs on darwin (ADR-0022, ADR-0033): a module
# registers the program it runs in `neusis.signing.programs.<name>`, runs
# `neusis.signing.programs.<name>.path` (or `.launcher`), and one launchd daemon,
# org.neusis.sign, signs every registered program with the machine's key whenever its
# build changes and reloads the program's `restart` daemons onto the new copy. The machine
# sets the key once:
#
#   neusis.signing = {
#     keyFile = config.age.secrets.neusisCodesignSystem.path;   # root-only
#     certFile = ../secrets/common/neusisCodesignSystem.crt;
#   };
#
# The options exist on NixOS too, so an agnostic module can register a program without
# asking the platform; only darwin has a job. `key` lets every module that uses it import
# it once (kanata, auto-update).
{ self, ... }:
{
  flake.agnosticModules.signing = {
    key = "neusis/agnosticModules/signing";
    imports = [
      (
        {
          config,
          options,
          lib,
          pkgs,
          ...
        }:
        let
          cfg = config.neusis.signing;
          isDarwin = options ? launchd;
        in
        {
          options.neusis.signing = {
            keyFile = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              example = "/run/agenix/neusisCodesignSystem";
              description = ''
                Runtime path to the PEM private key of the system's signing identity,
                readable by root only (it signs as kanata, which holds Input Monitoring).
              '';
            };
            certFile = lib.mkOption {
              type = lib.types.nullOr lib.types.path;
              default = null;
              description = "The identity's PEM certificate (public, in the repo).";
            };
            dir = lib.mkOption {
              type = lib.types.str;
              default = "/Library/Application Support/neusis/signed";
              description = "Where the signed copies live, one directory per identifier.";
            };
            programs = lib.mkOption {
              type = lib.types.attrsOf (
                lib.types.submoduleWith {
                  modules = [ (self.neusis.lib.darwinSigning.programModule { inherit (cfg) dir; }) ];
                  specialArgs = { inherit pkgs; };
                }
              );
              default = { };
              description = ''
                The programs to run from a signed copy, by the copy's file name. Darwin only:
                elsewhere they are ignored.
              '';
            };
          };

          config = lib.mkIf (cfg.programs != { }) (
            lib.optionalAttrs isDarwin {
              assertions = [
                {
                  assertion = cfg.keyFile != null && cfg.certFile != null;
                  message = "neusis.signing: programs to sign (${lib.concatStringsSep ", " (builtins.attrNames cfg.programs)}) but no keyFile and certFile.";
                }
              ];
              # A job of its own, not activation: agenix decrypts the key in its own launchd
              # daemon, beside activation and at boot. Its script names every program, so a
              # new build of any of them reloads (and so reruns) it; the others' stamps match
              # and are left alone.
              launchd.daemons.neusis-sign = {
                script = self.neusis.lib.darwinSigning.mkJobScript {
                  inherit pkgs;
                  inherit (cfg) programs keyFile dir;
                  certFile = "${cfg.certFile}";
                  domain = "system";
                  plistDir = "/Library/LaunchDaemons";
                };
                serviceConfig = {
                  Label = "org.neusis.sign";
                  RunAtLoad = true;
                  StandardErrorPath = "/Library/Logs/neusis-sign.log";
                };
              };
            }
          );
        }
      )
    ];
  };
}
