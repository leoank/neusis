# Tasks

Loose todos not tied to a page. Anything tied to an experiment, run or material belongs on
that page instead.

- [ ] Add tests/machines/curiosity.test.nix (identity + bootstrap key, initrd host-key copy from SPARKDATA, n1x modules, users/homes, services, live deploy group) once curiosity stops changing by hand (AGS-20261111-h1kr9f)
- [ ] Move claude (agent-harness) to mxc confinement: rc2s2 launch profiles need a bubblewrap backend on Linux and `rc2s2 run --profile`; then wrap claude with it on both platforms (jail.nix dropped for claude 2026-11-11, AGS-20261111-h1kr9f)
- [ ] Check :KalamImageRefresh in kitty after the switch: overwrite a JPEG shown in a markdown file and one opened as an image buffer, run the command, both show the new picture (EXP-20261124-10vsty)
- [ ] rogue: home agenix secrets live in $TMPDIR ($TMPDIR/agenix.d) and macOS's periodic cleanup deletes the ones unread for ~3 days (the tailscale-admin clients vanished by 2026-12-02); move secretsDir out of T or re-run activate-agenix on a timer
- [ ] Experiment before deciding: run the pre-commit verification (T0 both sets, the checks, the host builds and evals) in parallel instead of one after another — measure wall time, peak memory on rogue and builder use for both orders on the same commit, then Ank decides (asked 2026-12-10)
- [ ] LMB storage 1: on-demand SMB mounts on rogue for Istore science-data-home and teraraid, beside lmb-cephfs (cephfs2 done 2026-12-21). Blocked: istore and nfs1 need /32 routes on bbaum-pc-5, then `neusis-ts-routes`; teraraid is teraraid3 (Ank, 2026-12-21; /teraraid3/kumar made on hex), its share name still to probe (EXP-20261221-dh6e6d) p:1
- [ ] LMB storage 2: an atg entry in ank's ssh config with a jump to hex/hal/max for off-site use (password + TOTP, interactive only) p:2
- [x] LMB storage 3: globus-cli in ank's home for scripted transfers to and from /atg_import p:1 done:2026-12-21
- [ ] LMB storage 4: a quota alias on the sparks: /public/com/zquota for home, cdu -q for Ceph p:3
- [ ] LMB storage 5: ask Scientific Computing to mount /scratch on lgspark3/4/5 (lgspark1 has it) and where personal Ceph backups live now (/cephfs-backup is gone from hex) p:2
