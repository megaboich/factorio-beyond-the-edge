#!/usr/bin/env bash
# Films the first story of the trailer from the author's save with the director mod (director/clips.lua).
#
#   ./record.sh plan              headless run that logs the events and the character's path
#   LENGTH=33 ./record.sh 7       records the run on Nauvis to video-demo-output/stargate/7.mov
#   LENGTH=41 ./record.sh 7b      records the same run on Aquilo to 7b.mov
#   ./record.sh photos            screenshots of the same burst for the thumbnail, to video-demo-output/stargate/photos/
#
# The game's music is off, because the trailer gets its music in the edit. Keep the game's sound on.
# Uses your installed mods and their settings; the save defaults to "Continents - stargate-trailer3.zip"
# (override with SAVE=/path/to/save.zip).
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
CLIP="${1:?usage: record.sh plan|photos|CLIP}"
OUT="$(cd "$HERE/../../.." && pwd)/video-demo-output/stargate"
F="${FACTORIO_BIN:-$HOME/Library/Application Support/Steam/steamapps/common/Factorio/factorio.app/Contents/MacOS/factorio}"
USER_DATA="$HOME/Library/Application Support/factorio"
SAVE="${SAVE:-$USER_DATA/saves/Continents - stargate-trailer3.zip}"
RUN="$OUT/run"; MODS="$RUN/mods"; LOG="$RUN/factorio.log"; BIN="$OUT/bin"
TOOLS="$HERE/../../../tools"

rm -rf "$RUN"; mkdir -p "$MODS/bte-video-director" "$RUN/write"
cp "$USER_DATA/mods/"*.zip "$USER_DATA/mods/mod-list.json" "$USER_DATA/mods/mod-settings.dat" "$MODS/"
cp "$HERE/director/"* "$MODS/bte-video-director/"
echo "return \"${CLIP/plan/${PLAN_CLIP:-7}}\"" > "$MODS/bte-video-director/clip.lua"
python3 - "$MODS/mod-list.json" <<'EOF'
import json, sys
p = sys.argv[1]; d = json.load(open(p))
d["mods"] = [m for m in d["mods"] if m["name"] != "bte-video-director"] + [{"name": "bte-video-director", "enabled": True}]
json.dump(d, open(p, "w"))
EOF

if [[ "$CLIP" == plan ]]; then
  printf '[path]\nread-data=__PATH__system-read-data__\nwrite-data=%s\n' "$RUN/write" > "$RUN/config.ini"
  "$F" --config "$RUN/config.ini" --mod-directory "$MODS" --benchmark "$SAVE" \
    --benchmark-ticks "${PLAN_TICKS:-1900}" --benchmark-runs 1 > "$LOG" 2>&1 || true
  grep -E "DIRECTOR|Error" "$LOG"
  exit 0
fi

mkdir -p "$BIN"
for t in winbounds movemouse front; do
  [[ "$BIN/$t" -nt "$TOOLS/$t.swift" ]] || swiftc -O "$TOOLS/$t.swift" -o "$BIN/$t"
done

# A copy of your config: windowed at 100% UI scale. Your own config.ini is not changed.
sed -e 's/^; full-screen=.*/full-screen=false/' -e 's/^full-screen=.*/full-screen=false/' \
    -e 's/^ui-scale-mode=.*/ui-scale-mode=manual-pixels/' \
    -e 's/^; custom-ui-scale=.*/custom-ui-scale=1/' -e 's/^custom-ui-scale=.*/custom-ui-scale=1/' \
    -e 's/^;* *hide-achievement-popups=.*/hide-achievement-popups=true/' \
    -e 's/^;* *music-volume=.*/music-volume=0/' \
    -e '/^;* *show-fps=/d' -e 's/^\[debug\]$/[debug]\
show-fps=never/' \
    "$USER_DATA/config/config.ini" > "$RUN/config.ini"  # show-fps: no FPS counter over the picture

# The previous take's game must have quit: it holds a lock on the write directory.
while pgrep -f "MacOS/factorio" >/dev/null; do sleep 0.5; done

# steam_appid.txt in the working directory lets the Steam build start by itself, as live.py does. Started
# through Steam, its window can stay behind the others. Every path given to Factorio must be absolute.
mkdir -p "$RUN/cwd"; echo 427520 > "$RUN/cwd/steam_appid.txt"
(cd "$RUN/cwd" && "$F" --config "$RUN/config.ini" --mod-directory "$MODS" \
  --window-size 1920x1080 --disable-migration-window --load-game "$SAVE" > "$LOG" 2>&1 &)
until grep -qE "DIRECTOR ready|Error" "$LOG" 2>/dev/null; do sleep 0.2; done
if [[ "$CLIP" == photos ]]; then
  until grep -qE "DIRECTOR done|Error" "$LOG"; do sleep 0.5; done
  sleep 2  # the last screenshot is still being written
  pkill -f "MacOS/factorio" || true
  rm -rf "$OUT/photos"; mv "$USER_DATA/script-output/bte-photos" "$OUT/photos"
  grep -E "DIRECTOR (event|done)|Error" "$LOG"
  exit 0
fi
# Screen capture records whatever is on top in that rectangle, so bring the game to the front.
if ! "$BIN/front" "$(pgrep -f "MacOS/factorio" | head -1)"; then
  echo "The game did not come to the front: nothing recorded" >&2
  pkill -f "MacOS/factorio" || true
  exit 1
fi
sleep 1

IFS=, read -r WX WY WW WH < <("$BIN/winbounds" factorio)
RECT="$WX,$((WY + WH - 1080)),1920,1080"
echo "window $WX,$WY ${WW}x$WH -> recording $RECT"
"$BIN/movemouse" $((WX + WW + 40)) $((WY + WH / 2))
mkdir -p "$OUT"; rm -f "$OUT/$CLIP.mov"
# Long enough for the wait before the clip and the clip itself (sent + to ticks, at 60 a second).
SECONDS_LONG="${LENGTH:-45}"
screencapture -v -x -A -V "$SECONDS_LONG" -R "$RECT" "$OUT/$CLIP.mov" &
REC=$!
until grep -qE "DIRECTOR done|Error" "$LOG"; do sleep 0.5; done
wait $REC || true  # stops by itself after -V seconds; interrupting can leave the file unfinished
pkill -f "MacOS/factorio" || true
cp "$LOG" "$OUT/$CLIP.log"  # its wall-clock times place the events in the recording
grep -E "DIRECTOR|Error" "$LOG"
