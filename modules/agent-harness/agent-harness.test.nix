# Tests for flake.homeModules.agent-harness: the shared extras bundle and
# each agent tool's wiring (package, settings, shared AGENTS.md / skills /
# commands / agents directories). On Linux the agent binaries are jailed
# (jail.nix); on Darwin they are the plain llm-agents packages.
{ self, inputs, ... }:
{
  tests =
    {
      t,
      lib,
      pkgs,
      system,
      ...
    }:
    let
      llmPkgs = inputs.llm-agents.packages.${system};

      agentsMd = pkgs.writeText "AGENTS.md" "";
      harness =
        extra:
        t.eval.home {
          modules = [
            self.homeModules.agent-harness
            {
              neusis.agent-harness = {
                inherit agentsMd;
              }
              // extra;
            }
          ];
        };

      off = harness { };
      base = baseNameOf;
      # without the store's hash, for a file made by the test
      name =
        path: lib.last (lib.splitString "-" (base (builtins.unsafeDiscardStringContext (toString path))));
      src = cfg: path: name cfg.home.file.${path}.source;
    in
    {
      test-everything-off-by-default = {
        expr = {
          enable = off.neusis.agent-harness.enable;
          tools = lib.mapAttrs (_: tool: tool.enable) off.neusis.agent-harness.tools;
          claude = off.programs.claude-code.enable;
          opencode = off.programs.opencode.enable;
          gemini = off.programs.antigravity-cli.enable;
          spec-kit = t.hasPkg (lib.getName llmPkgs.spec-kit) off.home.packages;
        };
        expected = {
          enable = false;
          tools = lib.genAttrs [
            "antigravity"
            "claude"
            "gemini"
            "hermes"
            "opencode"
            "pi"
          ] (_: false);
          claude = false;
          opencode = false;
          gemini = false;
          spec-kit = false;
        };
      };

      test-enable-installs-shared-extras-only = {
        expr =
          let
            cfg = harness { enable = true; };
          in
          {
            extras = lib.all (p: t.hasPkg (lib.getName p) cfg.home.packages) (
              with llmPkgs;
              [
                spec-kit
                skills
                qmd
              ]
            );
            claude = cfg.programs.claude-code.enable;
            failed = t.failedAssertions cfg;
          };
        expected = {
          extras = true;
          claude = false;
          failed = [ ];
        };
      };

      test-claude-wires-settings-and-shared-dirs = {
        expr =
          let
            cfg = harness {
              tools.claude = {
                enable = true;
                settings = {
                  permissions.defaultMode = "acceptEdits";
                  includeCoAuthoredBy = false;
                };
              };
            };
            cc = cfg.programs.claude-code;
          in
          {
            on = cc.enable;
            mode = cc.settings.permissions.defaultMode;
            coAuthored = cc.settings.includeCoAuthoredBy;
            skills = base (toString cc.skills);
            commands = base (toString cc.commandsDir);
            agents = base (toString cc.agentsDir);
            claudeMd = src cfg ".claude/CLAUDE.md";
            failed = t.failedAssertions cfg;
          };
        expected = {
          on = true;
          mode = "acceptEdits";
          coAuthored = false;
          skills = "skills";
          commands = "commands";
          agents = "agents";
          claudeMd = "AGENTS.md";
          failed = [ ];
        };
      };

      # A wiped home starts without Claude Code's first-run flag; activation
      # merges it into the live ~/.claude.json (see the module comment).
      test-claude-first-run-marked-done = {
        expr =
          let
            cfg = harness { tools.claude.enable = true; };
            script = cfg.home.activation.claudeOnboarded;
            data = builtins.unsafeDiscardStringContext script.data;
          in
          {
            after = script.after;
            merges = lib.hasInfix "/.claude.json" data && lib.hasInfix "'.hasCompletedOnboarding = true'" data;
            offWithoutClaude = (harness { enable = true; }).home.activation ? claudeOnboarded;
          };
        expected = {
          after = [ "linkGeneration" ];
          merges = true;
          offWithoutClaude = false;
        };
      };

      # A store symlink makes Claude Code watch /nix/store itself (see the
      # module comment), so settings.json is copied in at activation.
      test-claude-settings-installed-as-real-file = {
        expr =
          let
            cfg = harness {
              tools.claude = {
                enable = true;
                settings.theme = "dark";
              };
            };
            target = "${cfg.programs.claude-code.configDir}/settings.json";
            script = cfg.home.activation.claudeSettings;
            plain = s: builtins.unsafeDiscardStringContext (toString s);
            src = plain cfg.home.file.${target}.source;
            data = plain script.data;
          in
          {
            linked = cfg.home.file.${target}.enable;
            after = script.after;
            copiesGenerated = lib.hasInfix src data && lib.hasInfix target data;
            offWithoutClaude = (harness { enable = true; }).home.activation ? claudeSettings;
          };
        expected = {
          linked = false;
          after = [ "linkGeneration" ];
          copiesGenerated = true;
          offWithoutClaude = false;
        };
      };

      # tools.claude.saarthi: claude at a terminal runs under `saarthi run`,
      # claude without one runs directly; off by default.
      test-claude-under-saarthi-run = {
        expr =
          let
            saarthi = pkgs.writeShellScriptBin "saarthi" "";
            on =
              (harness {
                tools.claude = {
                  enable = true;
                  saarthi = {
                    enable = true;
                    package = saarthi;
                  };
                };
              }).programs.claude-code.package;
            off = (harness { tools.claude.enable = true; }).programs.claude-code.package;
            plain = v: builtins.unsafeDiscardStringContext (toString v);
            text = plain (on.text or "");
          in
          {
            offWrapped = lib.hasInfix "saarthi" (plain (off.text or ""));
            name = on.name;
            atTerminal = lib.hasInfix "[ -t 0 ] && [ -t 1 ]" text;
            # inside a `saarthi run` already (saarthi sets SAARTHI_RUN), claude runs directly
            notNested = lib.hasInfix ''[ -z "''${SAARTHI_RUN:-}" ]'' text;
            runsSaarthi = lib.hasInfix (plain "${saarthi}/bin/saarthi run --command ") text;
            # every argument after `--`, and claude itself without a terminal
            forwardsArgs = lib.hasInfix "/bin/claude -- \"$@\"" text;
            directOtherwise = lib.hasInfix "fi\nexec " text;
          };
        expected = {
          offWrapped = false;
          name = "claude";
          atTerminal = true;
          notNested = true;
          runsSaarthi = true;
          forwardsArgs = true;
          directOtherwise = true;
        };
      };

      test-claude-forwards-mcp-servers = {
        expr =
          let
            server = {
              command = "/bin/example-mcp";
              args = [ "--headless" ];
            };
            cfg = harness {
              tools.claude = {
                enable = true;
                mcpServers.example = server;
              };
            };
          in
          {
            none = (harness { tools.claude.enable = true; }).programs.claude-code.mcpServers;
            forwarded = cfg.programs.claude-code.mcpServers;
            failed = t.failedAssertions cfg;
          };
        expected = {
          none = { };
          forwarded.example = {
            command = "/bin/example-mcp";
            args = [ "--headless" ];
          };
          failed = [ ];
        };
      };

      test-opencode-wires-settings-and-xdg-dirs = {
        expr =
          let
            cfg = harness { tools.opencode.enable = true; };
          in
          {
            on = cfg.programs.opencode.enable;
            autoupdate = cfg.programs.opencode.settings.autoupdate;
            # home-manager adds opencode/opencode.json itself; these four are ours
            files = lib.genAttrs [
              "opencode/AGENTS.md"
              "opencode/agents"
              "opencode/commands"
              "opencode/skills"
            ] (n: name cfg.xdg.configFile.${n}.source);
            failed = t.failedAssertions cfg;
          };
        expected = {
          on = true;
          autoupdate = false;
          files = {
            "opencode/AGENTS.md" = "AGENTS.md";
            "opencode/agents" = "agents";
            "opencode/commands" = "commands";
            "opencode/skills" = "skills";
          };
          failed = [ ];
        };
      };

      # home-manager reads an agent's version off its package, and took a jailed OpenCode 2, which
      # had none, for OpenCode 1.
      test-a-jailed-agent-has-its-version = {
        expr = lib.getVersion (harness { tools.opencode.enable = true; }).programs.opencode.package;
        expected = lib.getVersion llmPkgs.opencode;
      };

      test-gemini-uses-legacy-config-with-shared-dirs = {
        expr =
          let
            cfg = harness {
              tools.gemini = {
                enable = true;
                settings.general.vimMode = true;
              };
            };
            ag = cfg.programs.antigravity-cli;
          in
          {
            on = ag.enable;
            legacy = ag.useLegacyGeminiConfig;
            context = name ag.context.GEMINI;
            vimMode = ag.settings.general.vimMode;
            dirs = map (p: src cfg p) [
              ".gemini/agents"
              ".gemini/commands"
              ".gemini/skills"
            ];
            failed = t.failedAssertions cfg;
          };
        expected = {
          on = true;
          legacy = true;
          context = "AGENTS.md";
          vimMode = true;
          dirs = [
            "agents"
            "commands"
            "skills"
          ];
          failed = [ ];
        };
      };

      test-antigravity-alone-provides-gemini-md = {
        expr =
          let
            cfg = harness { tools.antigravity.enable = true; };
          in
          {
            # agy owns settings.json; with nothing declared it is untouched.
            linked = cfg.home.file ? ".gemini/antigravity-cli/settings.json";
            merged = cfg.home.activation ? antigravitySettings;
            skills = src cfg ".gemini/config/skills";
            geminiMd = src cfg ".gemini/GEMINI.md";
            geminiOff = cfg.programs.antigravity-cli.enable;
            failed = t.failedAssertions cfg;
          };
        expected = {
          linked = false;
          merged = false;
          skills = "skills";
          geminiMd = "AGENTS.md";
          geminiOff = false;
          failed = [ ];
        };
      };

      test-antigravity-with-gemini-does-not-double-define-gemini-md = {
        expr =
          let
            cfg = harness {
              tools.antigravity.enable = true;
              tools.antigravity.settings.foo = 1;
              tools.gemini.enable = true;
            };
            script = cfg.home.activation.antigravitySettings;
            data = builtins.unsafeDiscardStringContext script.data;
          in
          {
            # Declared settings are merged into agy's live file, not linked.
            linked = cfg.home.file ? ".gemini/antigravity-cli/settings.json";
            after = script.after;
            mergesDeclared =
              lib.hasInfix "-antigravity-settings.json" data
              && lib.hasInfix "'.[0] * .[1]'" data
              && lib.hasInfix "/.gemini/antigravity-cli/settings.json" data;
            geminiMd = cfg.home.file ? ".gemini/GEMINI.md";
            failed = t.failedAssertions cfg;
          };
        expected = {
          linked = false;
          after = [ "linkGeneration" ];
          mergesDeclared = true;
          geminiMd = true;
          failed = [ ];
        };
      };

      test-pi-writes-settings-models-and-shared-dirs = {
        expr =
          let
            cfg = harness {
              tools.pi = {
                enable = true;
                settings.packages = [ "pi-subagents" ];
                models.providers.lmstudio.baseUrl = "http://localhost:1234/v1";
              };
            };
            settings = builtins.fromJSON cfg.home.file.".pi/agent/settings.json".text;
            models = builtins.fromJSON cfg.home.file.".pi/agent/models.json".text;
          in
          {
            packages = settings.packages;
            lmstudio = models.providers.lmstudio.baseUrl;
            dirs = map (p: src cfg p) [
              ".pi/agent/AGENTS.md"
              ".pi/agent/skills"
              ".pi/agent/prompts"
              ".pi/agent/agents"
            ];
            failed = t.failedAssertions cfg;
          };
        expected = {
          packages = [ "pi-subagents" ];
          lmstudio = "http://localhost:1234/v1";
          dirs = [
            "AGENTS.md"
            "skills"
            "commands"
            "agents"
          ];
          failed = [ ];
        };
      };

      # No guidelines of anyone's are shipped: without `agentsMd` no agent gets a file.
      test-no-guidelines-by-default = {
        expr =
          let
            cfg = harness {
              agentsMd = null;
              tools = lib.genAttrs [ "claude" "opencode" "gemini" "antigravity" "pi" ] (_: {
                enable = true;
              });
            };
          in
          {
            files = lib.filter (lib.hasSuffix ".md") (lib.attrNames (cfg.home.file // cfg.xdg.configFile));
            failed = t.failedAssertions cfg;
          };
        expected = {
          files = [ ];
          failed = [ ];
        };
      };

      test-custom-shared-dirs-flow-to-every-agent = {
        expr =
          let
            cfg = harness {
              tools.claude.enable = true;
              tools.pi.enable = true;
              agentsMd = ../testing/_fixtures/placeholder.age;
              skillsDir = ../testing/_fixtures;
            };
          in
          {
            claudeMd = src cfg ".claude/CLAUDE.md";
            piMd = src cfg ".pi/agent/AGENTS.md";
            claudeSkills = base (toString cfg.programs.claude-code.skills);
            piSkills = src cfg ".pi/agent/skills";
          };
        expected = {
          claudeMd = "placeholder.age";
          piMd = "placeholder.age";
          claudeSkills = "_fixtures";
          piSkills = "_fixtures";
        };
      };

      test-agent-packages-land-in-home = {
        expr =
          let
            cfg = harness {
              tools.claude.enable = true;
              tools.antigravity.enable = true;
              tools.pi.enable = true;
              tools.hermes.enable = true;
            };
            names = t.pkgNames (cfg.home.packages ++ [ cfg.programs.claude-code.package ]);
            # Darwin: plain llm-agents packages; Linux: jail wrappers named after the agent,
            # except claude, which is the plain package on both (no jail; mxc to come).
            expect =
              if pkgs.stdenv.hostPlatform.isDarwin then
                map lib.getName (
                  with llmPkgs;
                  [
                    claude-code
                    antigravity-cli
                    pi
                    hermes-agent
                  ]
                )
              else
                [
                  (lib.getName llmPkgs.claude-code)
                  "agy"
                  "pi"
                  "hermes"
                ];
          in
          lib.all (n: builtins.elem n names) expect;
        expected = true;
      };
    };
}
