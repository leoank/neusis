# A server's journal, sent to the hub's Loki (hub-logs.nix) by Grafana Alloy:
# `neusis.metrics.journal`, NixOS. Each line has the labels `machine` and `unit`. While the hub is
# away Alloy waits, and then sends on from where it was.
{ ... }:
{
  flake.nixosModules.metrics =
    { config, lib, ... }:
    let
      cfg = config.neusis.metrics.journal;
      string = builtins.toJSON;
    in
    {
      options.neusis.metrics.journal = {
        enable = lib.mkEnableOption "sending the journal to the metrics hub";
        hub = lib.mkOption {
          type = lib.types.str;
          example = "http://hub:3100";
          description = "The address of the hub's Loki, on the tailnet.";
        };
        machine = lib.mkOption {
          type = lib.types.str;
          default = config.networking.hostName;
          defaultText = lib.literalExpression "config.networking.hostName";
          description = "The label `machine` of its lines; the same as its metrics have on the hub.";
        };
      };

      config = lib.mkIf cfg.enable {
        services.alloy = {
          enable = true;
          extraFlags = [ "--disable-reporting" ];
        };
        environment.etc."alloy/config.alloy".text = ''
          loki.relabel "journal" {
            forward_to = []
            rule {
              source_labels = ["__journal__systemd_unit"]
              target_label  = "unit"
            }
          }

          loki.source.journal "journal" {
            max_age       = "12h"
            labels        = { job = "systemd-journal", machine = ${string cfg.machine} }
            relabel_rules = loki.relabel.journal.rules
            forward_to    = [loki.write.hub.receiver]
          }

          loki.write "hub" {
            endpoint {
              url = ${string "${cfg.hub}/loki/api/v1/push"}
              // for ever: after the default ten tries the lines are dropped
              max_backoff_retries = 0
            }
          }
        '';
      };
    };
}
