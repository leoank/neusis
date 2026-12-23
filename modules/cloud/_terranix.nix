# terranix for a flake's stacks: `perSystem.terranix.terranixConfigurations.<stack>` →
# `packages.<sys>.<stack>` with `.init/.plan/.apply/.destroy/.terraform` passthrus and a
# devShell per stack, with neusis's defaults from `_terranix-defaults.nix`. `neusis` is the
# library's flake, whose terranix its stack modules are written against (ADR-0048).
{ neusis }:
{
  imports = [
    neusis.inputs.terranix.flakeModule
    ./_terranix-defaults.nix
  ];
}
