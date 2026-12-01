{ ... }:
{
  # saarthi node — the daemon that observes and gates this machine's Claude Code
  # sessions and streams them to the hub on ghost001. Attached to rogue only
  # (it reads ~/.claude and watches the owner's live sessions). The module comes
  # from the saarthi flake (saarthi ADR-0041) and puts `saarthi` on PATH for
  # `saarthi run`, `saarthi node hooks` and `saarthi ctl`.
  flake.neusis.users.ank.hmBundles.saarthi-node =
    {
      config,
      inputs,
      lib,
      pkgs,
      ...
    }:
    {
      imports = [ inputs.saarthi.homeModules.saarthi-node ];

      # Explicit stable path: the default darwin agenix path is under
      # `$(getconf DARWIN_USER_TEMP_DIR)`, which a quoted launchd argument would
      # not expand (same reason the oci* secrets above pin a path).
      age.secrets.saarthiRogueNodeToken = {
        rekeyFile = ../../../secrets/ank/saarthiRogueNodeToken.age;
        path = "${config.home.homeDirectory}/.config/saarthi/node-token";
      };
      # The Claude login of sandboxed sessions that run under none of the hub's
      # tokens: a long-lived token from `claude setup-token`. It never goes inside:
      # the sandbox holds a dummy and the node's proxy adds this token to its API
      # requests (saarthi ADR-0038, ADR-0050). Under a hub token the hub adds its own
      # and this file is not read (saarthi ADR-0051).
      age.secrets.saarthiSandboxClaudeToken = {
        rekeyFile = ../../../secrets/ank/saarthiSandboxClaudeToken.age;
        path = "${config.home.homeDirectory}/.config/saarthi/sandbox-claude-token";
      };
      # The node's own identity on ank's leoank tailnet, where the hub has one too
      # (saarthi-hub, ADR-0048), so it reaches the hub whatever tailnet this Mac is on.
      # The auth key is anklab's leoank one, used for the first join and if the tailnet
      # logs the identity out; the identity's state is kept in ~/.local/state/saarthi/tailnet.
      age.secrets.saarthiNodeTailnetKey = {
        rekeyFile = ../../../secrets/anklab/leoankTsAuthKey.age;
        path = "${config.home.homeDirectory}/.config/saarthi/tailnet-authkey";
      };
      # `saarthi ctl` and `saarthi tui` on this machine: the hub and this client's token
      # (`rogue-ctl` in the hub's saarthiClientTokens), read from ctl.toml.
      age.secrets.saarthiRogueClientToken = {
        rekeyFile = ../../../secrets/ank/saarthiRogueClientToken.age;
        path = "${config.home.homeDirectory}/.config/saarthi/client-token";
      };
      xdg.configFile."saarthi/ctl.toml".text = ''
        hub = "http://ghost001:7700"
        token_file = "${config.age.secrets.saarthiRogueClientToken.path}"
      '';

      services.saarthi-node = {
        enable = true;
        # The hub's own name on the leoank tailnet (its tsnet identity on ghost001).
        hub = "http://saarthi-hub:7700";
        tokenFile = config.age.secrets.saarthiRogueNodeToken.path;
        name = "rogue";
        # As `saarthi-rogue` on leoank, where the hub is `saarthi-hub`.
        tailnet = {
          enable = true;
          authKeyFile = config.age.secrets.saarthiNodeTailnetKey.path;
        };
        # The saarthi live checks start throwaway sessions here; the live hub must not
        # list them or push their turns to the phone (saarthi ADR-0028).
        ignoreCwd = [ "*/target/live-work-*" ];
        # Every notebook in this Mac's yajna registry, reached from the phone through the
        # hub (saarthi ADR-0052, yajna ADR-0036): the node starts `yajna serve --socket` on
        # the first request and stops it after ten idle minutes.
        services.yajna =
          let
            socket = "~/.local/state/yajna/serve.sock";
          in
          {
            inherit socket;
            start = [
              (lib.getExe inputs.yajna.packages.${pkgs.stdenv.hostPlatform.system}.yajna)
              "serve"
              "--socket"
              socket
            ];
            idle = "10m";
          };
        # Hold the machine out of idle sleep while a session is busy, so a turn
        # finishes and the hub link holds when the screen turns off (saarthi ADR-0031).
        keepAwake = true;
        # A shell on this machine from the app, through the hub (saarthi ADR-0054).
        terminal = true;
        # The phone may start sessions in any repo under ~/workspace (saarthi
        # ADR-0034). `claude` is the login shell's, the profile's wrapper with the
        # plugins, which runs claude directly when its input is not a terminal.
        spawnRoots = [ "${config.home.homeDirectory}/workspace" ];
        # The account's rate limits as health, the access token read from the keychain,
        # never written (saarthi ADR-0030; checked on this login in EXP-20261025-25f6vm).
        claudeUsage = true;
        # A confined way to start a session, offered on the app's New session
        # (saarthi ADR-0038, checked live in saarthi's AGS-20261107-413qp0): seatbelt
        # through mxc, its own Claude config under the state directory, all egress,
        # the nix store and daemon, the profile's tools, git identity, the SSH
        # agent (push without the keys), and CLAUDE.md, skills, commands and agents.
        profiles.sandbox = {
          backend = "seatbelt";
          description = "Confined: the working directory, the nix store, git identity and the SSH agent";
          state_dir = "~/.local/state/saarthi/sandbox";
          token_file = config.age.secrets.saarthiSandboxClaudeToken.path;
          path = [
            "~/.nix-profile/bin"
            "/etc/profiles/per-user/${config.home.username}/bin"
            "/run/current-system/sw/bin"
            "/nix/var/nix/profiles/default/bin"
          ];
          readonly = [
            "/nix/var/nix/profiles"
            "/nix/var/nix/gcroots"
            "/private/etc/profiles"
            "/private/etc/nix"
            "/private/etc/static"
            "/private/var/run/current-system"
            "~/.nix-profile"
            "~/.local/state/nix/profiles"
            "~/.config/git"
            "~/.ssh/config"
            "~/.ssh/known_hosts"
          ];
          claude_files = [
            "CLAUDE.md"
            "skills"
            "commands"
            "agents"
          ];
          env = {
            GIT_CONFIG_GLOBAL = "~/.config/git/config";
            SSH_AUTH_SOCK = "~/.bitwarden-ssh-agent.sock";
          };
        };
      };
    };

  # saarthi node on curiosity (the N1X live disk), as on rogue minus what is macOS-only: no
  # seatbelt sandbox profile, no keepAwake (documented as `caffeinate` on Darwin). The module
  # puts `saarthi` on PATH.
  flake.neusis.users.ank.hmBundles.saarthi-node-curiosity =
    {
      config,
      inputs,
      ...
    }:
    {
      imports = [ inputs.saarthi.homeModules.saarthi-node ];

      # Home-manager secrets (secrets-curiosity); the hub's node tokens file has the same
      # token under `curiosity`, and `curiosity-ctl` is in its client tokens.
      age.secrets.saarthiCuriosityNodeToken.rekeyFile = ../../../secrets/ank/saarthiCuriosityNodeToken.age;
      age.secrets.saarthiCuriosityClientToken.rekeyFile = ../../../secrets/ank/saarthiCuriosityClientToken.age;
      # The node's own identity on ank's leoank tailnet, where the hub has one too
      # (saarthi-hub, ADR-0048), whatever network this laptop is on; anklab's leoank key is
      # for the first join and if the identity is logged out.
      age.secrets.saarthiNodeTailnetKey.rekeyFile = ../../../secrets/anklab/leoankTsAuthKey.age;

      services.saarthi-node = {
        enable = true;
        # The hub's own name on the leoank tailnet (its tsnet identity on ghost001).
        hub = "http://saarthi-hub:7700";
        tokenFile = config.age.secrets.saarthiCuriosityNodeToken.path;
        name = "curiosity";
        # A shell on this machine from the app, through the hub (saarthi ADR-0054).
        terminal = true;
        # As `saarthi-curiosity` on leoank, where the hub is `saarthi-hub`.
        tailnet = {
          enable = true;
          authKeyFile = config.age.secrets.saarthiNodeTailnetKey.path;
        };
        ignoreCwd = [ "*/target/live-work-*" ];
        spawnRoots = [ "${config.home.homeDirectory}/workspace" ];
        claudeUsage = true;
      };
      # The token is decrypted by the agenix user unit; start after it.
      systemd.user.services.saarthi-node.Unit = {
        Wants = [ "agenix.service" ];
        After = [ "agenix.service" ];
      };
      # `saarthi ctl` and `saarthi tui`: the hub and this machine's client token.
      xdg.configFile."saarthi/ctl.toml".text = ''
        hub = "http://ghost001:7700"
        token_file = "${config.age.secrets.saarthiCuriosityClientToken.path}"
      '';
    };

  # saarthi node on ghost001, the hub's own host: headless sessions in ~/workspace there,
  # under the Claude account picked or the node's default set from the app (ghost has no
  # Claude login of its own, so no claudeUsage). A systemd user service, with linger on
  # (machines/ghost001.nix).
  flake.neusis.users.ank.hmBundles.saarthi-node-ghost001 =
    {
      config,
      inputs,
      ...
    }:
    {
      imports = [ inputs.saarthi.homeModules.saarthi-node ];

      services.saarthi-node = {
        enable = true;
        hub = "http://127.0.0.1:7700";
        # A system secret of ghost001's, owned by ank (machines/ghost001.nix); the hub's
        # node tokens file has the same token under `ghost001`.
        tokenFile = "/run/agenix/saarthiGhost001NodeToken";
        name = "ghost001";
        # A shell on this machine from the app, through the hub (saarthi ADR-0054).
        terminal = true;
        ignoreCwd = [ "*/target/live-work-*" ];
        spawnRoots = [ "${config.home.homeDirectory}/workspace" ];
      };
      # `saarthi ctl` and `saarthi tui`: the hub on this host and this machine's client
      # token, a system secret owned by ank (machines/ghost001.nix).
      xdg.configFile."saarthi/ctl.toml".text = ''
        hub = "http://127.0.0.1:7700"
        token_file = "/run/agenix/saarthiGhost001ClientToken"
      '';
    };
}
