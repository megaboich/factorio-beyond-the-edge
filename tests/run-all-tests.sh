#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# Check the full tree once. Standalone Factorio runners check their own mods.
python3 "$REPO_DIR/tests/check-lua.py"
export BTE_LUA_CHECKED="$REPO_DIR"

# The Factorio runners share a cache and must run sequentially.
"$REPO_DIR/tests/run-prototype-tests.sh"
"$REPO_DIR/warp-drive/tests/run-runtime-tests.sh"
"$REPO_DIR/stargate/tests/run-runtime-tests.sh"
# Only a graphics run has a player and can save. These open a game window; leave it alone until it closes.
BTE_GUI_TEST=1 "$REPO_DIR/warp-drive/tests/run-runtime-tests.sh"
BTE_RIDER_TEST=1 "$REPO_DIR/stargate/tests/run-runtime-tests.sh"
BTE_CUT_REPLAY=1 "$REPO_DIR/stargate/tests/run-runtime-tests.sh"
"$REPO_DIR/stargate/tests/run-ltn-tests.sh"
"$REPO_DIR/stargate/tests/run-cybersyn-tests.sh"
# Winter is Coming cannot be downloaded without an account, so its test runs only with WINTER_MOD.
if [[ -n "${WINTER_MOD:-}" ]]; then
  "$REPO_DIR/stargate/tests/run-winter-tests.sh"
fi
npm --prefix "$REPO_DIR/tools/html-emulator" test
