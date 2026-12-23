# The library's core in this flake, as `flakeModules.default` gives it to any other: the
# schema, the lib and the outputs built from the labs.
{ self, ... }:
{
  imports = [
    ./schema.nix
    (import ./_labs.nix { neusis = self; })
    (import ./_access.nix { neusis = self; })
    (import ./_doctor.nix { neusis = self; })
    (import ./_modules.nix { neusis = self; })
    (import ./_build.nix { neusis = self; })
  ];
}
