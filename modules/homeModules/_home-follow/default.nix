# neusis-follow (follow.sh), the comin-like choice of a commit for a standalone home (ADR-0031).
{
  writeShellApplication,
  git,
  openssh,
  coreutils,
  findutils,
  gawk,
}:
writeShellApplication {
  name = "neusis-follow";
  runtimeInputs = [
    git
    openssh
    coreutils
    findutils
    gawk
  ];
  text = builtins.readFile ./follow.sh;
}
