# Neusis terminal-velocity home-manager module.
# (Physics pun: "max speed of a falling object" → "go fast at the
# terminal". Pairs with `supercharged-git` and `supercharged-shell`.)
#
# Umbrella for terminal emulators, multiplexers, and remote-shell
# clients:
#   - `wezterm` — GPU-accelerated emulator with a Lua config.
#   - `kitty`   — second emulator (most macOS users keep both).
#   - `zellij`  — modern multiplexer (tmux alternative), with layouts.
#   - `tmux`    — classic multiplexer with vim-tmux-navigator,
#                  resurrect/continuum, popup bindings.
#   - `sesh`    — tmux session orchestrator (fuzzy session picker).
#   - `mosh`    — UDP-based SSH replacement (roaming-friendly).
#   - `eternal-terminal` — TCP-based SSH replacement (firewall-friendly).
#
# Each tool is a file in terminal-velocity/ that adds to this module, and is opt-in via
# `neusis.terminal-velocity.tools.<name>.enable`, under the umbrella's `enable`.
{ ... }:
{
  flake.homeModules.terminal-velocity =
    { lib, ... }:
    {
      options.neusis.terminal-velocity.enable = lib.mkEnableOption "the terminal tools chosen in `tools`";
    };
}
