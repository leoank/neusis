# neusis update watch: this machine's comin builds, live in nix-output-monitor.
# comin runs `nix build -L`, whose plain lines nom reads into its build graph; it logs to
# /var/log/comin.log on Darwin and to the journal on NixOS. Starts at the end of the log (the
# build under way); Ctrl-C to leave. Over ssh: `ssh -t <host> neusis update watch`.
if [ "$(uname)" = Darwin ]; then
  tail -n0 -F /var/log/comin.log | nom
else
  journalctl -u comin -f -n0 -o cat | nom
fi
