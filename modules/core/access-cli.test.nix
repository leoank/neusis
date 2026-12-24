# T2: `neusis access` (neusis-access.sh) prints what the resolver says of the fixtures' labs.
{ self, ... }:
{
  perSystem =
    { pkgs, config, ... }:
    {
      checks.run-neusis-access =
        pkgs.runCommand "run-neusis-access"
          {
            nativeBuildInputs = [ config.packages.neusis-access ];
            report = builtins.toJSON self.neusis.lib.tests.fixtures.accessFleet.neusis.lib.access.report;
            passAsFile = [ "report" ];
          }
          ''
            export REPORT=$reportPath
            expect() { # what status want-lines… < output on stdin
              local what=$1 want=$2 got=0
              shift 2
              neusis-access "''${call[@]}" > out 2>&1 || got=$?
              cat out
              [ "$got" = "$want" ] || { echo "FAIL: $what: exit $got, want $want"; exit 1; }
              for line in "$@"; do
                tr -s ' ' < out | grep -qxF -- "$line" || { echo "FAIL: $what: no line '$line'"; exit 1; }
              done
              echo "ok: $what"
            }
            call=(list)
            expect "list has every machine's accounts" 0 \
              "MACHINE USER MAY" "box alice containers, login, sudo" "box bob containers, login" \
              "box carol containers (closed)" "srv bob login" "lone bob login, sudo" "lone carol (closed)"
            if grep -E "^lone +alice" out; then echo "FAIL: alice has no account on lone"; exit 1; fi
            call=(who srv)
            expect "who is one machine's" 0 "srv alice containers, login, sudo"
            if grep -q "^box" out; then echo "FAIL: who srv shows box"; exit 1; fi
            call=(why bob containers box)
            expect "why yes" 0 "yes: bob may containers on box (lab one)" " permitted as member on box"
            call=(why carol login box)
            expect "a forbid wins" 1 "no: carol may not login on box (lab one)" \
              " permitted as member on the whole lab" " forbidden on the whole lab, which wins"
            call=(why alice login lone)
            expect "no binding" 1 " no binding gives alice a role with login there"
            call=(why alice login nowhere)
            expect "unknown machine" 2 "neusis access: no machine nowhere; there are: box, lone, srv"
            call=(why nobody login box)
            expect "unknown user" 2 "neusis access: no user nobody in this fleet"
            call=(why alice fly box)
            expect "unknown permission" 2 "neusis access: no role of box's lab has the permission fly; they have: containers, login, sudo"
            call=(who)
            expect "wrong call" 2
            if grep -q "only the homes" out; then exit 1; fi

            # the same labs, had lone only its homes managed
            sed 's/"lone":{"lab":"two","manage":"system"/"lone":{"lab":"two","manage":"homes"/' $reportPath > homes
            export REPORT=homes
            homes="neusis manages only the homes there: the machine's own accounts decide"
            call=(who lone)
            expect "who, where only homes are managed" 0 "lone * bob login, sudo" "* $homes"
            call=(why bob login lone)
            expect "why, where only homes are managed" 0 " but $homes"
            call=(who srv)
            expect "who of another machine" 0 "srv bob login"
            if grep -q "only the homes" out; then exit 1; fi

            # and had it been a Mac
            sed 's/"lone":{"lab":"two","manage":"system","system":"x86_64-linux"/"lone":{"lab":"two","manage":"system","system":"aarch64-darwin"/' $reportPath > mac
            export REPORT=mac
            mac="neusis gives keys and nix trust there, and macOS decides who is an administrator or may log in"
            call=(list)
            expect "list, with a Mac" 0 "lone + bob login, sudo" "+ $mac" "box bob containers, login"
            call=(why bob sudo lone)
            expect "why, on a Mac" 0 " but $mac"
            touch $out
          '';
    };
}
