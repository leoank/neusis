# Stable code signatures for a home's programs on darwin (ADR-0022, ADR-0033): the home
# counterpart of agnosticModules/signing.nix. A module registers the program it runs in
# `neusis.signing.programs.<name>` and runs its `.path` or `.launcher`; one launchd agent,
# org.nix-community.home.neusis-sign, signs every registered program with the home's key
# whenever its build changes and reloads the program's `restart` agents onto the new copy.
# The home sets the key once (ank: the `secrets` bundle, users/ank/secrets.nix):
#
#   neusis.signing = {
#     keyFile = config.age.secrets.neusisCodesignAnk.path;   # at a fixed path: see below
#     certFile = ../secrets/ank/neusisCodesignAnk.crt;
#   };
#
# The key needs a fixed path: the job's script quotes it, so agenix's default under
# $(getconf DARWIN_USER_TEMP_DIR) would not expand. `enable` says whether a key is set, for
# modules that sign only when they can. `key` lets every module that uses it import it once.
{ self, ... }:
{
  flake.homeModules.signing = {
    key = "neusis/homeModules/signing";
    imports = [
      (
        {
          config,
          lib,
          pkgs,
          ...
        }:
        let
          cfg = config.neusis.signing;
        in
        {
          options.neusis.signing = {
            enable = lib.mkOption {
              type = lib.types.bool;
              readOnly = true;
              default = pkgs.stdenv.hostPlatform.isDarwin && cfg.keyFile != null && cfg.certFile != null;
              defaultText = lib.literalMD "on darwin, when `keyFile` and `certFile` are set";
              description = "Whether this home signs its registered programs.";
            };
            keyFile = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              example = "/Users/alice/.config/neusis/codesign.pem";
              description = "Runtime path to the PEM private key of the home's signing identity.";
            };
            certFile = lib.mkOption {
              type = lib.types.nullOr lib.types.path;
              default = null;
              description = "The identity's PEM certificate (public, in the repo).";
            };
            dir = lib.mkOption {
              type = lib.types.str;
              default = "${config.home.homeDirectory}/Library/Application Support/neusis/signed";
              defaultText = lib.literalExpression ''"''${config.home.homeDirectory}/Library/Application Support/neusis/signed"'';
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
              description = "The programs to run from a signed copy, by the copy's file name.";
            };
          };

          config = lib.mkIf (cfg.programs != { } && pkgs.stdenv.hostPlatform.isDarwin) {
            assertions = [
              {
                assertion = cfg.enable;
                message = "neusis.signing: programs to sign (${lib.concatStringsSep ", " (builtins.attrNames cfg.programs)}) but no keyFile and certFile.";
              }
            ];
            # A job of its own, not activation: home agenix decrypts the key in its own agent,
            # at login and beside activation. Inline, with bash from the store, as the agents
            # it reloads are; it names every program, so a new build of any of them reloads
            # (and so reruns) it, and the others' stamps match and are left alone.
            launchd.agents.neusis-sign = {
              enable = true;
              config = {
                ProgramArguments = [
                  "${pkgs.bash}/bin/bash"
                  "-c"
                  (self.neusis.lib.darwinSigning.mkJobScript {
                    inherit pkgs;
                    inherit (cfg) programs keyFile dir;
                    certFile = "${cfg.certFile}";
                    domain = "gui/$(id -u)";
                    plistDir = "${config.home.homeDirectory}/Library/LaunchAgents";
                  })
                ];
                RunAtLoad = true;
                StandardErrorPath = "${config.home.homeDirectory}/Library/Logs/neusis-sign.log";
              };
            };
          };
        }
      )
    ];
  };
}
