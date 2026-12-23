# Test helper of the builds capability, `t.builds.seeded` in a test file.
{ lib, ... }:
{
  # The builders `neusis.builds.client` seeds the runtime file with (`/etc/nix/builders.default`,
  # nix's machines format) as `{ hostName; sshKey; }`, in order; `[ ]` when there is none.
  flake.neusis.lib.tests.builds.seeded =
    cfg:
    map
      (
        line:
        let
          fields = lib.filter (x: x != "") (lib.splitString " " line);
        in
        {
          hostName = lib.last (lib.splitString "@" (lib.head fields));
          sshKey = lib.elemAt fields 2;
        }
      )
      (
        lib.filter (l: l != "") (
          lib.splitString "\n" (cfg.environment.etc."nix/builders.default".text or "")
        )
      );
}
