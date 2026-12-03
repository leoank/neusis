{
  pkgs,
  inputs,
  ...
}:
{
  home.packages =
    with pkgs;
    [
      android-tools
      duckdb
      jq
      pkgs.unstable.mpv
      nix-output-monitor
      nix-fast-build
      nh
      comma
      manix
      nix-index
      nix-diff
      nix-du
      nix-melt
      nix-tree
      nix-init
      nvd
      nurl
      statix
      bat
      eza
      gping
      procs
      bandwhich
      #inputs.msgvault.packages.${pkgs.stdenv.hostPlatform.system}.default
      bitwarden-desktop
      pnpm
      mosh
      rmpc
      pandoc
    ]
    ++ pkgs.lib.optionals pkgs.stdenv.isLinux [
      extra-container
      nixos-shell
      quickemu
      nixos-generators
      # the Linux builds of the apps rogue gets from fresh-apps and unstable below
      signal-desktop
      pkgs.unstable.obsidian
    ]
    ++ pkgs.lib.optionals pkgs.stdenv.isDarwin [
      # Linux's zotero builds its own Firefox ESR, which no cache has: hours on curiosity at
      # every bump. On macOS it is the upstream binary.
      zotero
      # Signal + WhatsApp from fresh-apps.nix (daily upstream builds)
      # instead of homebrew casks. See features/flake/fresh-apps.nix.
      inputs.fresh-apps.packages.${pkgs.stdenv.hostPlatform.system}.signal-desktop
      inputs.fresh-apps.packages.${pkgs.stdenv.hostPlatform.system}.whatsapp
      # spotify: dropped 2026-10-30 — its DMG no longer matches the hash
      # nixpkgs pins, which blocked the input bump; restore once fixed.
      #kicad-unstable
      pkgs.unstable.obsidian
      # broken right now. uncomment later
      #pkgs.unstable.blender
    ];
}
