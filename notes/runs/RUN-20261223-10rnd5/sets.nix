{ flake }:
let
  f = builtins.getFlake "git+file://${flake}";
  i = f.inputs;
  lib = i.nixpkgs.lib;
  t = f.neusis.lib.tests;
  # What the default sets will hold: not agenix-rekey and the neusis secrets modules (they
  # travel together, by plan), not mac-app-util (known to act), not a tool beside its umbrella.
  neusis = ms: lib.mapAttrs' (n: lib.nameValuePair "neusis ${n}") (removeAttrs ms [ "secrets" ]);
  homeTools = lib.filterAttrs (
    n: _: !(lib.any (u: lib.hasPrefix "${u}-" n) [ "supercharged-git" "supercharged-shell" "terminal-velocity" ])
  );
  hm = c: { home-manager = i.home-manager."${c}Modules".home-manager; comin = i.comin."${c}Modules".comin; agenix = i.agenix."${c}Modules".default; };
  sets = {
    nixos = {
      eval = m: (t.evalNixos { modules = m; }).system.build.toplevel.drvPath;
      modules = neusis f.nixosModules // hm "nixos" // {
        sandhi = i.sandhi.nixosModules.sandhi;
        sandhi-relay = i.sandhi.nixosModules.sandhi-relay;
        saarthi-hub = i.saarthi.nixosModules.saarthi-hub;
        nitya-server = i.nitya.nixosModules.server;
        nitya-token-probe = i.nitya.nixosModules.token-probe;
        anvesana-monitor = i.anvesana.nixosModules.anvesana-monitor;
        disko = i.disko.nixosModules.disko;
        bootvine = i.bootvine.nixosModules.default;
      };
    };
    darwin = {
      eval = m: (t.evalDarwin { modules = m; }).system.build.toplevel.drvPath;
      modules = neusis f.darwinModules // hm "darwin" // {
        sandhi = i.sandhi.darwinModules.sandhi;
        anvesana-monitor = i.anvesana.darwinModules.anvesana-monitor;
        nix-homebrew = i.nix-homebrew.darwinModules.nix-homebrew;
      };
    };
  } // lib.genAttrs [ "home aarch64-darwin" "home x86_64-linux" ] (s: {
    eval = m: (t.evalHm {
      pkgs = i.nixpkgs.legacyPackages.${lib.last (lib.splitString " " s)}.appendOverlays (builtins.attrValues f.overlays);
      modules = m;
    }).home.activationPackage.drvPath;
    modules = neusis (homeTools f.homeModules) // {
      sandhi = i.sandhi.homeModules.sandhi;
      saarthi-node = i.saarthi.homeModules.saarthi-node;
      nitya-node = i.nitya.homeModules.node;
      yajna-node = i.yajna.homeManagerModules.node;
      yajna-hub = i.yajna.homeManagerModules.hub;
      stylix = i.stylix.homeModules.stylix;
      agenix = i.agenix.homeManagerModules.default;
    };
  });
  try = v: let r = builtins.tryEval (builtins.deepSeq v v); in if r.success then r.value else "does not evaluate";
  report = name: s:
    let
      bare = s.eval [ ];
      all = try (s.eval (builtins.attrValues s.modules));
      culprits = lib.filter (n: try (s.eval (builtins.attrValues (removeAttrs s.modules [ n ]))) == bare) (builtins.attrNames s.modules);
    in
    "${name}: ${toString (builtins.length (builtins.attrNames s.modules))} modules together: "
    + (if all == bare then "INERT\n"
       else "${if all == "does not evaluate" then all else "NOT INERT"}; inert without: ${if culprits == [ ] then "(no single one)" else lib.concatStringsSep ", " culprits}\n")
    + "  ${lib.concatStringsSep ", " (builtins.attrNames s.modules)}\n";
in
lib.concatStrings (lib.mapAttrsToList report sets)
