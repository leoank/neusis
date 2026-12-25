# One program of the CLI's Go module (../../cli): the core, or an extension whose capability calls
# this from its own directory. After changing cli/go.mod or cli/go.sum, set `vendorHash` to
# lib.fakeHash, build, and copy the hash from the error.
{ pkgs }:
{
  # the directory under cli/
  program,
  # the command: `neusis`, or `neusis-<name>`
  name,
  description,
  # programs it runs, found before the machine's own
  tools ? [ ],
}:
let
  canRun = pkgs.stdenv.buildPlatform.canExecute pkgs.stdenv.hostPlatform;
in
pkgs.buildGoModule rec {
  pname = name;
  version = "0.2.0";
  src = ../../cli;
  vendorHash = "sha256-oVSN372HPLva84f+OdptJiUeKhE7EigbCJJfpnOnCnA=";
  subPackages = [ program ];
  ldflags = [
    "-s"
    "-w"
    "-X"
    "main.version=${version}"
  ];
  # go tests only subPackages; the shared packages are tested with each program
  preCheck = ''
    subPackages="${program} ./internal/..."
  '';
  # go names a binary after its directory
  postInstall = ''
    mv "$out/bin/${program}" "$out/bin/.program" && mv "$out/bin/.program" "$out/bin/${name}"
  ''
  # the core completes for the extensions too: `neusis __complete`
  + pkgs.lib.optionalString (name == "neusis" && canRun) ''
    for shell in bash fish zsh; do
      "$out/bin/${name}" completion $shell > ${name}.$shell
    done
    installShellCompletion ${name}.{bash,fish,zsh}
  ''
  + pkgs.lib.optionalString (tools != [ ]) ''
    wrapProgram "$out/bin/${name}" --prefix PATH : ${pkgs.lib.makeBinPath tools}
  '';
  nativeBuildInputs = [
    pkgs.installShellFiles
  ]
  ++ pkgs.lib.optional (tools != [ ]) pkgs.makeWrapper;
  meta = {
    inherit description;
    mainProgram = name;
  };
}
