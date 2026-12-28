#!/usr/bin/env bash
# Mod Portal assets: the gallery screenshots in media-posts/<mod>/mod-portal/gallery/, cut from the demo-video recordings and in-game
# screenshots in media-posts/video-demo-output/ (see ../video-workflow.md). Stargate's come from
# ../stargate/mod-portal/screenshots/screenshots.sh, and the close pictures of the Warp Drive and the
# Growth Facility from ../warp-drive/mod-portal/screenshots/screenshots.sh.
#
#   ./make-mod-portal-assets.sh [spacelab|warp-drive|stargate]     all mods, or only one
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"; ROOT="$HERE/../.."; SRC="$HERE/../video-demo-output"
FF=/opt/homebrew/opt/ffmpeg-full/bin/ffmpeg
SL_VIDEO="$SRC/spacelab/master-1440p-pointer.mp4"; WD_VIDEO="$SRC/warp-drive/warp-drive-demo-youtube-1440p.mp4"
SG_SHOTS="$SRC/stargate/screenshots"
ONLY="${1:-}"

# The 144x144 mod thumbnails are made by mod-thumbnails.py.

# Gallery: 1920x1080 JPEGs, named in display order.
shot() { # video-or-image seconds output
  [[ -z "$ONLY" || "$3" == "$ONLY"/* ]] || return 0
  local d="$HERE/../$3"; mkdir -p "$(dirname "$d")"
  if [[ "$2" == - ]]; then "$FF" -loglevel error -y -i "$1" -vf scale=1920:1080:flags=lanczos -q:v 2 "$d"
  else "$FF" -loglevel error -y -ss "$2" -i "$1" -frames:v 1 -vf scale=1920:1080:flags=lanczos -q:v 2 "$d"; fi
}
shot "$SRC/buildings/halls.png" - spacelab/mod-portal/gallery/1-growth-facilities.jpg
shot "$SRC/buildings/halls-close.png" - spacelab/mod-portal/gallery/2-biter-egg-incubation.jpg
shot "$SL_VIDEO" 27 spacelab/mod-portal/gallery/3-shattered-synthesis.jpg
shot "$SL_VIDEO" 39 spacelab/mod-portal/gallery/4-flurolite-condensation.jpg
shot "$SRC/spacelab/thumb/labs-close.png" - spacelab/mod-portal/gallery/5-labs-in-orbit.jpg
shot "$SRC/warp-drive/thumbnail-frames/frame-57.0.png" - warp-drive/mod-portal/gallery/1-warp-jump.jpg
shot "$WD_VIDEO" 62 warp-drive/mod-portal/gallery/2-subspace.jpg
shot "$SRC/buildings/warp-close.png" - warp-drive/mod-portal/gallery/3-warp-drive.jpg
shot "$WD_VIDEO" 45 warp-drive/mod-portal/gallery/4-charging.jpg
shot "$WD_VIDEO" 75 warp-drive/mod-portal/gallery/5-warp-status.jpg
shot "$WD_VIDEO" 115 warp-drive/mod-portal/gallery/6-space-map.jpg
if [[ -z "$ONLY" || "$ONLY" == stargate ]]; then
  # The two gates of one connection at the same moment, side by side with a 4 px gap.
  "$FF" -loglevel error -y -i "$SG_SHOTS/train-in.png" -i "$SG_SHOTS/train-out.png" \
    -filter_complex "[0]pad=962:1080:0:0:black[a];[a][1]hstack" -frames:v 1 -q:v 2 "$HERE/../stargate/mod-portal/gallery/1-trains-between-planets.jpg"
fi
shot "$SG_SHOTS/gleba.png" - stargate/mod-portal/gallery/2-gleba-gate.jpg
shot "$SG_SHOTS/fulgora.png" - stargate/mod-portal/gallery/3-fulgora-at-night.jpg
echo done
