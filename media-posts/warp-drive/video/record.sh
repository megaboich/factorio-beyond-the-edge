#!/usr/bin/env bash
# Films the Warp Drive demo in one continuous take from the author's save, driven by the
# director mod (director/scenario.lua).
#
#   ./record.sh plan         headless run: logs the scenario's marks and the ship's speed
#   ./record.sh probe        game window, no video: takes the screenshots the scenario asks for
#   ./record.sh [take]       records the game window to video-demo-output/warp-drive/v2/<take>.mov
#
# The director asks for real mouse and keyboard input (clicks in the drive's window, the map key)
# by logging "DIRECTOR input ..." lines; this script plays them with tools/input.swift, in
# 1080p pixels of the filmed area. Accept the Steam custom-arguments prompt when it appears, and
# keep the game's sound on. The save defaults to "Continents - warp drive - video demo.zip"
# (override with SAVE=/path/to/save.zip). SCENE=name picks another scenario file (probe scenes).
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
TAKE="${1:-take}"
OUT="$HERE/../../video-demo-output/warp-drive/v2"
F="${FACTORIO_BIN:-$HOME/Library/Application Support/Steam/steamapps/common/Factorio/factorio.app/Contents/MacOS/factorio}"
USER_DATA="$HOME/Library/Application Support/factorio"
SAVE="${SAVE:-$USER_DATA/saves/Continents - warp drive - video demo.zip}"
RUN="$OUT/run"; MODS="$RUN/mods"; LOG="$RUN/factorio.log"; BIN="$OUT/bin"
TOOLS="$HERE/../../tools"
UI_SCALE="${UI_SCALE:-1.25}"

while pgrep -f "MacOS/factorio" >/dev/null; do sleep 0.5; done

rm -rf "$RUN"; mkdir -p "$MODS/bte-video-director" "$RUN/write" "$OUT"
cp "$USER_DATA/mods/"*.zip "$USER_DATA/mods/mod-list.json" "$USER_DATA/mods/mod-settings.dat" "$MODS/"
cp "$HERE/director/"* "$MODS/bte-video-director/"
printf 'return "%s"\n' "${SCENE:-scenario}" > "$MODS/bte-video-director/scene.lua"
# The window is HIDE_TOP px taller than the film, and only its bottom 1080 px are filmed, so the
# remote view's title bar stays out of the picture. All coordinates the director uses are in the
# filmed area.
# BORDER px more on the other three sides likewise hide the remote view's frame.
HIDE_TOP="${HIDE_TOP:-50}"; BORDER="${BORDER:-16}"
printf 'return {hide_top = %d, border = %d}\n' "$HIDE_TOP" "$BORDER" > "$MODS/bte-video-director/view.lua"
# An empty mod named like Warp Drive's test helper turns on its remote interface, so the director
# can put the drive in warp mode before the film starts.
mkdir -p "$MODS/bte-warp-drive-runtime-test"
printf '{"name":"bte-warp-drive-runtime-test","version":"0.0.1","title":"x","author":"bte","factorio_version":"2.1","dependencies":["bte-warp-drive"]}' > "$MODS/bte-warp-drive-runtime-test/info.json"
python3 - "$MODS/mod-list.json" <<'EOF'
import json, sys
p = sys.argv[1]; d = json.load(open(p))
extra = ["bte-video-director", "bte-warp-drive-runtime-test"]
d["mods"] = [m for m in d["mods"] if m["name"] not in extra] + [{"name": n, "enabled": True} for n in extra]
json.dump(d, open(p, "w"))
EOF

if [[ "$TAKE" == plan ]]; then
  printf '[path]\nread-data=__PATH__system-read-data__\nwrite-data=%s\n' "$RUN/write" > "$RUN/config.ini"
  "$F" --config "$RUN/config.ini" --mod-directory "$MODS" --benchmark "$SAVE" \
    --benchmark-ticks "${PLAN_TICKS:-20000}" --benchmark-runs 1 > "$LOG" 2>&1 || true
  grep -E "DIRECTOR|Error" "$LOG" | sed 's/^.*DIRECTOR/DIRECTOR/'
  exit 0
fi

mkdir -p "$BIN"
for t in winbounds input; do
  [[ "$BIN/$t" -nt "$TOOLS/$t.swift" ]] || swiftc -O "$TOOLS/$t.swift" -o "$BIN/$t"
done

# A copy of your config: windowed at UI_SCALE, no FPS counter. Your own config.ini is not changed.
sed -e 's/^; full-screen=.*/full-screen=false/' -e 's/^full-screen=.*/full-screen=false/' \
    -e 's/^ui-scale-mode=.*/ui-scale-mode=manual-pixels/' \
    -e "s/^; custom-ui-scale=.*/custom-ui-scale=$UI_SCALE/" -e "s/^custom-ui-scale=.*/custom-ui-scale=$UI_SCALE/" \
    -e 's/^;* *hide-achievement-popups=.*/hide-achievement-popups=true/' \
    -e '/^;* *show-fps=/d' -e 's/^\[debug\]$/[debug]\
show-fps=never/' \
    "$USER_DATA/config/config.ini" > "$RUN/config.ini"

(SteamAppId=427520 SteamGameId=427520 "$F" --config "$RUN/config.ini" --mod-directory "$MODS" \
  --window-size $((1920 + 2 * BORDER))x$((1080 + HIDE_TOP + BORDER)) --disable-migration-window --load-game "$SAVE" > "$LOG" 2>&1 &)
until grep -qE "DIRECTOR ready|Error" "$LOG" 2>/dev/null; do sleep 0.2; done
osascript -e 'tell application "System Events" to set frontmost of (first process whose name contains "factorio") to true' || true

IFS=, read -r WX WY WW WH < <("$BIN/winbounds" factorio)
X0=$((WX + BORDER)); Y0=$((WY + WH - 1080 - BORDER))
RECT="$X0,$Y0,1920,1080"
echo "window $WX,$WY ${WW}x$WH -> filming $RECT"
"$BIN/input" move $((X0 + 1900)) $((Y0 + 1060)) 50
TOTAL=$(sed -nE 's/.*DIRECTOR ready total ([0-9]+).*/\1/p' "$LOG")
REC=""
if [[ "$TAKE" != probe ]]; then
  rm -f "$OUT/$TAKE.mov"
  # -A records system audio (the game sound); -x only silences the shutter sound.
  screencapture -v -x -C -A -V $((TOTAL / 60 + 5)) -R "$RECT" "$OUT/$TAKE.mov" &
  REC=$!
fi

# Plays the director's input requests as they appear in the log. Coordinates are in the filmed
# area; they are moved to screen points here.
play_input() {
  tail -n +1 -F "$LOG" 2>/dev/null | while read -r line; do
    case "$line" in
      *"DIRECTOR input "*)
        set -- ${line#*DIRECTOR input }
        cmd=$1; shift
        case "$cmd" in
          move|click) "$BIN/input" "$cmd" $(($1 + X0)) $(($2 + Y0)) ${3:-} ;;
          scroll) "$BIN/input" scroll $(($1 + X0)) $(($2 + Y0)) "$3" ;;
          drag) "$BIN/input" drag $(($1 + X0)) $(($2 + Y0)) $(($3 + X0)) $(($4 + Y0)) ${5:-} ;;
          key) "$BIN/input" key "$@" ;;
        esac ;;
      *"DIRECTOR snap "*)
        name=$(echo "${line#*DIRECTOR snap }" | awk '{print $1}')
        screencapture -x -R "$RECT" "$OUT/snap-$name.png" ;;
    esac
  done
}
play_input &
PLAY=$!
# Hard limit: the recording and the game stop at the scenario's planned length (`total`), even
# when a step is stuck. The recording waits for nothing past it.
DEADLINE=$((SECONDS + TOTAL / 60 + 5))
until grep -qE "DIRECTOR done|Error while running" "$LOG" || (( SECONDS > DEADLINE )); do sleep 0.5; done
sleep 1
pkill -P "$PLAY" 2>/dev/null || true; kill "$PLAY" 2>/dev/null || true
# screencapture -V films its full length; once the director is done, stop it early (SIGINT
# finalizes the file) so the game does not sit idle in front of the camera.
[[ -n "$REC" ]] && { kill -INT "$REC" 2>/dev/null || true; wait "$REC" || true; }
pkill -f "MacOS/factorio" || true
# Each mark line ends with the log's wall-clock time: the game can run a little slower than real
# time while filming, and the edit times overlays by the wall clock (the recording's clock).
grep -E "DIRECTOR (mark|ready|done)|Error" "$LOG" | sed -E 's/^ *([0-9.]+) .*DIRECTOR(.*)$/DIRECTOR\2 \1/' > "$OUT/${TAKE}.marks.txt"
cat "$OUT/${TAKE}.marks.txt"
