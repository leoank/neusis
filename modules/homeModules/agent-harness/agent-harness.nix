# Neusis agent-harness home-manager module.
# Ports `homes/ank/configs/agent_harness/` into a single opt-in
# umbrella. Wires up several LLM CLIs (claude-code, opencode,
# gemini-cli, antigravity-cli, pi, hermes) and a curated bundle of related tooling
# (agent-deck, spec-kit, skills, qmd).
#
# Layout:
#
#   neusis.agent-harness.enable     → install the always-on extras
#                                      (agent-deck, spec-kit, …) +
#                                      shared AGENTS.md / skills /
#                                      commands / agents dirs.
#   neusis.agent-harness.tools.<x>.enable
#                                    → configure a specific agent.
#
# On Linux every agent CLI except claude is wrapped via `jail-nix` so it can
# only read/write its own config dir + the current working tree. On Darwin
# the unwrapped packages are used (no jail support). claude is unwrapped on
# both until it moves to mxc confinement (saarthi launch profiles).
{ ... }:
{
  flake-file.inputs = {
    jail-nix.url = "sourcehut:~alexdavid/jail.nix";
  };

  flake.homeModules.agent-harness =
    {
      config,
      lib,
      pkgs,
      inputs,
      ...
    }:
    let
      cfg = config.neusis.agent-harness;

      # --- per-host helpers (Linux: jail; Darwin: identity) ---

      jail = inputs.jail-nix.lib.init pkgs;
      system = pkgs.stdenv.hostPlatform.system;

      llmPkgs = inputs.llm-agents.packages.${system};

      # Common runtime tools every jailed agent gets access to.
      commonPkgs = with pkgs; [
        bashInteractive
        curl
        wget
        jq
        git
        which
        ripgrep
        gnugrep
        gawkInteractive
        ps
        findutils
        gzip
        unzip
        gnutar
        diffutils
        nh
      ];

      commonJailOptions = with jail.combinators; [
        network
        time-zone
        no-new-session
        mount-cwd
      ];

      # Wrap `agentPkg` in a jail that can read/write the given
      # `stateDirs` (paths under $HOME) and gets `commonPkgs +
      # extraPkgs` available inside. Identity function on Darwin.
      mkJailed =
        name: agentPkg: stateDirs: extraPkgs:
        if pkgs.stdenv.hostPlatform.isDarwin then
          agentPkg
        else
          jail name agentPkg (
            with jail.combinators;
            commonJailOptions
            ++ map (d: readwrite (noescape d)) stateDirs
            ++ [
              (add-pkg-deps commonPkgs)
              (add-pkg-deps extraPkgs)
            ]
          );

      # --- per-agent wrapped packages ---

      # claude is no longer jailed on Linux (Ank, 2026-11-11): it is to move to mxc confinement
      # through saarthi's launch profiles, which have no Linux (bubblewrap) backend yet, and
      # `saarthi run` cannot pick a profile; until then the plain package, as on Darwin. The other
      # agents keep their jails.
      claudePkg = llmPkgs.claude-code;

      # `claude` under `saarthi run` (tools.claude.saarthi): the session gets a
      # PTY the saarthi node daemon can interrupt and kill from the phone, and
      # still works when no daemon runs. Only at a terminal: without one
      # (`claude -p … | jq`, scripts) there is nothing to mirror, and a PTY
      # would mix stderr into stdout, so claude runs directly.
      claudeRunPkg = pkgs.writeShellApplication {
        name = "claude";
        # home-manager picks how to load plugins and MCP servers by the version.
        derivationArgs.version = lib.getVersion claudePkg;
        text = ''
          if [ -t 0 ] && [ -t 1 ] && [ -z "''${SAARTHI_RUN:-}" ]; then
            exec ${lib.getExe' cfg.tools.claude.saarthi.package "saarthi"} run --command ${lib.getExe' claudePkg "claude"} -- "$@"
          fi
          exec ${lib.getExe' claudePkg "claude"} "$@"
        '';
      };

      opencodePkg = mkJailed "opencode" llmPkgs.opencode [
        "~/.config/opencode"
        "~/.local/share/opencode"
        "~/.local/state/opencode"
      ] cfg.tools.opencode.extraPkgs;

      geminiPkg = mkJailed "gemini" llmPkgs.gemini-cli [
        "~/.gemini"
      ] cfg.tools.gemini.extraPkgs;

      # Antigravity CLI (`agy`) shares `~/.gemini` with gemini-cli but
      # keeps its own settings/skills paths under it.
      antigravityPkg = mkJailed "agy" llmPkgs.antigravity-cli [
        "~/.gemini"
      ] cfg.tools.antigravity.extraPkgs;

      piPkg = mkJailed "pi" llmPkgs.pi [
        "~/.pi"
      ] cfg.tools.pi.extraPkgs;

      # NOTE: legacy `cli_agents.nix` passed `pi_pkg` as the source
      # for the hermes jail (likely a typo). We use `hermes-agent`
      # here, matching the variable name.
      hermesPkg = mkJailed "hermes" llmPkgs.hermes-agent [
        "~/.hermes"
      ] cfg.tools.hermes.extraPkgs;
    in
    {
      options.neusis.agent-harness = {
        enable = lib.mkEnableOption ''
          neusis-curated agent-harness extras (agent-deck, spec-kit,
          skills, qmd) plus the shared
          AGENTS.md / skills / commands / agents directories used by
          every enabled agent. Independent of the per-agent
          `tools.<x>.enable` flags — both layers are opt-in
        '';

        agentsDir = lib.mkOption {
          type = lib.types.path;
          default = ./agents;
          defaultText = lib.literalExpression "./agents";
          description = ''
            Directory of per-task agent definitions, linked into
            each enabled agent's expected location (e.g.
            `~/.gemini/agents`, `xdg.configFile."opencode/agents"`).
          '';
        };

        commandsDir = lib.mkOption {
          type = lib.types.path;
          default = ./commands;
          defaultText = lib.literalExpression "./commands";
          description = ''
            Directory of slash-commands / prompt templates, linked
            into each enabled agent's expected location.
          '';
        };

        skillsDir = lib.mkOption {
          type = lib.types.path;
          default = ./skills;
          defaultText = lib.literalExpression "./skills";
          description = ''
            Directory of skill packages (`skill-creator` ships
            here), linked into each enabled agent's expected
            location.
          '';
        };

        agentsMd = lib.mkOption {
          type = lib.types.path;
          default = ./AGENTS.md;
          defaultText = lib.literalExpression "./AGENTS.md";
          description = ''
            Behavioral guidelines markdown, copied to each agent's
            expected path (CLAUDE.md / GEMINI.md / AGENTS.md).
          '';
        };

        tools = {
          claude = {
            enable = lib.mkEnableOption "Claude Code CLI";
            saarthi = {
              enable = lib.mkEnableOption ''
                running `claude` at a terminal under `saarthi run`, a PTY the saarthi
                node daemon (`services.saarthi-node`) can interrupt and kill.
                Without the daemon the session works as usual; without a
                terminal, claude runs directly
              '';
              package = lib.mkOption {
                type = lib.types.package;
                default = inputs.saarthi.packages.${system}.saarthi;
                defaultText = lib.literalExpression "inputs.saarthi.packages.\${system}.saarthi";
                description = "The saarthi package providing `saarthi run`.";
              };
            };
            settings = lib.mkOption {
              type = lib.types.attrs;
              default = {
                hooks = {
                  PostToolUse = [ ];
                  PreToolUse = [ ];
                };
                includeCoAuthoredBy = false;
                permissions = {
                  defaultMode = "acceptEdits";
                };
                theme = "dark";
              };
              description = "Contents of `~/.claude/settings.json` (via `programs.claude-code.settings`).";
            };
            mcpServers = lib.mkOption {
              type = lib.types.attrsOf lib.types.attrs;
              default = { };
              example = lib.literalExpression ''
                {
                  playwright = {
                    command = lib.getExe pkgs.playwright-mcp;
                    args = [ "--headless" "--isolated" ];
                  };
                }
              '';
              description = ''
                MCP servers for Claude Code (via
                `programs.claude-code.mcpServers`), keyed by server name.
                Each value is the server's entry in `.mcp.json`; `type`
                defaults to `stdio` when `command` is set.
              '';
            };
          };

          opencode = {
            enable = lib.mkEnableOption "Opencode CLI";
            extraPkgs = lib.mkOption {
              type = lib.types.listOf lib.types.package;
              default = [ ];
              description = "Extra packages added to opencode's jail (Linux only).";
            };
            settings = lib.mkOption {
              type = lib.types.attrs;
              default = {
                autoshare = false;
                autoupdate = false;
              };
              description = "Contents of opencode's settings file.";
            };
          };

          gemini = {
            enable = lib.mkEnableOption "Gemini CLI";
            extraPkgs = lib.mkOption {
              type = lib.types.listOf lib.types.package;
              default = [ ];
              description = "Extra packages added to gemini's jail (Linux only).";
            };
            settings = lib.mkOption {
              type = lib.types.attrs;
              default = {
                context.loadMemoryFromIncludeDirectories = true;
                general = {
                  preferredEditor = "nvim";
                  previewFeatures = true;
                  vimMode = true;
                };
                ide.enabled = true;
                privacy.usageStatisticsEnabled = false;
                security.auth.selectedType = "oauth-personal";
              };
              description = "Gemini CLI settings.";
            };
          };

          antigravity = {
            enable = lib.mkEnableOption "Antigravity CLI (`agy`)";
            extraPkgs = lib.mkOption {
              type = lib.types.listOf lib.types.package;
              default = [ ];
              description = "Extra packages added to antigravity's jail (Linux only).";
            };
            settings = lib.mkOption {
              type = lib.types.attrs;
              default = { };
              description = "Contents of `~/.gemini/antigravity-cli/settings.json`.";
            };
          };

          pi = {
            enable = lib.mkEnableOption "pi agent";
            extraPkgs = lib.mkOption {
              type = lib.types.listOf lib.types.package;
              default = [ ];
              description = "Extra packages added to pi's jail (Linux only).";
            };
            settings = lib.mkOption {
              type = lib.types.attrs;
              default = {
                defaultThinkingLevel = "medium";
                theme = "dark";
                compaction = {
                  enabled = true;
                  reserveTokens = 16384;
                  keepRecentTokens = 20000;
                };
                retry = {
                  enabled = true;
                  maxRetries = 3;
                };
                warnings.anthropicExtraUsage = true;
                packages = [
                  "pi-subagents"
                  "pi-mcp-adapter"
                ];
              };
              description = "Contents of `~/.pi/agent/settings.json`.";
            };
            models = lib.mkOption {
              type = lib.types.attrs;
              default = {
                providers.lmstudio = {
                  baseUrl = "http://localhost:1234/v1";
                  api = "openai-completions";
                  apiKey = "lm-studio";
                  models = [
                    {
                      id = "google/gemma-4-e4b";
                      input = [
                        "text"
                        "image"
                      ];
                    }
                  ];
                };
              };
              description = "Contents of `~/.pi/agent/models.json`.";
            };
          };

          hermes = {
            enable = lib.mkEnableOption "hermes agent";
            extraPkgs = lib.mkOption {
              type = lib.types.listOf lib.types.package;
              default = [ ];
              description = "Extra packages added to hermes's jail (Linux only).";
            };
          };
        };
      };

      config = lib.mkMerge [
        # Umbrella bundle: always-on extras shared by every agent.
        (lib.mkIf cfg.enable {
          home.packages = with llmPkgs; [
            #agent-deck
            spec-kit
            skills
            qmd
          ];
        })

        # claude-code.
        (lib.mkIf cfg.tools.claude.enable {
          programs.claude-code = {
            enable = true;
            package = if cfg.tools.claude.saarthi.enable then claudeRunPkg else claudePkg;
            skills = cfg.skillsDir;
            commandsDir = cfg.commandsDir;
            agentsDir = cfg.agentsDir;
            inherit (cfg.tools.claude) settings mcpServers;
          };
          # NOTE: legacy path is `.calude/CLAUDE.md` (typo
          # preserved). `programs.claude-code` already manages
          # `~/.claude/`; this is the only place the umbrella's
          # `agentsMd` is bound for claude.
          home.file.".claude/CLAUDE.md".source = cfg.agentsMd;

          # Claude Code's first-run setup (a theme, then how to sign in) is
          # recorded in ~/.claude.json, its own state file, which a wiped
          # home (curiosity's live disk) starts without: interactive claude
          # then asks again even under `saarthi run`, whose account token is
          # already in its environment. The flag is merged into the live
          # file, never linked (claude rewrites it); a file that is not
          # JSON is left for claude to deal with.
          home.activation.claudeOnboarded = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
            target=${lib.escapeShellArg "${config.home.homeDirectory}/.claude.json"}
            jq=${lib.getExe pkgs.jq}
            if [ ! -e "$target" ]; then
              run ${pkgs.coreutils}/bin/install -Dm600 $VERBOSE_ARG \
                ${pkgs.writeText "claude-onboarded.json" (builtins.toJSON { hasCompletedOnboarding = true; })} "$target"
            elif [ ! -L "$target" ] && ! "$jq" -e '.hasCompletedOnboarding == true' "$target" >/dev/null 2>&1 \
                && "$jq" -e 'type == "object"' "$target" >/dev/null 2>&1; then
              merged=$(mktemp)
              "$jq" '.hasCompletedOnboarding = true' "$target" > "$merged"
              run ${pkgs.coreutils}/bin/install -m600 $VERBOSE_ARG "$merged" "$target"
              rm -f "$merged"
            fi
          '';
        })

        # Install claude's settings.json as a real file, not a symlink.
        # HM's link resolves to a file directly in /nix/store, and Claude
        # Code watches the directory of the *resolved* path: every session
        # then re-lists and lstats the whole store (~186k entries),
        # idling at 400%+ CPU and growing a 10+ GB heap over a few hours.
        # The file is overwritten on every switch, as the symlink was.
        (
          let
            cc = config.programs.claude-code;
            target = "${cc.configDir}/settings.json";
          in
          lib.mkIf (cfg.tools.claude.enable && (cc.settings != { } || cc.marketplaces != { })) {
            home.file.${target}.enable = false;
            home.activation.claudeSettings = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
              run ${pkgs.coreutils}/bin/install -Dm644 $VERBOSE_ARG \
                ${config.home.file.${target}.source} ${lib.escapeShellArg target}
            '';
          }
        )

        # opencode.
        (lib.mkIf cfg.tools.opencode.enable {
          programs.opencode = {
            enable = true;
            package = opencodePkg;
            inherit (cfg.tools.opencode) settings;
          };
          xdg.configFile = {
            "opencode/commands".source = cfg.commandsDir;
            "opencode/agents".source = cfg.agentsDir;
            "opencode/skills".source = cfg.skillsDir;
            "opencode/AGENTS.md".source = cfg.agentsMd;
          };
        })

        # gemini-cli. HM 26.05 renamed the module to `antigravity-cli`;
        # the package is still gemini-cli, so keep writing the legacy
        # `~/.gemini/` layout (the jailed wrapper's name differs from
        # "gemini-cli", so the auto-detection isn't relied on).
        (lib.mkIf cfg.tools.gemini.enable {
          programs.antigravity-cli = {
            enable = true;
            package = geminiPkg;
            useLegacyGeminiConfig = true;
            context.GEMINI = cfg.agentsMd;
            inherit (cfg.tools.gemini) settings;
          };
          home.file = {
            ".gemini/agents".source = cfg.agentsDir;
            ".gemini/commands".source = cfg.commandsDir;
            ".gemini/skills".source = cfg.skillsDir;
          };
        })

        # antigravity-cli. Installed as a plain package: HM's
        # `programs.antigravity-cli` is already taken by gemini above (one
        # module, one package), so the native layout is written by hand —
        # settings.json + skills dir, matching what the HM module does when
        # `useLegacyGeminiConfig = false`. Context (`~/.gemini/GEMINI.md`) is
        # shared with gemini-cli; only written here if gemini is off.
        #
        # settings.json is agy's own state (it rewrites the file to record
        # `trustedWorkspaces`), so it is not linked: a link would be
        # replaced by agy and then clobber the previous `.bak` on the next
        # switch. The declared settings are merged into the live file
        # instead, declared keys winning; with none declared it is left alone.
        (lib.mkIf cfg.tools.antigravity.enable {
          home.packages = [ antigravityPkg ];
          home.file = {
            ".gemini/config/skills".source = cfg.skillsDir;
            ".gemini/GEMINI.md" = lib.mkIf (!cfg.tools.gemini.enable) { source = cfg.agentsMd; };
          };
          home.activation.antigravitySettings = lib.mkIf (cfg.tools.antigravity.settings != { }) (
            let
              declared = pkgs.writeText "antigravity-settings.json" (
                builtins.toJSON cfg.tools.antigravity.settings
              );
              target = "${config.home.homeDirectory}/.gemini/antigravity-cli/settings.json";
            in
            lib.hm.dag.entryAfter [ "linkGeneration" ] ''
              target=${lib.escapeShellArg target}
              merged=$(mktemp)
              if [ -s "$target" ]; then
                ${lib.getExe pkgs.jq} -s '.[0] * .[1]' "$target" ${declared} > "$merged"
              else
                cat ${declared} > "$merged"
              fi
              run rm -f $VERBOSE_ARG "$target"
              run ${pkgs.coreutils}/bin/install -Dm600 $VERBOSE_ARG "$merged" "$target"
              rm -f "$merged"
            ''
          );
        })

        # pi agent (jailed package + settings.json / models.json).
        (lib.mkIf cfg.tools.pi.enable {
          home.packages = [ piPkg ];
          home.file = {
            ".pi/agent/AGENTS.md".source = cfg.agentsMd;
            ".pi/agent/skills".source = cfg.skillsDir;
            ".pi/agent/prompts".source = cfg.commandsDir;
            ".pi/agent/agents".source = cfg.agentsDir;
            ".pi/agent/settings.json".text = builtins.toJSON cfg.tools.pi.settings;
            ".pi/agent/models.json".text = builtins.toJSON cfg.tools.pi.models;
          };
        })

        # hermes agent (jailed package only; no per-agent config yet).
        (lib.mkIf cfg.tools.hermes.enable {
          home.packages = [ hermesPkg ];
        })
      ];
    };
}
