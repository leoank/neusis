# On a machine that would run CI jobs: does GitHub's runner start here, as this user? It registers
# nothing. $1 is a nixpkgs revision.
set -u
p=$(nix --extra-experimental-features 'nix-command flakes' build --no-link --print-out-paths "github:NixOS/nixpkgs/$1#github-runner" 2>/dev/null) || { echo "FAIL  no package"; exit 1; }
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
export RUNNER_ROOT=$d HOME=$d
say() { printf '%-9s %s\n' "$1" "$2"; }
say listener "$("$p/bin/Runner.Listener" --version 2>&1 | tail -1)"
for n in $(find -L "$p" -path "*externals*/bin/node" 2>/dev/null); do say node "$(basename "$(dirname "$(dirname "$n")")") $("$n" --version 2>&1 | tail -1)"; done
# as far as it gets without a registration: it must reach GitHub and be told the token is wrong
cd "$d" && say github "$("$p/bin/config.sh" --unattended --url https://github.com/actions/runner --token wrong --name probe --work "$d/w" 2>&1 | grep -iE 'http response|not ?found|unauthorized|exception|error' | head -1 | cut -c1-150)"
say user "$(id -u) root: $([ "$(id -u)" = 0 ] && echo yes || echo no)"
