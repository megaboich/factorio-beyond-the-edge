#!/usr/bin/env bash
# Films the Space Lab demo (v3) from the author's save with the director mod (director/shots.lua).
#
#   ./record.sh plan     headless run: logs each shot's chosen machine and its status
#   ./record.sh [take]   records the game window to video-demo-output/spacelab/v3/<take>.mov
#                        (default take name: take)
#
# Accept the Steam custom-arguments prompt when it appears, and keep the game's sound on. Uses your
# installed mods and their settings; the save defaults to "Continents - SpaceLab - Demo.zip"
# (override with SAVE=/path/to/save.zip).
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
TAKE="${1:-take}"
OUT="$HERE/../../video-demo-output/spacelab/v3"
F="${FACTORIO_BIN:-$HOME/Library/Application Support/Steam/steamapps/common/Factorio/factorio.app/Contents/MacOS/factorio}"
USER_DATA="$HOME/Library/Application Support/factorio"
SAVE="${SAVE:-$USER_DATA/saves/Continents - SpaceLab - Demo.zip}"
RUN="$OUT/run"; MODS="$RUN/mods"; LOG="$RUN/factorio.log"; BIN="$OUT/bin"
TOOLS="$HERE/../../tools"

# The previous take's game must have quit: it holds a lock on the write directory.
while pgrep -f "MacOS/factorio" >/dev/null; do sleep 0.5; done

rm -rf "$RUN"; mkdir -p "$MODS/bte-video-director" "$RUN/write"
cp "$USER_DATA/mods/"*.zip "$USER_DATA/mods/mod-list.json" "$USER_DATA/mods/mod-settings.dat" "$MODS/"
cp "$HERE/director/"* "$MODS/bte-video-director/"
# HIDE_TOP=px makes the window that much taller; only its bottom 1080 px are filmed, so the
# platform panel in the top right stays out of the picture. The director moves the camera down
# by half of it, so shots stay centred in the filmed part.
printf 'return {hide_top = %d}\n' "${HIDE_TOP:-0}" > "$MODS/bte-video-director/view.lua"
if [[ -n "${ONLY:-}" ]]; then
  printf 'return {%s}\n' "$(for n in $ONLY; do printf '["%s"] = true, ' "$n"; done)" > "$MODS/bte-video-director/only.lua"
fi
python3 - "$MODS/mod-list.json" <<'EOF'
import json, sys
p = sys.argv[1]; d = json.load(open(p))
d["mods"] = [m for m in d["mods"] if m["name"] != "bte-video-director"] + [{"name": "bte-video-director", "enabled": True}]
json.dump(d, open(p, "w"))
EOF

if [[ "$TAKE" == plan ]]; then
  printf '[path]\nread-data=__PATH__system-read-data__\nwrite-data=%s\n' "$RUN/write" > "$RUN/config.ini"
  "$F" --config "$RUN/config.ini" --mod-directory "$MODS" --benchmark "$SAVE" \
    --benchmark-ticks "${PLAN_TICKS:-12000}" --benchmark-runs 1 > "$LOG" 2>&1 || true
  grep -E "DIRECTOR|Error" "$LOG" | sed 's/^.*DIRECTOR/DIRECTOR/'
  exit 0
fi

mkdir -p "$BIN"
for t in winbounds movemouse; do
  [[ "$BIN/$t" -nt "$TOOLS/$t.swift" ]] || swiftc -O "$TOOLS/$t.swift" -o "$BIN/$t"
done

# A copy of your config: windowed at 100% UI scale (or UI_SCALE), no FPS counter. Your own config.ini is not changed.
sed -e 's/^; full-screen=.*/full-screen=false/' -e 's/^full-screen=.*/full-screen=false/' \
    -e 's/^ui-scale-mode=.*/ui-scale-mode=manual-pixels/' \
    -e "s/^; custom-ui-scale=.*/custom-ui-scale=${UI_SCALE:-1}/" -e "s/^custom-ui-scale=.*/custom-ui-scale=${UI_SCALE:-1}/" \
    -e 's/^;* *hide-achievement-popups=.*/hide-achievement-popups=true/' \
    -e '/^;* *show-fps=/d' -e 's/^\[debug\]$/[debug]\
show-fps=never/' \
    "$USER_DATA/config/config.ini" > "$RUN/config.ini"

# SteamAppId lets the Steam build start with custom arguments. Steam restarts the game from
# another directory, so every path given to Factorio must be absolute.
(SteamAppId=427520 SteamGameId=427520 "$F" --config "$RUN/config.ini" --mod-directory "$MODS" \
  --window-size 1920x$((1080 + ${HIDE_TOP:-0})) --disable-migration-window --load-game "$SAVE" > "$LOG" 2>&1 &)
until grep -qE "DIRECTOR ready|Error" "$LOG" 2>/dev/null; do sleep 0.2; done
# Screen capture records whatever is on top in that rectangle, so bring the game to the front.
osascript -e 'tell application "System Events" to set frontmost of (first process whose name contains "factorio") to true' || true

IFS=, read -r WX WY WW WH < <("$BIN/winbounds" factorio)
RECT="$WX,$((WY + WH - 1080)),1920,1080"
echo "window $WX,$WY ${WW}x$WH -> recording $RECT"
"$BIN/movemouse" $((WX + WW + 40)) $((WY + WH / 2))
TOTAL=$(sed -nE 's/.*DIRECTOR ready total ([0-9]+).*/\1/p' "$LOG")
mkdir -p "$OUT"; rm -f "$OUT/$TAKE.mov"
# -A records system audio (the game sound); -x only silences the shutter sound.
screencapture -v -x -A -V $((TOTAL / 60 + 14)) -R "$RECT" "$OUT/$TAKE.mov" &
REC=$!
until grep -qE "DIRECTOR done|Error" "$LOG"; do sleep 0.5; done
wait $REC || true  # stops by itself after -V seconds; interrupting can leave the file unfinished
pkill -f "MacOS/factorio" || true
grep -E "DIRECTOR|Error" "$LOG" | sed 's/^.*DIRECTOR/DIRECTOR/'
