# What the system and the home `signing` modules both declare under `neusis.signing`.
# `darwinSigning` is `flake.neusis.lib.darwinSigning`, `cfg` the module's own config.
{
  lib,
  pkgs,
  cfg,
  darwinSigning,
}:
{
  keyFile = lib.mkOption {
    type = lib.types.nullOr lib.types.str;
    default = null;
    example = "/run/agenix/neusisCodesignSystem";
    description = ''
      Runtime path to the PEM private key of the signing identity. A system's is readable by
      root only: it signs as kanata, which holds Input Monitoring. A home's needs a fixed
      path, since the job's script quotes it.
    '';
  };
  certFile = lib.mkOption {
    type = lib.types.nullOr lib.types.path;
    default = null;
    description = "The identity's PEM certificate (public, in the repo).";
  };
  dir = lib.mkOption {
    type = lib.types.str;
    description = "Where the signed copies live, one directory per identifier.";
  };
  programs = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submoduleWith {
        modules = [ (darwinSigning.programModule { inherit (cfg) dir; }) ];
        specialArgs = { inherit pkgs; };
      }
    );
    default = { };
    description = ''
      The programs to run from a signed copy, by the copy's file name. Darwin only: elsewhere
      they are ignored.
    '';
  };
}
