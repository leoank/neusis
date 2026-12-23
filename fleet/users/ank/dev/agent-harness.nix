# ank's coding agents (Claude Code and the others) through the agent-harness home module.
{ self, ... }:
{
  flake.neusis.users.ank.bundles.agent-harness =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      neusis.qmd-reindex.enable = true;
      neusis.agent-harness = {
        enable = true;
        # ank's guidelines, for every agent on every machine
        agentsMd = ./AGENTS.md;

        tools = {
          claude = {
            enable = true;
            # `claude` at a terminal runs under `saarthi run`, so the session can
            # be interrupted and killed from the phone, wherever this home also
            # runs the saarthi node daemon (the saarthi-node bundle: rogue today).
            saarthi.enable = config.services.saarthi-node.enable or false;
            # The yajna repo is a plugin
            # marketplace: its plugin brings the lab-notebook skill and
            # the /yajna:project commands. settings.json is read-only
            # under home-manager, so the plugin is declared here instead
            # of installed with `/plugin install`.
            settings = {
              hooks = {
                PostToolUse = [ ];
                PreToolUse = [ ];
              };
              includeCoAuthoredBy = false;
              permissions.defaultMode = "acceptEdits";
              theme = "dark";
              extraKnownMarketplaces.yajna = {
                source = {
                  source = "github";
                  repo = "leoank/yajna";
                };
                autoUpdate = true;
              };
              enabledPlugins."yajna@yajna" = true;
            };
            # Headless browser for developing/checking web pages (e.g.
            # the docs site). nixpkgs pins its own Chromium, so no
            # `npx` downloads; snapshots go to /tmp, not the repo.
            mcpServers.playwright = {
              command = lib.getExe pkgs.playwright-mcp;
              args = [
                "--headless"
                "--isolated"
                "--output-dir"
                "/tmp/playwright-mcp"
              ];
            };
          };
          opencode.enable = true;
          gemini = {
            enable = true;
            settings = {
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
          };
          antigravity.enable = true;
          pi = {
            enable = true;
            settings = {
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
            models = {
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
          };
          hermes.enable = false;
        };
      };

    };
}
