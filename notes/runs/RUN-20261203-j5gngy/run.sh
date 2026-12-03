#!/usr/bin/env bash
# RUN-20261203-j5gngy: the Fn row in each Fn-lock state (EXP-20261203-hsfh03). The first run
# (RUN-20261203-hsfh3p) pressed Fn+Esc between its passes, which toggles MSI's Fn lock, so
# neither pass had exactly one of Fn and the lock. Same recorder, this protocol, in order:
#   A. F1 … F12 without Fn          (the lock as the first run left it)
#   B. F1 … F12 holding Fn
#   C. Fn+Esc once                  (toggles the lock)
#   D. F1 … F12 without Fn
#   E. F1 … F12 holding Fn
# 180 s by default; outputs beside this script, or in $YAJNA_RUN_DIR.
set -euo pipefail
export YAJNA_RUN_DIR=${YAJNA_RUN_DIR:-$(dirname "$0")}
export SECONDS_TO_RECORD=${SECONDS_TO_RECORD:-180}
exec "$(dirname "$0")/../RUN-20261203-hsfh3p/run.sh"
