# Deskflow between ank's machines (homeModules/deskflow.nix): rogue's keyboard and mouse drive
# curiosity too. rogue is the server, every other machine a client reaching it as `rogue` on
# the system tailnet (runxi, where both are by default). The layouts depend on where ank sits;
# `deskflow-switch office|college` picks one at runtime, on the server.
{ self, ... }:
let
  server = "rogue";
  # The TLS fingerprints (`deskflow-switch fingerprint` on each machine).
  fingerprints = {
    # rogue keeps the certificate the Deskflow GUI made (2025-09-20), so the machines that
    # trusted it before neusis ran deskflow still do.
    rogue = "v2:sha256:40e4d89baac313ec26c1423a5f154e88672aa5bdc878e9b94d63bc8e025f1e4d";
    # made on the installed system's first activation (2026-12-02)
    curiosity = "v2:sha256:7e5bb9fb2ea685cff4d19130ff564dc535e791a40b80afbb5ea9a7171ad2bc0d";
  };
  # The clients rogue trusted from the GUI before neusis ran deskflow (its trusted-clients,
  # 2026-12-02): presumably the office layout's bbaum-pc-5, chiral and bbaum-pc-7 (curiosity
  # under Windows); the GUI does not record which fingerprint is whose.
  guiTrustedClients = [
    "v2:sha256:3eafa4a18f315183d1576301ca89f95751dc9adec0e7b898b7e06411146cb857"
    "v2:sha256:235d37df57ba43ca33214fd598600eb0d06b21c1818507a50d8f7e81e7200d56"
    "v2:sha256:d1f582b918896a5d901cb8eb39084a798b2572754cfc665fe549739d33eafe4d"
  ];
in
{
  flake.neusis.users.ank.hmBundles.deskflow =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      name = config.ank.host.name;
      isServer = name == server;
    in
    {
      imports = [ self.homeModules.deskflow ];

      # macOS with ank's home key (rogue): deskflow-core from nixpkgs, signed so its
      # Accessibility grant survives rebuilds (ADR-0022), not the cask's app.
      neusis.deskflow.darwin.signing =
        lib.mkIf (pkgs.stdenv.isDarwin && config ? age && config.age.secrets ? neusisCodesignAnk)
          {
            enable = true;
            keyFile = config.age.secrets.neusisCodesignAnk.path;
            certFile = ../../../secrets/ank/neusisCodesignAnk.crt;
          };

      neusis.deskflow = {
        enable = true;
        role = if isServer then "server" else "client";
        screenName = name;
        defaultProfile = "office";
        tls = {
          certificate = lib.mkIf isServer "${config.home.homeDirectory}/Library/Deskflow/tls/deskflow.pem";
          trustedPeers =
            if isServer then
              guiTrustedClients ++ lib.attrValues (lib.removeAttrs fingerprints [ server ])
            else
              [ fingerprints.${server} ];
        };
        profiles = {
          # The office desk: the lab machines around rogue, as the GUI had it; curiosity on
          # the right, under either OS.
          office = {
            inherit server;
            links = {
              rogue = {
                left = "bbaum-pc-5";
                right = "curiosity";
                up = "chiral";
              };
              bbaum-pc-5.right = "rogue";
              curiosity.left = "rogue";
              chiral.down = "rogue";
            };
            aliases.curiosity = [ "bbaum-pc-7" ];
          };
          # College: rogue and curiosity alone, curiosity on the right.
          college = {
            inherit server;
            links = {
              rogue.right = "curiosity";
              curiosity.left = "rogue";
            };
            aliases.curiosity = [ "bbaum-pc-7" ];
          };
        };
      };
    };
}
