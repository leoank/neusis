# ank: who he is for neusisOS (name, shell, ssh keys) and which home bundles each machine
# gets. The bundles live beside this file, grouped by topic: shell/ (terminal, git, zsh),
# dev/ (agents, yajna, neusis tools, cargo-sweep), services/ (saarthi, sandhi, nitya,
# tailnet admin), desktop/, mail/, secrets.nix and server.nix; keys/ holds his ssh keys.
{ self, inputs, lib, ... }:
let
  # nixpkgs with neusis's overlays, which every home of ank's makes for itself
  nix.neusis.nix.enable = true;
in
{
  # Configuring user for neusisOS
  flake.neusis.users.ank.neusisOS = {
    username = "ank";
    fullName = "Ankur Kumar";
    shell = "zsh";
    # These keys will be used for configuring - git, ssh, secrets ...
    sshKeys = [
      ./keys/id_rsa.pub
      ./keys/id_ed25519.pub
      ./keys/id2_ed25519.pub
      # curiosity's user key (machines/curiosity.nix), so ank logs in from there.
      ../../secrets/ank/curiosityUserKey.pub
    ];
    # Mapping hm feature bundles to machines: what every machine of ank's gets, then each
    # machine's additions and its host bundle (hosts/<host>.nix), which names the machine for
    # the services and holds what only that machine has.
    machineToBundlesMap =
      let
        b = self.neusis.users.ank.hmBundles;
        everywhere = [
          nix
          b.kalam-ide
          b.neusis-cli
          b.terminal-life
          # Claude Code, and the hooks for the saarthi node's sessions.
          b.agent-harness
          b.saarthi-node
          b.sandhi
        ];
        # ank's home secrets (agenix in his home) and his services' keys among them, on the
        # machines that decrypt them: with his own key, or the machine's user key.
        homeSecrets = [
          b.secrets
          b.saarthi-node-secrets
          b.sandhi-secrets
        ];
      in
      {
        rogue =
          everywhere
          ++ homeSecrets
          ++ [
            b.host-rogue
            b.deskflow
            self.homeModules.mac-app-util
            b.yajna
            b.nitya-node
            b.darwin-tools
            b.theming
            b.browsers
            b.casks
            b.mail
            b.tailnet-admin
            b.cargo-sweep
            (import ./_packages.nix { inherit inputs; })
          ];
        # Headless cloud host: no GUI, casks or home secrets (the `secrets` bundle needs ank's
        # private key; its services' keys are ghost001's own secrets), and a lean home.
        # (no `yajna` for now: 0.7.1 fails to build for aarch64-linux)
        ghost001 = everywhere ++ [
          b.host-ghost001
          b.server
          # yajna's hub (dev/yajna.nix, yajna ADR-0050)
          b.yajna-hub
        ];
        # N1X laptop (GNOME): the workstation bundles for sessions on the machine. Its home
        # secrets decrypt with curiosity's own user key (hosts/curiosity.nix), not ank's.
        curiosity =
          everywhere
          ++ homeSecrets
          ++ [
            b.host-curiosity
            b.deskflow
            b.yajna
            b.theming
            b.browsers
            (import ./_packages.nix { inherit inputs; })
          ];
      }
      # The LMB sparks (hosts/lgspark.nix, ADR-0028): the shell, the editor and the agents, behind
      # a swapped $HOME in proot; of the home secrets only gh and atuin, with each spark's own key.
      # sandhi (no TUN there: no root), its state and socket on the spark's /ssd; no nitya.
      # saarthi's node and sandhi run under dinit on the sparks, the node with its own token,
      # which the host bundle imports.
      // lib.genAttrs [ "lgspark1" "lgspark3" "lgspark4" "lgspark5" ] (name: [
        nix
        b.kalam-ide
        b.neusis-cli
        b.terminal-life
        b.agent-harness
        b.secrets-base
        b.sandhi
        b.sandhi-secrets
        b."host-${name}"
      ])
      # The lab's servers (hosts/cslab.nix): a lean server home like ghost001's, with saarthi's
      # node and sandhi, their keys home secrets decrypted with each server's own user key.
      // lib.genAttrs [ "oppy" "spirit" "karkinos" ] (name: [
        nix
        b.kalam-ide
        b.neusis-cli
        b.terminal-life
        b.agent-harness
        b.saarthi-node
        b.saarthi-node-secrets
        b.sandhi
        b.sandhi-secrets
        b.server
        b."host-${name}"
      ]);
  };
}
