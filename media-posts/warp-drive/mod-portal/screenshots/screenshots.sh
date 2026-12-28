#!/usr/bin/env bash
# Takes the Warp Drive and Growth Facility gallery screenshots with the current mod sources, in a copy
# of the save of the Warp Drive video, whose ships have both. The save and the test runner's base save stay
# unchanged. Takes about 90 s.
#
#   ./screenshots.sh     writes PNGs to media-posts/video-demo-output/buildings/ (git-ignored); then run
#                        ../../../tools/make-mod-portal-assets.sh for warp-drive and spacelab,
#                        and ../../../tools/mod-thumbnails.py portal
#
# Uses the enabled mods and settings of the installed game. SAVE= picks another save, whose ships must match
# control.lua. On a Steam-only Mac, set FACTORIO_BIN
# (docs/dev/testing-and-probes.md). The helper mod has the name of the Warp Drive's test mod, because
# that opens the remote interface which fills the drive's reserve.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"; ROOT="$(cd "$HERE/../../../.." && pwd)"
USER_DATA="$HOME/Library/Application Support/factorio"
CACHE="${BTE_FACTORIO_HOME:-$HOME/Library/Caches/bte-factorio}"
SHOTS="$CACHE/write-data/script-output"
OUT="$ROOT/media-posts/video-demo-output/buildings"
WORK="$(mktemp -d)"
cp "$CACHE/base.zip" "$WORK/base.zip"
trap 'cp "$WORK/base.zip" "$CACHE/base.zip"; rm -rf "$WORK"' EXIT

# The mod directories must be named after the mods.
for mod in warp-drive spacelab stargate; do cp -R "$ROOT/$mod" "$WORK/bte-$mod"; done
mkdir "$WORK/bte-warp-drive-runtime-test"
cp "$HERE/info.json" "$WORK/bte-warp-drive-runtime-test/"
cp "${CONTROL:-$HERE/control.lua}" "$WORK/bte-warp-drive-runtime-test/control.lua"
mods=()
while IFS= read -r mod; do mods+=("$mod"); done < <(python3 - "$USER_DATA/mods" "$WORK" <<'EOF'
import json, sys
from pathlib import Path
mods, work = Path(sys.argv[1]), Path(sys.argv[2])
for mod in json.loads((mods / "mod-list.json").read_text())["mods"]:
    if mod["enabled"]:
        local = work / mod["name"]
        for path in [local] if local.is_dir() else sorted(mods.glob(mod["name"] + "_*.zip"))[-1:]:
            print(path)
EOF
)

cp "${SAVE:-$USER_DATA/saves/Continents - warp drive - video demo.zip}" "$CACHE/base.zip"
rm -rf "$SHOTS/buildings"
"$ROOT/tests/factorio.sh" graphics 800 "${mods[@]}" "$USER_DATA/mods/mod-settings.dat" \
  "$WORK/bte-warp-drive-runtime-test" > "$CACHE/screenshots.log" 2>&1 || { tail -20 "$CACHE/screenshots.log"; exit 1; }
mkdir -p "$OUT"
cp "$SHOTS/buildings"/*.png "$OUT/"
echo "$OUT"
