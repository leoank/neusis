# Everything render.py needs that isn't a module option, as one JSON
# file:
#   lib        neusis.neusis.lib.<group>.<fn>: type and named arguments
#              (true = has a default). gen/render finds the source: the
#              option type of `lib` rebuilds the attrsets, which loses
#              their positions.
#   packages   neusis.packages.<system>.<name>.meta.description
{
  pkgs,
  neusis,
}:
let
  inherit (pkgs) lib;
  system = pkgs.stdenv.hostPlatform.system;

  describeFn = value: {
    type = builtins.typeOf value;
    args = if lib.isFunction value then lib.functionArgs value else null;
  };
in
pkgs.writeText "neusis-meta.json" (
  builtins.toJSON {
    lib = lib.mapAttrs (_: lib.mapAttrs (_: describeFn)) neusis.neusis.lib;
    packages = lib.mapAttrs (_: p: p.meta.description or "") (neusis.packages.${system} or { });
  }
)
