# ank: who he is for neusisOS (name, shell, ssh keys) and which home bundles each machine
# gets. The bundles live beside this file, grouped by topic: shell/ (terminal, git, zsh),
# dev/ (agents, yajna, neusis tools, cargo-sweep), services/ (saarthi, sandhi, nitya,
# tailnet admin), desktop/, mail/, secrets.nix and server.nix; keys/ holds his ssh keys.
{ self, ... }:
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
          self.neusis.features.agnostic.nix-pkgs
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
            self.neusis.features.hm.mac-app-util
            b.yajna
            b.nitya-node
            b.darwin-tools
            b.theming
            b.browsers
            b.casks
            b.mail
            b.tailnet-admin
            b.cargo-sweep
            ./_packages.nix
          ];
        # Headless cloud host: no GUI, casks or home secrets (the `secrets` bundle needs ank's
        # private key; its services' keys are ghost001's own secrets), and a lean home.
        # (no `yajna` for now: 0.7.1 fails to build for aarch64-linux)
        ghost001 = everywhere ++ [
          b.host-ghost001
          b.server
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
            ./_packages.nix
          ];
      };
  };
}
