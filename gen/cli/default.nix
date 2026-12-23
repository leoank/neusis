# The commands of the neusis being documented, as JSON: the core and the extensions written in Go
# from their command trees, the others from their --help.
{
  lib,
  runCommand,
  jq,
  neusis,
  stdenv,
}:
let
  packages = neusis.packages.${stdenv.hostPlatform.system};

  # <package> = the program's directory under cli/. Built again with docgen.go beside its sources,
  # on the vendored modules the package has.
  programs = {
    neusis = "core";
    neusis-builders = "builders";
    neusis-machine = "machine";
  };
  tree =
    name: program:
    let
      docgen = packages.${name}.overrideAttrs (old: {
        postPatch = (old.postPatch or "") + "cp ${./docgen.go} ${program}/zz_docgen.go";
        doCheck = false;
      });
    in
    runCommand "${name}.json" { NEUSIS_DOCGEN = "1"; } ''
      # what a default under the home reads as
      HOME="~" ${lib.getExe docgen} > $out
    '';

  # An extension in another language: what it says of itself.
  help =
    name:
    runCommand "${name}.json" { nativeBuildInputs = [ jq ]; } ''
      export HOME=$TMPDIR
      # `neusis ts` shows what is configured: one of each
      export NEUSIS_TS_SYSTEM=$TMPDIR/ts
      mkdir -p "$NEUSIS_TS_SYSTEM/tailnet" $HOME/.config/neusis/ts/authkey
      ${lib.getExe packages.${name}} --help > help
      jq -n --rawfile text help --arg path "neusis ${lib.removePrefix "neusis-" name}" \
        '{ $path, use: "", short: ($text | split("\n")[0]), long: "", help: ($text | split("\n")[1:] | join("\n")), example: "",
           aliases: [], runnable: false, flags: [], inherited: [], commands: [] }' > $out
    '';
  others = lib.attrNames (
    lib.filterAttrs (n: p: lib.hasPrefix "neusis-" n && !(programs ? ${n}) && p ? meta.mainProgram) packages
  );
in
runCommand "neusis-cli.json" { nativeBuildInputs = [ jq ]; } ''
  jq -s '.[0] + { commands: (.[0].commands + .[1:] | sort_by(.path)) }' \
    ${tree "neusis" programs.neusis} \
    ${toString (lib.mapAttrsToList tree (removeAttrs programs [ "neusis" ]))} \
    ${toString (map help others)} > $out
''
