# Tests for containers on a shared machine: what the permission `containers` gives, and that it
# never makes anyone root.
{ self, ... }:
{
  tests =
    { t, lib, ... }:
    let
      cfg = t.eval.inLab {
        access = {
          roles.admin = [
            "login"
            "sudo"
            "containers"
          ];
          roles.guest = [ "login" ];
          bindings = [
            {
              users = [ "alice" ];
              role = "admin";
            }
            {
              users = [ "bob" ];
              role = "guest";
            }
          ];
        };
        module.neusis.containers = {
          enable = true;
          apptainer.enable = true;
        };
      };
    in
    {
      # the podman group can start any container as root, so nobody is put in it
      test-the-permission-is-a-range-of-ids-and-not-the-podman-group = {
        expr = {
          ranges = lib.mapAttrs (_: u: u.autoSubUidGidRange) { inherit (cfg.users.users) alice bob; };
          podman = lib.filter (u: lib.elem "podman" cfg.users.users.${u}.extraGroups) [
            "alice"
            "bob"
          ];
          socket = cfg.systemd.sockets.podman.socketConfig.SocketGroup;
          docker = cfg.virtualisation.podman.dockerCompat;
          apptainer = cfg.programs.singularity.enable;
        };
        expected = {
          ranges = {
            alice = true;
            bob = false;
          };
          podman = [ ];
          socket = "wheel";
          docker = true;
          apptainer = true;
        };
      };
    };
}
