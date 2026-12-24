# Tests for libvirt: managing it is as good as root, so only an administrator can be given `virt`.
{ self, ... }:
{
  tests =
    { t, lib, ... }:
    let
      machine =
        memberRole:
        t.eval.inLab {
          access = {
            roles.admin = [
              "login"
              "sudo"
              "virt"
            ];
            roles.member = memberRole;
            bindings = [
              {
                users = [ "alice" ];
                role = "admin";
              }
              {
                users = [ "bob" ];
                role = "member";
              }
            ];
          };
          module.neusis.libvirt = {
            enable = true;
            iommu = "amd";
          };
        };
    in
    {
      test-administrators-manage-it = {
        expr =
          let
            cfg = machine [ "login" ];
          in
          {
            groups = lib.filter (lib.hasInfix "libvirt") cfg.users.users.alice.extraGroups;
            iommu = lib.filter (lib.hasInfix "iommu") cfg.boot.kernelParams;
            failed = t.failedAssertions cfg;
          };
        expected = {
          groups = [
            "libvirtd"
            "qemu-libvirtd"
          ];
          iommu = [
            "amd_iommu=on"
            "iommu=pt"
          ];
          failed = [ ];
        };
      };

      test-virt-without-sudo-is-refused = {
        expr = t.failedAssertions (machine [
          "login"
          "virt"
        ]);
        expected = [
          "neusis.libvirt: `virt` without `sudo` on `fixture`: bob. Who manages virtual machines can become root, so give them `sudo` too, or neither"
        ];
      };
    };
}
