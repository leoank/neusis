# Stable code signatures on darwin (ADR-0022): a program that needs a privacy grant
# (Input Monitoring, Local Network, …) runs from a copy outside the store, signed with
# rcodesign from a self-signed key kept in agenix. macOS keys the grant on the signature's
# designated requirement, which is then `identifier "<id>" and certificate root = H"…"`,
# the same for every build, so a grant given once survives rebuilds.
#
# `mkSignScript` returns the shell text of the signing step. It is meant to run in a
# launchd job of its own, not in activation: nix-darwin's agenix decrypts in its
# `activate-agenix` launchd daemon, beside activation and at boot, so the key may only
# appear after a moment. The step
#   - does nothing when the copy already holds a signed `program` (a stamp beside it);
#   - otherwise waits up to `keyWait` seconds for the key, signs `program` straight from
#     the store into `dir/<name>`, and runs `onChange` (restart whatever runs the copy).
#     No time-stamp server: a grant needs none, and the job must not depend on the network
#     (rcodesign asks timestamp.apple.com by default);
#   - when signing fails (no key, rcodesign error), keeps a previously signed copy, or with
#     none installs the store program unsigned so the job still runs, and warns. It exits 0
#     either way: a missing key must never leave launchd retrying in a loop.
#
# The modules do not call it themselves (ADR-0033): they register a program in
# `neusis.signing.programs` (signing/system.nix for the system, signing/home.nix
# for a home), and one job per scope signs them all with `mkJobScript`. `programModule` is
# the option set a registered program has, shared by both.
{ config, ... }:
let
  inherit (config.flake.neusis.lib.darwinSigning) mkSignScript;
  # bootout, then bootstrap from its plist: unlike `kickstart -k`, this does not hang when
  # launchd parked the job waiting for a copy that did not exist yet (kanata, 2026-11-27).
  # bootout can return while the old job still stops, and until it has, launchd refuses the
  # bootstrap (5: Input/output error); a job not loaded stays down, as comin did (2026-12-28).
  # So it is tried again, for longer than the 20 s launchd gives a job to stop.
  reload = pkgs: domain: plistDir: label: ''
    ${pkgs.coreutils}/bin/timeout 20 /bin/launchctl bootout "${domain}/${label}" || true
    n=1
    until ${pkgs.coreutils}/bin/timeout 20 /bin/launchctl bootstrap "${domain}" ${pkgs.lib.escapeShellArg "${plistDir}/${label}.plist"}; do
      if [ "$n" -ge 45 ]; then
        warn "could not reload ${label}"
        break
      fi
      n=$((n + 1))
      sleep 1
    done
  '';
in
{
  flake.neusis.lib.darwinSigning.programModule =
    { dir }:
    {
      config,
      lib,
      name,
      pkgs,
      ...
    }:
    {
      options = {
        identifier = lib.mkOption {
          type = lib.types.str;
          example = "dev.example.tool";
          description = ''
            The code-signing identifier. Part of the requirement macOS keys the grant on, so
            it is fixed once: changing it costs a re-grant.
          '';
        };
        program = lib.mkOption {
          type = lib.types.str;
          example = lib.literalExpression "lib.getExe pkgs.sandhi";
          description = ''
            The store executable to sign: the real binary, not a wrapper script around it
            (macOS judges the program that runs).
          '';
        };
        restart = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          example = [ "org.nix-community.home.sandhi" ];
          description = "Labels of the launchd jobs to reload onto a new copy, in the job's own domain.";
        };
        path = lib.mkOption {
          type = lib.types.str;
          readOnly = true;
          description = "The signed copy: `<dir>/<identifier>/<name>`.";
        };
        launcher = lib.mkOption {
          type = lib.types.package;
          readOnly = true;
          description = ''
            `bin/<name>`, which runs the signed copy, or `program` before the first signing.
            It names `program`, so a new build still changes whatever runs it.
          '';
        };
      };
      config = {
        path = "${dir}/${config.identifier}/${name}";
        launcher = pkgs.writeShellScriptBin name ''
          copy=${lib.escapeShellArg config.path}
          [ -x "$copy" ] && exec "$copy" "$@"
          exec ${lib.escapeShellArg config.program} "$@"
        '';
      };
    };

  # The one signing job's script: each program in a subshell of its own (`mkSignScript`
  # exits), reloading its `restart` jobs in `domain` when its copy changed.
  flake.neusis.lib.darwinSigning.mkJobScript =
    {
      pkgs,
      programs,
      keyFile,
      certFile,
      dir,
      domain,
      plistDir,
    }:
    pkgs.lib.concatMapStrings (
      name:
      let
        p = programs.${name};
      in
      ''
        (
        ${mkSignScript {
          inherit
            pkgs
            name
            keyFile
            certFile
            ;
          inherit (p) program identifier;
          dir = "${dir}/${p.identifier}";
          onChange = pkgs.lib.concatMapStrings (reload pkgs domain plistDir) p.restart;
        }}
        )
      ''
    ) (builtins.attrNames programs);

  flake.neusis.lib.darwinSigning.mkSignScript =
    {
      pkgs,
      name,
      program,
      identifier,
      keyFile,
      certFile,
      dir,
      onChange ? "",
      keyWait ? 60,
    }:
    let
      dest = "${dir}/${name}";
    in
    ''
      set -u
      dest=${pkgs.lib.escapeShellArg dest}
      stamp="$dest.source"
      program=${pkgs.lib.escapeShellArg program}
      key=${pkgs.lib.escapeShellArg keyFile}
      cert=${pkgs.lib.escapeShellArg "${certFile}"}
      warn() { echo "neusis-sign ${identifier}: $*" >&2; }

      if [ -x "$dest" ] && [ "$(cat "$stamp" 2>/dev/null)" = "$program signed" ]; then
        exit 0
      fi
      ${pkgs.coreutils}/bin/mkdir -p ${pkgs.lib.escapeShellArg dir}

      n=0
      while [ ! -r "$key" ] && [ "$n" -lt ${toString keyWait} ]; do
        sleep 1
        n=$((n + 1))
      done

      if [ -r "$key" ] && [ -r "$cert" ] \
        && ${pkgs.rcodesign}/bin/rcodesign sign --pem-file "$key" --pem-file "$cert" --timestamp-url none \
             --binary-identifier ${pkgs.lib.escapeShellArg identifier} "$program" "$dest.new" >/dev/null 2>&1; then
        ${pkgs.coreutils}/bin/chmod 0555 "$dest.new"
        ${pkgs.coreutils}/bin/mv -f "$dest.new" "$dest"
        echo "$program signed" > "$stamp"
        echo "neusis-sign ${identifier}: signed $program" >&2
      else
        ${pkgs.coreutils}/bin/rm -f "$dest.new"
        if [ -r "$key" ]; then warn "rcodesign could not sign $program"; else warn "no key at $key"; fi
        case "$(cat "$stamp" 2>/dev/null)" in
          *" signed")
            warn "keeping the previously signed copy, $(cut -d' ' -f1 "$stamp")"
            exit 0
            ;;
        esac
        [ "$(cat "$stamp" 2>/dev/null)" = "$program unsigned" ] && [ -x "$dest" ] && exit 0
        ${pkgs.coreutils}/bin/install -m 0555 "$program" "$dest"
        echo "$program unsigned" > "$stamp"
        warn "running $program unsigned: macOS will ask for the grant again"
      fi
      ${onChange}
      exit 0
    '';
}
