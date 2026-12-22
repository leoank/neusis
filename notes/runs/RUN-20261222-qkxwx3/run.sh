#!/usr/bin/env bash
# RUN-20261222-qkxwx3: does a module see its class as `_class`, and may `imports` depend on it,
# under NixOS, nix-darwin and home-manager at the flake's locked inputs? Eval only, no build.
# Run from the repo root: nix develop -c notes/runs/RUN-20261222-qkxwx3/run.sh
set -u
root=$(git rev-parse --show-toplevel)
out=${YAJNA_RUN_DIR:-$(dirname "$0")}
log=$out/result.txt
: > "$log"

probe='
  probe = { _class, lib, ... }: {
    options.probe.class = lib.mkOption { type = lib.types.str; };
    imports =
      lib.optional (_class == "nixos") { systemd.services.probe.script = "true"; }
      ++ lib.optional (_class == "darwin") { launchd.daemons.probe.command = "true"; }
      ++ lib.optional (_class == "homeManager") { home.sessionVariables.PROBE = "hm"; };
    config.probe.class = _class;
  };
'
pre="let f = builtins.getFlake \"git+file://$root\"; inherit (f.inputs) nixpkgs darwin home-manager; lib = nixpkgs.lib; t = f.neusis.lib.tests; $probe in"

run() { # name, expression
  printf '%s\t' "$1" >> "$log"
  if r=$(nix eval --impure --json --expr "$pre $2" 2> "$out/$1.err"); then
    echo "$r" >> "$log"
  else
    echo "ERROR: $(grep -m1 -E 'error:' "$out/$1.err" | cut -c1-200)" >> "$log"
  fi
}

run nixos '
  let c = (nixpkgs.lib.nixosSystem { modules = [ probe { nixpkgs.hostPlatform = "aarch64-linux"; } ]; }).config;
  in { class = c.probe.class; importApplied = c.systemd.services ? probe; }'

run darwin '
  let c = (darwin.lib.darwinSystem { system = "aarch64-darwin"; modules = [ probe { system.stateVersion = 5; } ]; }).config;
  in { class = c.probe.class; importApplied = c.launchd.daemons ? probe; }'

run hm-standalone '
  let c = (home-manager.lib.homeManagerConfiguration {
        pkgs = nixpkgs.legacyPackages.aarch64-darwin;
        modules = [ probe { home.username = "p"; home.homeDirectory = "/Users/p"; home.stateVersion = "25.11"; } ];
      }).config;
  in { class = c.probe.class; importApplied = (c.home.sessionVariables.PROBE or null) == "hm"; }'

run hm-in-nixos '
  let c = (nixpkgs.lib.nixosSystem { modules = [
        home-manager.nixosModules.home-manager
        { nixpkgs.hostPlatform = "aarch64-linux"; users.users.p.isNormalUser = true;
          home-manager.users.p = { imports = [ probe ]; home.stateVersion = "25.11"; }; }
      ]; }).config.home-manager.users.p;
  in { class = c.probe.class; importApplied = (c.home.sessionVariables.PROBE or null) == "hm"; }'

# through the neusis test evaluators (the fixture bases and the builders'"'"' specialArgs)
run neusis-evalNixos '
  let c = t.evalNixos { modules = [ probe ]; };
  in { class = c.probe.class; importApplied = c.systemd.services ? probe; }'

run neusis-evalDarwin '
  let c = t.evalDarwin { modules = [ probe ]; };
  in { class = c.probe.class; importApplied = c.launchd.daemons ? probe; }'

# a flake-parts module (the class of the files under modules/), for completeness
run flake-parts '
  (f.inputs.flake-parts.lib.evalFlakeModule { inputs = { inherit (f.inputs) nixpkgs; self = f; }; }
    ({ _class, ... }: { systems = [ ]; flake.probeClass = _class; })).config.flake.probeClass'

cat "$log"
nix eval --impure --raw --expr "let f = builtins.getFlake \"git+file://$root\"; in \"nixpkgs \${f.inputs.nixpkgs.rev} darwin \${f.inputs.darwin.rev} home-manager \${f.inputs.home-manager.rev}\n\"" | tee -a "$log"
