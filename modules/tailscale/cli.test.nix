# T2: `neusis ts` (neusis-ts.sh) over made-up profiles and admin commands: it lists what is there,
# and runs exactly the one named.
{ ... }:
{
  perSystem =
    { pkgs, config, ... }:
    {
      checks.run-neusis-ts =
        pkgs.runCommand "run-neusis-ts" { nativeBuildInputs = [ config.packages.neusis-ts ]; }
          ''
            export HOME=$PWD/home NEUSIS_TS_SYSTEM=$PWD/system
            put() { # directory name
              mkdir -p "$1/$2/bin"
              printf '#!%s\necho "ran %s $*"\n' ${pkgs.runtimeShell} "$2" > "$1/$2/bin/neusis-ts-$2"
              chmod +x "$1/$2/bin/neusis-ts-$2"
            }
            is() { [ "$2" = "$3" ] || { echo "FAIL: $1: got '$2', want '$3'"; exit 1; }; echo "ok: $1"; }

            neusis-ts --help | grep -F "Nothing here"
            for p in alpha beta gamma; do put $NEUSIS_TS_SYSTEM $p; done
            neusis-ts --help > help
            grep -F "neusis ts switch <alpha|beta|gamma>" help
            if grep authkey help; then exit 1; fi
            # each of them, more than once: which one was named used to decide whether it worked
            for i in 1 2 3 4 5; do
              for p in alpha beta gamma; do is "switch $p ($i)" "$(neusis-ts switch $p)" "ran $p "; done
            done
            for wrong in "" "delta" "alph" "../system/alpha" "a.pha" "alpha --help"; do
              if neusis-ts switch $wrong > out 2>&1; then echo "FAIL: switched to '$wrong'"; exit 1; fi
              if grep "^ran" out; then exit 1; fi
            done

            if neusis-ts routes work router; then exit 1; fi
            for c in authkey routes devices; do put $HOME/.config/neusis/ts $c; done
            is "routes" "$(neusis-ts routes work router --apply)" "ran routes work router --apply"
            neusis-ts --help | grep -F "neusis ts authkey <tailnet>"
            touch $out
          '';
    };
}
