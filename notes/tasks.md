# Tasks

Loose todos not tied to a page. Anything tied to an experiment, run or material belongs on
that page instead.

- [ ] Add tests/machines/curiosity.test.nix (identity + bootstrap key, initrd host-key copy from SPARKDATA, n1x modules, users/homes, services, live deploy group) once curiosity stops changing by hand (AGS-20261111-h1kr9f)
- [ ] Move claude (agent-harness) to mxc confinement: rc2s2 launch profiles need a bubblewrap backend on Linux and `rc2s2 run --profile`; then wrap claude with it on both platforms (jail.nix dropped for claude 2026-11-11, AGS-20261111-h1kr9f)
- [ ] Check :KalamImageRefresh in kitty after the switch: overwrite a JPEG shown in a markdown file and one opened as an image buffer, run the command, both show the new picture (EXP-20261124-10vsty)
- [ ] rogue: home agenix secrets live in $TMPDIR ($TMPDIR/agenix.d) and macOS's periodic cleanup deletes the ones unread for ~3 days (the tailscale-admin clients vanished by 2026-12-02); move secretsDir out of T or re-run activate-agenix on a timer
