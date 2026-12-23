# Administering a tailnet from someone's home, with an OAuth client that may do everything (a
# machine's own tailscale scripts use the narrow devices:core clients instead):
# `neusis.tailscale.admin`. Three programs, each for the tailnets in `profiles`:
#
#   neusis ts authkey <profile> status
#   neusis ts authkey <profile> rotate [--expiry-days N] [--revoke-old]
#
# Run it from the checkout that holds the secrets. `status` shows the current auth key's expiry
# and capabilities. `rotate` creates a key with the same capabilities (reusable, ephemeral,
# preauthorized, tags) through the tailnet's API, encrypts it to the agenix master key straight
# into <secretsDir>/<profile>TsAuthKey.age (the key is never written in plaintext), and with
# --revoke-old revokes the previous one. Then `agenix rekey -a` and commit; machines that already
# joined keep working, the key only matters for a new join or a logged-out identity.
#
#   neusis ts routes <profile> <router hostname> [--apply]
#
# grants and enables what a subnet router advertises (the `routes` script below).
#
#   neusis ts devices <profile> list
#   neusis ts devices <profile> prune [--match REGEX] [--older-than DAYS] [--apply]
#   neusis ts devices <profile> rename <name> <new-name>
#
# lists the devices and clears out what test runs and reinstalls leave behind
# (the `devices` script below says what `prune` deletes).
{ self, ... }:
{
  flake.homeModules.tailscale =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.neusis.tailscale.admin;
      names = lib.concatStringsSep "|" cfg.profiles;
      # from the home's secrets module; age encrypts the new key to it
      master = builtins.head config.age.rekey.masterIdentities;

      authkey = pkgs.writeShellApplication {
        name = "neusis-ts-authkey";
        runtimeInputs = [
          pkgs.age
          pkgs.curl
          pkgs.jq
          pkgs.git
          pkgs.coreutils
        ];
        text = ''
          usage() {
            echo "usage: neusis ts authkey <${names}> status|rotate [--expiry-days N] [--revoke-old]" >&2
            exit 2
          }
          die() { echo "neusis ts authkey: $*" >&2; exit 1; }

          [ $# -ge 2 ] || usage
          profile=$1 action=$2
          shift 2
          case "$profile" in ${names}) ;; *) usage ;; esac
          days=90 revoke=0
          while [ $# -gt 0 ]; do
            case "$1" in
              --expiry-days) days=''${2:?}; shift 2 ;;
              --revoke-old) revoke=1; shift ;;
              *) usage ;;
            esac
          done

          root=$(git rev-parse --show-toplevel 2>/dev/null) || die "run it from the neusis checkout"
          file="$root/${cfg.secretsDir}/''${profile}TsAuthKey.age"
          [ -f "$file" ] || die "no $file"
          id_file="${cfg.credentialsDir}/''${profile}TsClientId"
          secret_file="${cfg.credentialsDir}/''${profile}TsClientSecret"
          [ -r "$id_file" ] && [ -r "$secret_file" ] || die "no admin client for $profile in ${cfg.credentialsDir}"

          api=https://api.tailscale.com/api/v2
          # call METHOD PATH [JSON]: the response body; fails with Tailscale's message
          call() {
            local out status
            out=$(curl -s -w '\n%{http_code}' -X "$1" "$api$2" -H "Authorization: Bearer $token" \
              ''${3:+-H "Content-Type: application/json" -d "$3"}) || die "could not reach the Tailscale API"
            status=''${out##*$'\n'}
            out=''${out%$'\n'*}
            case "$status" in
              2*) printf '%s' "$out" ;;
              *) die "$1 $2: HTTP $status: $(printf '%s' "$out" | jq -r '.message // .' 2>/dev/null | head -c 300)" ;;
            esac
          }

          token=$(curl -s -X POST "$api/oauth/token" \
            -d "client_id=$(cat "$id_file")" -d "client_secret=$(cat "$secret_file")" | jq -r '.access_token // empty')
          [ -n "$token" ] || die "the $profile admin client was refused an OAuth token"

          # The current key, only in memory: its id is the third field of tskey-auth-<id>-<secret>.
          old=$(age -d -i ${lib.escapeShellArg master.identity} "$file") || die "could not decrypt $file"
          old_id=$(printf '%s' "$old" | tr -d '[:space:]' | cut -d- -f3)
          unset old
          [ -n "$old_id" ] || die "$file does not hold a tskey-auth-<id>-… key"

          info=$(call GET "/tailnet/-/keys/$old_id")

          if [ "$action" = status ]; then
            printf '%s' "$info" | jq -r --arg p "$profile" '
              "\($p): key \(.id)",
              "  created  \(.created)",
              "  expires  \(.expires) (\(((.expires | sub("\\.[0-9]+";"") | fromdateiso8601) - now) / 86400 | floor) days)",
              "  revoked  \(.revoked // "no")",
              "  device   \(.capabilities.devices.create | {reusable, ephemeral, preauthorized, tags})"'
            exit 0
          fi
          [ "$action" = rotate ] || usage

          caps=$(printf '%s' "$info" | jq -c '{devices: {create: (.capabilities.devices.create | {reusable, ephemeral, preauthorized, tags})}}')
          body=$(jq -cn --argjson caps "$caps" --argjson s "$((days * 86400))" --arg d "neusis $profile" \
            '{capabilities: $caps, expirySeconds: $s, description: $d}')
          new=$(call POST "/tailnet/-/keys" "$body")
          new_id=$(printf '%s' "$new" | jq -r .id)
          tmp=$(mktemp "$file.XXXXXX")
          printf '%s' "$new" | jq -r .key | age -r ${lib.escapeShellArg master.pubkey} -o "$tmp" || { rm -f "$tmp"; die "could not encrypt the new key"; }
          mv -f "$tmp" "$file"
          echo "$profile: new key $new_id ($(printf '%s' "$new" | jq -r .expires)), written to ''${file#"$root/"}"

          if [ "$revoke" = 1 ]; then
            call DELETE "/tailnet/-/keys/$old_id" >/dev/null
            echo "$profile: revoked the previous key $old_id"
          fi
          echo "next: nix develop -c agenix rekey -a, then commit ''${file#"$root/"} and the rekeyed files"
        '';
      };

      # neusis ts routes: a subnet router's advertised routes, granted and enabled exactly.
      # The policy names the routes only between marker comments, which this rewrites. They are in
      # live policies, so they keep the name the program had:
      #   // neusis-ts-routes <router> begin
      #   "10.x.y.z/32",
      #   // neusis-ts-routes <router> end
      # Everything else in the policy (comments included) is left as it is. No autoApprovers:
      # a route goes live only when this is run with --apply.
      routes = pkgs.writeShellApplication {
        name = "neusis-ts-routes";
        runtimeInputs = [
          pkgs.curl
          pkgs.jq
          pkgs.gawk
          pkgs.diffutils
          pkgs.coreutils
        ];
        text = ''
          usage() {
            echo "usage: neusis ts routes <${names}> <router hostname> [--apply]" >&2
            exit 2
          }
          die() { echo "neusis ts routes: $*" >&2; exit 1; }

          [ $# -ge 2 ] || usage
          profile=$1 router=$2 apply=0
          case "$profile" in ${names}) ;; *) usage ;; esac
          case "''${3:-}" in "") ;; --apply) apply=1 ;; *) usage ;; esac
          id_file="${cfg.credentialsDir}/''${profile}TsClientId"
          secret_file="${cfg.credentialsDir}/''${profile}TsClientSecret"
          [ -r "$id_file" ] && [ -r "$secret_file" ] || die "no admin client for $profile in ${cfg.credentialsDir}"

          api=https://api.tailscale.com/api/v2
          work=$(mktemp -d)
          trap 'rm -rf "$work"' EXIT
          # call METHOD PATH [BODY [CONTENT-TYPE [EXTRA-HEADER]]]: the body; fails with Tailscale's message
          call() {
            local out status
            out=$(curl -s -w '\n%{http_code}' -X "$1" "$api$2" -H "Authorization: Bearer $token" \
              ''${3:+--data-binary "$3" -H "Content-Type: ''${4:-application/json}"} ''${5:+-H "$5"}) ||
              die "could not reach the Tailscale API"
            status=''${out##*$'\n'}
            out=''${out%$'\n'*}
            case "$status" in
              2*) printf '%s' "$out" ;;
              *) die "$1 $2: HTTP $status: $(printf '%s' "$out" | jq -r '.message // .' 2>/dev/null | head -c 300)" ;;
            esac
          }

          token=$(curl -s -X POST "$api/oauth/token" \
            -d "client_id=$(cat "$id_file")" -d "client_secret=$(cat "$secret_file")" | jq -r '.access_token // empty')
          [ -n "$token" ] || die "the $profile admin client was refused an OAuth token"

          ids=$(call GET "/tailnet/-/devices" | jq -r --arg h "$router" '.devices[] | select(.hostname == $h) | .nodeId')
          [ "$(printf '%s\n' "$ids" | grep -c .)" = 1 ] || die "want one device named $router, found: ''${ids:-none}"
          dev=$ids
          call GET "/device/$dev/routes" >"$work/routes.json"
          jq -r '.advertisedRoutes[]' "$work/routes.json" | sort -t/ -k2,2nr -k1,1V >"$work/advertised"
          jq -r '.enabledRoutes[]' "$work/routes.json" | sort -t/ -k2,2nr -k1,1V >"$work/enabled"

          # the policy as HuJSON, with its ETag so a concurrent edit is not overwritten
          curl -s -D "$work/headers" -o "$work/before" "$api/tailnet/-/acl" \
            -H "Authorization: Bearer $token" -H 'Accept: application/hujson' || die "could not read the policy"
          etag=$(awk 'tolower($1) == "etag:" { sub(/\r$/, ""); $1 = ""; sub(/^ /, ""); print }' "$work/headers")
          [ -n "$etag" ] || die "the policy came without an ETag"

          awk -v r="$router" -v list="$work/advertised" '
            BEGIN { while ((getline l < list) > 0) cidrs[++n] = l }
            $0 ~ "// neusis-ts-routes " r " begin" {
              print; ind = $0; sub(/[^ \t].*/, "", ind)
              for (i = 1; i <= n; i++) print ind "\"" cidrs[i] "\","
              skip = 1; blocks++; next
            }
            $0 ~ "// neusis-ts-routes " r " end" { skip = 0 }
            !skip { print }
            END { if (!blocks) exit 3 }
          ' "$work/before" >"$work/after" ||
            die "no '// neusis-ts-routes $router begin' … 'end' block in the $profile policy"

          echo "$router advertises $(grep -c . "$work/advertised") routes; $(grep -c . "$work/enabled") enabled"
          if diff -q "$work/advertised" "$work/enabled" >/dev/null; then
            echo "enabled routes: no change"
          else
            echo "enabled routes:"
            # diff exits 1 on a difference, which pipefail would turn into an exit
            { diff "$work/enabled" "$work/advertised" || true; } | grep '^[<>]' | sed 's/^</  -/; s/^>/  +/'
          fi
          if diff -q "$work/before" "$work/after" >/dev/null; then
            echo "policy: no change"
          else
            echo "policy:"
            { diff -u "$work/before" "$work/after" || true; } | tail -n +3
          fi
          if diff -q "$work/before" "$work/after" >/dev/null && diff -q "$work/advertised" "$work/enabled" >/dev/null; then
            exit 0
          fi
          [ "$apply" = 1 ] || { echo "(dry run: --apply writes the policy, then enables the routes)"; exit 0; }

          if ! diff -q "$work/before" "$work/after" >/dev/null; then
            call POST "/tailnet/-/acl/validate" "$(cat "$work/after")" application/hujson >"$work/validate"
            [ "$(jq -r 'if type == "object" then (.message // "") else "" end' "$work/validate")" = "" ] ||
              die "the new policy does not validate: $(cat "$work/validate")"
            call POST "/tailnet/-/acl" "$(cat "$work/after")" application/hujson "If-Match: $etag" >/dev/null
            echo "policy: written"
          fi
          call POST "/device/$dev/routes" "$(jq -Rn '{routes: [inputs | select(length > 0)]}' <"$work/advertised")" >/dev/null
          echo "enabled routes: set to the $(grep -c . "$work/advertised") advertised"
        '';
      };

      # neusis ts devices: list a tailnet's devices, prune the offline leftovers, rename one.
      # `prune` deletes, among offline devices only: older copies of a hostname that has a newer
      # or online device (a reinstall, or an embedded node that rejoined as <name>-1, -2, …),
      # those whose name matches --match (test nodes), and those unseen for --older-than days;
      # then gives a kept device that Tailscale renamed <hostname>-N its plain hostname back when
      # that name is free (a name given on purpose is left alone). A dry run
      # unless --apply.
      devices = pkgs.writeShellApplication {
        name = "neusis-ts-devices";
        runtimeInputs = [
          pkgs.curl
          pkgs.jq
          pkgs.coreutils
          pkgs.util-linux
        ];
        text = ''
          usage() {
            cat >&2 <<EOF
          usage: neusis ts devices <${names}> list
                 neusis ts devices <${names}> prune [--match REGEX] [--older-than DAYS] [--apply]
                 neusis ts devices <${names}> rename <name> <new-name>
          EOF
            exit 2
          }
          die() { echo "neusis ts devices: $*" >&2; exit 1; }

          [ $# -ge 2 ] || usage
          profile=$1 action=$2
          shift 2
          case "$profile" in ${names}) ;; *) usage ;; esac
          id_file="${cfg.credentialsDir}/''${profile}TsClientId"
          secret_file="${cfg.credentialsDir}/''${profile}TsClientSecret"
          [ -r "$id_file" ] && [ -r "$secret_file" ] || die "no admin client for $profile in ${cfg.credentialsDir}"

          api=https://api.tailscale.com/api/v2
          # call METHOD PATH [JSON]: the response body; fails with Tailscale's message
          call() {
            local out status
            out=$(curl -s -w '\n%{http_code}' -X "$1" "$api$2" -H "Authorization: Bearer $token" \
              ''${3:+-H "Content-Type: application/json" -d "$3"}) || die "could not reach the Tailscale API"
            status=''${out##*$'\n'}
            out=''${out%$'\n'*}
            case "$status" in
              2*) printf '%s' "$out" ;;
              *) die "$1 $2: HTTP $status: $(printf '%s' "$out" | jq -r '.message // .' 2>/dev/null | head -c 300)" ;;
            esac
          }

          token=$(curl -s -X POST "$api/oauth/token" \
            -d "client_id=$(cat "$id_file")" -d "client_secret=$(cat "$secret_file")" | jq -r '.access_token // empty')
          [ -n "$token" ] || die "the $profile admin client was refused an OAuth token"

          # the devices as {id, name (MagicDNS short name), hostname, os, online, lastSeen, days, tags}
          devs=$(call GET "/tailnet/-/devices?fields=all" | jq -c '[.devices[] | {
            id: .nodeId, name: (.name | split(".")[0]), hostname, os,
            online: (.connectedToControl // false), lastSeen: (.lastSeen // ""),
            days: (if .lastSeen then (now - (.lastSeen | sub("\\.[0-9]+"; "") | fromdateiso8601)) / 86400 | floor else 0 end),
            tags: (.tags // [])
          }]')

          case "$action" in
            list)
              [ $# -eq 0 ] || usage
              printf '%s' "$devs" | jq -r 'sort_by(.name)[] |
                [.name, .os, (if .online then "online" else "offline" end), .lastSeen[:16], (.tags | join(","))] | @tsv' |
                column -t -s $'\t'
              ;;

            prune)
              match="" older=0 apply=0
              while [ $# -gt 0 ]; do
                case "$1" in
                  --match) match=''${2:?}; shift 2 ;;
                  --older-than) older=''${2:?}; shift 2 ;;
                  --apply) apply=1; shift ;;
                  *) usage ;;
                esac
              done
              plan=$(printf '%s' "$devs" | jq -c --arg re "$match" --argjson older "$older" '
                . as $all
                # per hostname, newest first: online before offline, then by last seen
                | [group_by(.hostname)[] | sort_by([.online, .lastSeen]) | reverse] as $groups
                | [$groups[] | .[0] as $k | .[1:][] | select(.online | not)
                    | . + {why: "older copy of \($k.name)"}] as $dups
                | [$all[] | select(.online | not)
                    | if $re != "" and (.name | test($re)) then . + {why: "matches \($re)"}
                      elif $older > 0 and .days > $older then . + {why: "unseen \(.days) days"}
                      else empty end] as $hits
                | ($dups + $hits | unique_by(.id)) as $del
                | ([$del[].id]) as $gone
                | [$all[] | select(.id as $i | $gone | index($i) | not)] as $kept
                | {
                    delete: ($del | sort_by(.name)),
                    # only the suffix Tailscale adds (<hostname>-N), not a name given on purpose
                    rename: [$kept[]
                      | select(.hostname | test("^[a-z0-9]([a-z0-9-]*[a-z0-9])?$"))
                      | .hostname as $h
                      | select(.name | test("^\($h)-[0-9]+$"))
                      | select([$kept[] | select(.name == $h)] | length == 0)
                      | {id, from: .name, to: .hostname}]
                  }')
              printf '%s' "$plan" | jq -r '.delete[] | "delete  \(.name)  (\(.os), \(.why))"'
              printf '%s' "$plan" | jq -r '.rename[] | "rename  \(.from) -> \(.to)"'
              n=$(printf '%s' "$plan" | jq '(.delete | length) + (.rename | length)')
              if [ "$n" = 0 ]; then echo "nothing to prune"; exit 0; fi
              if [ "$apply" = 0 ]; then echo "dry run: --apply to make these changes"; exit 0; fi
              for id in $(printf '%s' "$plan" | jq -r '.delete[].id'); do
                call DELETE "/device/$id" >/dev/null
              done
              printf '%s' "$plan" | jq -c '.rename[]' | while read -r r; do
                call POST "/device/$(printf '%s' "$r" | jq -r .id)/name" "$(printf '%s' "$r" | jq -c '{name: .to}')" >/dev/null
              done
              echo "done: $(printf '%s' "$plan" | jq '.delete | length') deleted, $(printf '%s' "$plan" | jq '.rename | length') renamed"
              ;;

            rename)
              [ $# -eq 2 ] || usage
              from=$1 to=$2
              ids=$(printf '%s' "$devs" | jq -r --arg n "$from" '.[] | select(.name == $n) | .id')
              [ "$(printf '%s\n' "$ids" | grep -c .)" = 1 ] || die "want one device named $from, found: ''${ids:-none}"
              taken=$(printf '%s' "$devs" | jq --arg n "$to" '[.[] | select(.name == $n)] | length')
              [ "$taken" = 0 ] || die "$to is taken"
              call POST "/device/$ids/name" "$(jq -cn --arg n "$to" '{name: $n}')" >/dev/null
              echo "$from -> $to"
              ;;

            *) usage ;;
          esac
        '';
      };
    in
    {
      imports = [ self.homeModules.cli ];

      options.neusis.tailscale.admin = {
        enable = lib.mkEnableOption "the commands that administer tailnets: `neusis ts authkey`, `routes` and `devices`";

        profiles = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          example = [ "work" ];
          description = "The tailnets the commands know, by the names their files start with.";
        };

        credentialsDir = lib.mkOption {
          type = lib.types.str;
          default = "${config.home.homeDirectory}/.config/tailscale-admin";
          defaultText = lib.literalExpression ''"''${config.home.homeDirectory}/.config/tailscale-admin"'';
          description = ''
            Where each tailnet's OAuth client is, as the files `<profile>TsClientId` and
            `<profile>TsClientSecret`.
          '';
        };

        secretsDir = lib.mkOption {
          type = lib.types.str;
          example = "secrets/lab";
          description = ''
            The directory of the checkout that holds `<profile>TsAuthKey.age`, the auth key
            machines join with, relative to its root.
          '';
        };
      };

      config = lib.mkIf cfg.enable {
        neusis.cli.enable = true;
        home.packages = [ self.packages.${pkgs.stdenv.hostPlatform.system}.neusis-ts ];
        # where neusis-ts finds them (cli.nix)
        xdg.configFile = {
          "neusis/ts/authkey".source = authkey;
          "neusis/ts/routes".source = routes;
          "neusis/ts/devices".source = devices;
        };
      };
    };
}
