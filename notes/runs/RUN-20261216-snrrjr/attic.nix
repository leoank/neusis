{ pkgs, ... }:
{
  systemd.services.atticd-secret = {
    requiredBy = [ "atticd.service" ];
    before = [ "atticd.service" ];
    unitConfig.ConditionPathExists = "!/var/lib/secrets/atticd.env";
    serviceConfig.Type = "oneshot";
    script = ''
      install -d -m 700 /var/lib/secrets
      umask 077
      printf 'ATTIC_SERVER_TOKEN_RS256_SECRET_BASE64="%s"\n' \
        "$(${pkgs.openssl}/bin/openssl genrsa -traditional 4096 | base64 -w0)" \
        > /var/lib/secrets/atticd.env
    '';
  };

  services.atticd = {
    enable = true;
    environmentFile = "/var/lib/secrets/atticd.env";
    settings = {
      listen = "[::]:8080";
      jwt = { };
      compression.type = "zstd";
      garbage-collection = {
        interval = "12 hours";
        default-retention-period = "30 days";
      };
    };
  };
}
