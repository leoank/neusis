# saarthi node — the daemon (`saarthi-node serve`) that observes and gates this machine's
# Claude Code sessions and streams them to the hub on ghost001 (saarthi ADR-0041), and puts
# `saarthi` on PATH for `saarthi run`, `saarthi ctl` and `saarthi tui`, and `saarthi-node` for
# `saarthi-node hooks` (saarthi ADR-0083). One bundle for every machine; what
# differs comes from the host bundle (host.nix): the node's name and its tokens
# (`saarthi<Name>NodeToken`, `saarthi<Name>ClientToken`, also in the hub's token files), where
# they are decrypted, and whether the hub runs on this machine.
#
# On macOS with ank's home secrets (rogue) the node runs from a copy of saarthi-node signed with
# ank's fixed identity, so its Local Network grant survives saarthi updates (ADR-0022,
# docs/darwin-signing.md; EXP-20261207-spatnj checks it).
{ self, lib, ... }:
let
  # The node's tokens, named after the machine: saarthi<Name>NodeToken, saarthi<Name>ClientToken.
  tokens =
    name:
    let
      Name = lib.toUpper (lib.substring 0 1 name) + lib.substring 1 (-1) name;
    in
    {
      nodeToken = "saarthi${Name}NodeToken";
      clientToken = "saarthi${Name}ClientToken";
    };
in
{
  flake.neusis.users.ank.hmBundles.saarthi-node =
    {
      config,
      inputs,
      lib,
      pkgs,
      ...
    }:
    let
      h = config.ank.host;
      inherit (tokens h.name) nodeToken clientToken;
      home = h.secrets == "home";
      # A home secret's path, or the machine's own secret owned by ank.
      secretPath = name: if home then config.age.secrets.${name}.path else "/run/agenix/${name}";
      hub = if h.runsSaarthiHub then "http://127.0.0.1:7700" else "http://saarthi-hub:7700";
    in
    {
      imports = [ inputs.saarthi.homeModules.saarthi-node ];

      services.saarthi-node = lib.mkMerge [
        {
          enable = true;
          # The hub's own name on the leoank tailnet (its tsnet identity on ghost001).
          inherit hub;
          tokenFile = secretPath nodeToken;
          inherit (h) name;
          # A shell on this machine from the app, through the hub (saarthi ADR-0054).
          terminal = true;
          # The saarthi live checks start throwaway sessions here; the live hub must not
          # list them or push their turns to the phone (saarthi ADR-0028).
          ignoreCwd = [ "*/target/live-work-*" ];
          # The phone may start sessions in any repo under ~/workspace (saarthi ADR-0034).
          # `claude` is the login shell's, the profile's wrapper with the plugins, which
          # runs claude directly when its input is not a terminal.
          spawnRoots = [ "${config.home.homeDirectory}/workspace" ];
        }
        # A machine with ank's Claude login: as `saarthi-<host>` on leoank, where the hub is
        # `saarthi-hub`, and the account's rate limits as health, the access token read from
        # the keychain or credentials file, never written (saarthi ADR-0030).
        (lib.mkIf (!h.runsSaarthiHub) {
          tailnet = {
            enable = true;
            authKeyFile = secretPath "saarthiNodeTailnetKey";
          };
          claudeUsage = true;
        })
        # macOS only: hold the machine out of idle sleep while a session is busy (saarthi
        # ADR-0031), and a confined way to start a session, offered on the app's New session
        # (saarthi ADR-0038, checked live in saarthi's AGS-20261107-413qp0): seatbelt through
        # mxc, its own Claude config under the state directory, all egress, the nix store and
        # daemon, the profile's tools, git identity, the SSH agent (push without the keys), and
        # CLAUDE.md, skills, commands and agents.
        (lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
          keepAwake = true;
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
        })
      ];

      # On Linux the agenix user unit decrypts the tokens; start after it.
      systemd.user.services.saarthi-node.Unit = lib.mkIf (home && pkgs.stdenv.hostPlatform.isLinux) {
        Wants = [ "agenix.service" ];
        After = [ "agenix.service" ];
      };

      # `saarthi ctl`, `tui`, `connect` and `cp` with this machine's client token (unless
      # `ank.host.saarthiCtl` is off). They reach the hub through the CLI's own identity on the
      # leoank tailnet (saarthi ADR-0085: `saarthi agent`, joining as saarthi-cli-<host> with the
      # node's auth key the first time), whatever network the machine is on; `hub`, by its
      # system-tailnet name, is for `--direct`. The hub's own machine reaches it over loopback.
      xdg.configFile."saarthi/ctl.toml" = lib.mkIf h.saarthiCtl {
        text =
          if h.runsSaarthiHub then
            ''
              hub = "http://127.0.0.1:7700"
              direct = true
              token_file = "${secretPath clientToken}"
            ''
          else
            ''
              tailnet_hub = "${hub}"
              tailnet_authkey_file = "${secretPath "saarthiNodeTailnetKey"}"
              hub = "http://ghost001:7700"
              token_file = "${secretPath clientToken}"
            '';
      };
    };

  # The node's tokens as home secrets (with the `secrets` bundle, where the home has them;
  # ghost001's are its system secrets).
  flake.neusis.users.ank.hmBundles.saarthi-node-secrets =
    {
      config,
      inputs,
      lib,
      pkgs,
      ...
    }:
    let
      h = config.ank.host;
      home = h.secrets == "home";
      inherit (tokens h.name) nodeToken clientToken;
      # ADR-0022, ADR-0033: the node daemon, saarthi-node, signed as dev.leoank.saarthi into
      # a fixed path outside the store by the home's signing job, with ank's key. Since
      # saarthi ADR-0083 the package has two binaries: `saarthi-node`, the daemon and shell
      # holder, which the Local Network grant is about, and `saarthi`, what ank types
      # (`saarthi run`, `saarthi ctl`, `saarthi tui`), run as built.
      saarthi = inputs.saarthi.packages.${pkgs.stdenv.hostPlatform.system}.saarthi;
      # `bin/saarthi-node` for the node and the shell holder: the signed copy once the job
      # has made it (before the first signing, the store build). It names the build, so a
      # saarthi update still changes the node's agent and home-manager reloads it.
      nodeScript = config.neusis.signing.programs.saarthi-node.launcher;
      # The package the node module runs and puts on the PATH: that and the client.
      signedSaarthi = pkgs.symlinkJoin {
        name = "saarthi";
        paths = [
          nodeScript
          (pkgs.runCommand "saarthi-client" { } ''
            mkdir -p $out/bin
            ln -s ${saarthi}/bin/saarthi $out/bin/saarthi
          '')
        ];
        passthru = { inherit nodeScript; };
        meta.mainProgram = "saarthi";
      };
      # Explicit stable paths on Darwin: the default agenix path is under
      # `$(getconf DARWIN_USER_TEMP_DIR)`, which a quoted launchd argument would not expand.
      at =
        file:
        lib.optionalAttrs pkgs.stdenv.hostPlatform.isDarwin {
          path = "${config.home.homeDirectory}/.config/saarthi/${file}";
        };
    in
    {
      imports = [ self.homeModules.signing ];

      age.secrets = lib.mkMerge [
        (lib.mkIf home {
          ${nodeToken} = {
            rekeyFile = ../../../secrets/ank + "/${nodeToken}.age";
          }
          // at "node-token";
        })
        # `saarthi ctl` and `saarthi tui` on this machine: `<host>-ctl` in the hub's
        # saarthiClientTokens.
        (lib.mkIf (home && h.saarthiCtl) {
          ${clientToken} = {
            rekeyFile = ../../../secrets/ank + "/${clientToken}.age";
          }
          // at "client-token";
        })
        (lib.mkIf home {
          # The node's own identity on ank's leoank tailnet, where the hub has one too
          # (saarthi-hub, ADR-0048), so it reaches the hub whatever tailnet the machine is on.
          # The auth key is anklab's leoank one, used for the first join and if the tailnet
          # logs the identity out; the identity's state is kept in ~/.local/state/saarthi/tailnet.
          saarthiNodeTailnetKey = {
            rekeyFile = ../../../secrets/anklab/leoankTsAuthKey.age;
          }
          // at "tailnet-authkey";
        })
        # The macOS sandbox's Claude login: a long-lived token from `claude setup-token` that
        # never goes inside; the sandbox holds a dummy and the node's proxy adds this token to
        # its API requests (saarthi ADR-0038, ADR-0050). Under a hub token the hub adds its
        # own and this file is not read (saarthi ADR-0051).
        (lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
          saarthiSandboxClaudeToken = {
            rekeyFile = ../../../secrets/ank/saarthiSandboxClaudeToken.age;
            path = "${config.home.homeDirectory}/.config/saarthi/sandbox-claude-token";
          };
        })
      ];

      # The node runs the signed copy where the home signs (its key is in the `secrets`
      # bundle); the job reloads the node onto each new copy.
      services.saarthi-node.package = lib.mkIf config.neusis.signing.enable signedSaarthi;
      neusis.signing.programs.saarthi-node = lib.mkIf config.neusis.signing.enable {
        identifier = "dev.leoank.saarthi";
        program = "${saarthi}/bin/saarthi-node";
        restart = [ "org.nix-community.home.saarthi-node" ];
      };
    };
}
