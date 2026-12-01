# ank's coding agents (Claude Code and the others) through the agent-harness home module.
{ self, ... }:
{
  flake.neusis.users.ank.hmBundles.agent-harness =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      imports = [
        #self.homeModules.msgvault-sync
        self.homeModules.qmd-reindex
        self.homeModules.agent-harness
      ];

      #neusis.services.msgvault-sync.enable = true;
      neusis.services.qmd-reindex.enable = true;
      neusis.agent-harness = {
        enable = true;

        tools = {
          claude = {
            enable = true;
            # `claude` at a terminal runs under `saarthi run`, so the session can
            # be interrupted and killed from the phone, wherever this home also
            # runs the saarthi node daemon (the saarthi-node bundle: rogue today).
            saarthi.enable = config.services.saarthi-node.enable or false;
            # `settings` replaces the module default wholesale, so the
            # defaults are restated here. The yajna repo is a plugin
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
          gemini.enable = true;
          antigravity.enable = true;
          pi.enable = true;
          hermes.enable = false;
        };
      };

    };
}
