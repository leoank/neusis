# What is true of this one machine and the place it stands in, all of it made up. The rest of the
# example (server.nix) is the same for any server of its kind.
{
  hostName = "server";
  # `head -c4 /dev/urandom | od -A none -t x4`: tells this machine's pools from another's
  hostId = "8425e349";
  timeZone = "Europe/London";

  systemDisk = "/dev/disk/by-id/nvme-Example_SSD_4TB_S0000000";
  pool = {
    name = "work";
    # two of the six disks can fail
    mode = "raidz2";
    disks = {
      data0 = "/dev/disk/by-id/nvme-Example_15TB_D0000000";
      data1 = "/dev/disk/by-id/nvme-Example_15TB_D0000001";
      data2 = "/dev/disk/by-id/nvme-Example_15TB_D0000002";
      data3 = "/dev/disk/by-id/nvme-Example_15TB_D0000003";
      data4 = "/dev/disk/by-id/nvme-Example_15TB_D0000004";
      data5 = "/dev/disk/by-id/nvme-Example_15TB_D0000005";
    };
  };

  # the group on every shared file
  group = {
    name = "imaging";
    gid = 2000;
  };

  nvidiaBranch = "dc_580";
  iommu = "amd";

  # two ports to the switch, and a cable to the lab's other server
  bond = {
    name = "bond0";
    macs = [
      "02:00:00:00:00:01"
      "02:00:00:00:00:02"
    ];
    address = "192.0.2.10/24";
    gateway = "192.0.2.1";
    dns = [ "192.0.2.53" ];
  };
  link = {
    interface = "ibp1s0";
    address = "198.51.100.1/24";
    guid = "0x0002c90300a1b2c3";
    # the server at the other end, which mounts the reference data and the tools
    peer = "198.51.100.2";
  };
  idmapDomain = "example.org";
}
