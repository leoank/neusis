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
    # Mapping hm feature bundles to machines
    machineToBundlesMap = {
      rogue = [
        self.neusis.features.agnostic.nix-pkgs
        self.neusis.features.hm.mac-app-util
        self.neusis.users.ank.hmBundles.kalam-ide
        self.neusis.users.ank.hmBundles.neusis-cli
        self.neusis.users.ank.hmBundles.yajna
        self.neusis.users.ank.hmBundles.terminal-life
        self.neusis.users.ank.hmBundles.agent-harness
        self.neusis.users.ank.hmBundles.saarthi-node
        self.neusis.users.ank.hmBundles.sandhi-rogue
        self.neusis.users.ank.hmBundles.nitya-node-rogue
        self.neusis.users.ank.hmBundles.darwin-tools
        self.neusis.users.ank.hmBundles.theming
        self.neusis.users.ank.hmBundles.browsers
        self.neusis.users.ank.hmBundles.casks
        self.neusis.users.ank.hmBundles.secrets
        self.neusis.users.ank.hmBundles.mail
        self.neusis.users.ank.hmBundles.tailnet-admin
        self.neusis.users.ank.hmBundles.cargo-sweep
        ./_packages.nix
      ];
      # Headless cloud host: shell/editor/CLI bundles only — no GUI, casks
      # or personal tokens (the `secrets` bundle needs ank's private key).
      # (no `yajna` for now: 0.7.1 fails to build for aarch64-linux)
      ghost001 = [
        self.neusis.features.agnostic.nix-pkgs
        self.neusis.users.ank.hmBundles.kalam-ide
        self.neusis.users.ank.hmBundles.neusis-cli
        self.neusis.users.ank.hmBundles.terminal-life
        # Claude Code and the hooks for the saarthi node's sessions.
        self.neusis.users.ank.hmBundles.agent-harness
        self.neusis.users.ank.hmBundles.saarthi-node-ghost001
        self.neusis.users.ank.hmBundles.sandhi-ghost001
        self.neusis.users.ank.hmBundles.server
      ];
      # N1X laptop live disk (GNOME): the workstation bundles for sessions on the machine. Its
      # home secrets decrypt with curiosity's own user key (secrets-curiosity), not ank's.
      curiosity = [
        self.neusis.features.agnostic.nix-pkgs
        self.neusis.users.ank.hmBundles.kalam-ide
        self.neusis.users.ank.hmBundles.neusis-cli
        self.neusis.users.ank.hmBundles.yajna
        self.neusis.users.ank.hmBundles.terminal-life
        self.neusis.users.ank.hmBundles.secrets-curiosity
        self.neusis.users.ank.hmBundles.git-signing-curiosity
        self.neusis.users.ank.hmBundles.gh-curiosity
        self.neusis.users.ank.hmBundles.github-ssh-curiosity
        self.neusis.users.ank.hmBundles.agent-harness
        self.neusis.users.ank.hmBundles.saarthi-node-curiosity
        self.neusis.users.ank.hmBundles.sandhi-curiosity
      ];
    };
  };
}
