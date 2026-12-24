# The server. Everything it runs is a capability of the library's; what is particular to it is in
# site.nix.
let
  site = import ./site.nix;

  # a dataset under /work
  work = name: properties: { mountpoint = "/work/${name}"; } // properties;
in
{
  flake.neusis.labs.example.machines.${site.hostName} = {
    # the machine's ssh host key: `ssh-keyscan -t ed25519 server`
    hostPubkey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA";

    module = {
      networking.hostId = site.hostId;
      time.timeZone = site.timeZone;
      system.stateVersion = "26.11";

      # stands in for the machine's hardware-configuration.nix; the disks are below
      boot.loader.systemd-boot.enable = true;
      boot.initrd.availableKernelModules = [
        "nvme"
        "xhci_pci"
      ];
      # Alice logs in with her key and has no password for sudo to ask for. A lab with `secrets`
      # gives everyone a first one instead (`secrets.initialHashedPassword`).
      security.sudo.wheelNeedsPassword = false;

      neusis = {
        nix.enable = true;
        server = {
          enable = true;
          passwordlessDiagnostics = true;
        };

        disk-layout = {
          enable = true;
          system.disk = site.systemDisk;
          pools.${site.pool.name} = {
            inherit (site.pool) mode disks;
            properties."com.sun:auto-snapshot" = "true";
            datasets = {
              datasets = work "datasets" { recordsize = "1M"; };
              tools = work "tools" { recordsize = "128K"; };
              users = work "users" { quota = "20T"; };
              "users/_archive" = work "users/_archive" {
                compression = "zstd";
                "com.sun:auto-snapshot:daily" = "false"; # it hardly changes: the monthly one will do
              };
              scratch = work "scratch" {
                quota = "10T";
                recordsize = "1M";
                sync = "disabled"; # it is temporary, and this is faster
                atime = "on"; # to tell what nobody reads any more
                "com.sun:auto-snapshot" = "false";
              };
            };
          };
        };
        zfs.autoSnapshot = {
          enable = true;
          keep = {
            daily = 1;
            monthly = 1;
          };
        };
        shared-data = {
          enable = true;
          root = "/work";
          inherit (site) group;
          mountPoints = [
            "/work/datasets"
            "/work/tools"
            "/work/users"
            "/work/users/_archive"
            "/work/scratch"
          ];
        };

        static-network = {
          enable = true;
          bonds.${site.bond.name} = {
            inherit (site.bond)
              macs
              address
              gateway
              dns
              ;
          };
          links.${site.link.interface}.address = site.link.address;
          infinibandGuids = [ site.link.guid ];
        };
        nfs = {
          enable = true;
          interfaces = [ site.link.interface ];
          inherit (site) idmapDomain;
          # The other server numbers its groups differently, so what it writes is the group's here.
          exports = builtins.listToAttrs (
            map
              (name: {
                name = "/work/${name}";
                value.${site.link.peer}.squashTo = {
                  uid = 65534; # nobody
                  inherit (site.group) gid;
                };
              })
              [
                "datasets"
                "tools"
              ]
          );
        };

        nvidia = {
          enable = true;
          branch = site.nvidiaBranch;
          cuda.enable = true;
        };
        containers = {
          enable = true;
          apptainer.enable = true;
        };
        libvirt = {
          enable = true;
          inherit (site) iommu;
        };
        ollama = {
          enable = true;
          modelsDir = "/work/tools/ollama";
        };
        ipmi.enable = true;

        # For a hub on the lab's tailnet: `neusis.metrics.hub.servers.server` there, with
        # `exporters = [ "node" "nvidia" "zfs" "ipmi" ]`, and `neusis.metrics.hub.logs`.
        metrics.exporters.enable = true;
        metrics.journal = {
          enable = true;
          hub = "http://hub:3100";
        };
        tailscale = {
          enable = true;
          defaultProfile = "lab";
          # logged in by hand once; a lab with `tailnets` has its keys from there
          profiles.lab = { };
        };
        disk-alert = {
          enable = true;
          mounts = {
            "/" = 85;
            "/work/datasets" = 90;
          };
          homes.limitGB = 100;
        };

        install-image.enable = true;
      };
    };
  };
}
