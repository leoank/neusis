# Plain DNS records, not proxied: `neusis.cloudflare.records.<n>` becomes a DNS-only record
# `<hostname> → <content>` in the zone the hostname falls under (longest declared zone suffix
# wins), for a service clients reach on the machine itself (not through a tunnel). The content
# is never in the repo: it is a sensitive variable, `TF_VAR_<variable>` in the operator's
# tf.env, so a machine's public address stays out of git. Requires `cloudflare-provider` in the
# same stack.
{ ... }:
{
  flake.terranixModules.cloudflare-records =
    { config, lib, ... }:
    let
      cfg = config.neusis.cloudflare;
      ref = lib.tf.ref;
      tfName = lib.replaceStrings [ "." "-" ] [ "_" "_" ];

      zoneOf =
        hostname:
        let
          matches = lib.filter (z: hostname == z || lib.hasSuffix ".${z}" hostname) cfg.zones;
          longestFirst = lib.sort (a: b: lib.stringLength a > lib.stringLength b) matches;
        in
        if matches == [ ] then null else lib.head longestFirst;
    in
    {
      options.neusis.cloudflare.records = lib.mkOption {
        default = { };
        description = "DNS-only records whose content comes from a sensitive variable.";
        type = lib.types.attrsOf (
          lib.types.submodule {
            options = {
              hostname = lib.mkOption {
                type = lib.types.str;
                example = "relay.example.org";
                description = "The record's name; must fall under one of `neusis.cloudflare.zones`.";
              };
              type = lib.mkOption {
                type = lib.types.enum [
                  "A"
                  "AAAA"
                ];
                default = "A";
                description = "The record's type.";
              };
              variable = lib.mkOption {
                type = lib.types.str;
                example = "server1_public_ip";
                description = "The sensitive variable holding the content (`TF_VAR_<variable>` in tf.env).";
              };
            };
          }
        );
      };

      config = lib.mkIf (cfg.records != { }) {
        assertions = lib.mapAttrsToList (n: r: {
          assertion = zoneOf r.hostname != null;
          message = "neusis.cloudflare.records.${n}: ${r.hostname} is under none of the declared zones (${toString cfg.zones})";
        }) cfg.records;

        variable = lib.mapAttrs' (
          _: r:
          lib.nameValuePair r.variable {
            type = "string";
            sensitive = true;
          }
        ) cfg.records;

        resource.cloudflare_dns_record = lib.mapAttrs' (
          n: r:
          let
            zone = zoneOf r.hostname;
          in
          lib.nameValuePair "record_${tfName n}" {
            zone_id = if zone == null then "<no zone>" else cfg.zoneId zone;
            name = r.hostname;
            inherit (r) type;
            content = ref "var.${r.variable}";
            proxied = false;
            ttl = 300;
            comment = "neusis: record ${n}";
          }
        ) cfg.records;
      };
    };
}
