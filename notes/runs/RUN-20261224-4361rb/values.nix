# The values compared, from an evaluated NixOS configuration. Both sides are read with this.
c:
let
  inherit (builtins)
    attrNames
    elem
    filter
    listToAttrs
    map
    mapAttrs
    removeAttrs
    sort
    ;
  sorted = l: sort (a: b: a < b) l;
  unique =
    l:
    attrNames (
      listToAttrs (
        map (n: {
          name = n;
          value = null;
        }) l
      )
    );
  zpool = c.disko.devices.zpool.work;
  datasets = mapAttrs (_: d: d.options) (removeAttrs zpool.datasets [ "__root" ]);
  try =
    v:
    let
      r = builtins.tryEval v;
    in
    if r.success then r.value else "(does not evaluate)";
in
{
  # ---- what the example is given
  site = {
    hostName = c.networking.hostName;
    inherit (c.networking) hostId;
    inherit (c.time) timeZone;
    disks = mapAttrs (_: d: d.device) c.disko.devices.disk;
    network = mapAttrs (_: n: {
      match = n.matchConfig;
      network = n.networkConfig;
    }) c.systemd.network.networks;
    netdevs = attrNames c.systemd.network.netdevs;
    guids = c.hardware.infiniband.guids;
    idmapDomain = c.services.nfs.idmapd.settings.General.Domain;
    exports = c.services.nfs.server.exports;
  };

  # ---- what is compared
  values = {
    "boot.kernelModules" = sorted (unique c.boot.kernelModules);
    "boot.kernelParams" = sorted (
      filter (
        p:
        !(elem (builtins.substring 0 5 p) [
          "root="
          "logle"
          "lsm=l"
        ])
      ) (unique c.boot.kernelParams)
    );
    "boot.extraModprobeConfig" = sorted (
      filter (l: builtins.isString l && builtins.match "options (nfsd|nfs|kvm|zfs).*" l != null) (
        builtins.split "\n *" c.boot.extraModprobeConfig
      )
    );
    "boot.binfmt" = c.boot.binfmt.emulatedSystems;
    "zfs.forceImport" = [
      c.boot.zfs.forceImportRoot
      c.boot.zfs.forceImportAll
    ];
    "zfs.pools imported by name" = c.boot.zfs.extraPools;
    "zfs.import at activation" = c.system.activationScripts ? importzfs;
    "zfs.scrub and trim" = [
      c.services.zfs.autoScrub.enable
      c.services.zfs.trim.enable
    ];
    "zfs.snapshots" = {
      inherit (c.services.zfs.autoSnapshot)
        enable
        frequent
        hourly
        daily
        weekly
        monthly
        ;
    };
    "zfs.snapshot timers" = filter (n: (c.systemd.timers.${"zfs-snapshot-" + n}.enable or false)) [
      "frequent"
      "hourly"
      "daily"
      "weekly"
      "monthly"
    ];
    "pool.mode" = zpool.mode;
    "pool.options" = zpool.options;
    "pool.root" = zpool.rootFsOptions;
    "pool.datasets" = attrNames datasets;
  }
  // listToAttrs (
    map (n: {
      name = "dataset ${n}";
      value = datasets.${n};
    }) (attrNames datasets)
  )
  // {
    "fileSystems" = mapAttrs (_: f: f.fsType) c.fileSystems;
    "group.imaging" = c.users.groups.imaging.gid;
    "groups of the capabilities" = filter (g: c.users.groups ? ${g}) [
      "imaging"
      "ipmiusers"
      "libvirtd"
      "podman"
      "docker"
    ];
    "an administrator's groups" = sorted (
      unique (
        filter (g: g != "networkmanager" && g != "input")
          c.users.users.${if c.users.users ? ank then "ank" else "alice"}.extraGroups
      )
    );
    "nfs.exports" = c.services.nfs.server.exports;
    "nfs.server" = c.services.nfs.server.enable;
    "ssh" = {
      inherit (c.services.openssh.settings)
        PermitRootLogin
        PasswordAuthentication
        KbdInteractiveAuthentication
        GatewayPorts
        StreamLocalBindUnlink
        X11Forwarding
        ;
    };
    "firewall.enable" = [
      c.networking.firewall.enable
      c.networking.nftables.enable
    ];
    "firewall.everywhere" = c.networking.firewall.allowedTCPPorts;
    "firewall.interfaces" = mapAttrs (
      _: i: sorted (map toString i.allowedTCPPorts)
    ) c.networking.firewall.interfaces;
    "firewall.rules" = c.networking.firewall.extraInputRules;
    "nvidia" = {
      release = builtins.head (builtins.split "\\." c.hardware.nvidia.package.version);
      inherit (c.hardware.nvidia)
        branch
        open
        nvidiaSettings
        nvidiaPersistenced
        videoAcceleration
        ;
      modesetting = c.hardware.nvidia.modesetting.enable;
      gsp = c.hardware.nvidia.gsp.enable;
      power = c.hardware.nvidia.powerManagement.enable;
      containers = c.hardware.nvidia-container-toolkit.enable;
      drivers = c.services.xserver.videoDrivers;
      x = c.services.xserver.enable;
      cuda = c.nixpkgs.config.cudaSupport or false;
    };
    "podman" = {
      inherit (c.virtualisation.podman) enable dockerCompat;
      dns = c.virtualisation.podman.defaultNetwork.settings.dns_enabled;
      group = c.systemd.sockets.podman.socketConfig.SocketGroup;
      apptainer = c.programs.singularity.enable;
    };
    "libvirt" = {
      inherit (c.virtualisation.libvirtd) enable onBoot onShutdown;
      root = c.virtualisation.libvirtd.qemu.runAsRoot;
      stop = c.systemd.services.libvirt-guests.serviceConfig.TimeoutStopSec;
    };
    "never sleeps" = map (n: c.systemd.targets.${n}.enable) [
      "sleep"
      "suspend"
      "hibernate"
      "hybrid-sleep"
    ];
    "user manager restarts" = c.systemd.services."user@".serviceConfig.Restart or "no";
    "exporters' flags" = builtins.mapAttrs (_: e: e.extraFlags) {
      inherit (c.services.prometheus.exporters)
        node
        nvidia-gpu
        zfs
        ipmi
        ;
    };
    # its name in 26.05, which the lab is on, is `models`
    "ollama.modelsDir" = c.services.ollama.modelsDir or c.services.ollama.models;
    "ollama" = { inherit (c.services.ollama) enable host port; };
    "infiniband" = c.hardware.infiniband.enable;
    "bond" = mapAttrs (_: n: n.bondConfig) c.systemd.network.netdevs;
    "exporters" = filter (n: c.services.prometheus.exporters.${n}.enable) [
      "node"
      "nvidia-gpu"
      "zfs"
      "ipmi"
    ];
    "metrics on the server" = {
      prometheus = c.services.prometheus.enable;
      grafana = c.services.grafana.enable;
      loki = c.services.loki.enable;
      alloy = c.services.alloy.enable;
      nginx = c.services.nginx.enable;
    };
    "limits for one user" = filter (n: builtins.match "user-[0-9]+" n != null) (
      attrNames c.systemd.slices
    );
    "services started" = sorted (
      filter (
        n:
        let
          s = c.systemd.services.${n};
        in
        s.enable && (elem "multi-user.target" s.wantedBy)
      ) (attrNames c.systemd.services)
    );
    "administration tools" =
      filter (n: builtins.any (p: (p.pname or p.name or "") == n) c.environment.systemPackages)
        [
          "ipmitool"
          "podman-compose"
          "virt-manager"
          "smartmontools"
          "nvme-cli"
        ];
    "closed or open: sudo without a password" = c.security.sudo.wheelNeedsPassword;
  };
}
