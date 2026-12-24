#!/bin/zsh
# Usage: ./kawoosh-candidate.sh <label> [frame=16] [norender]
# Renders the kawoosh model and keeps frame <frame> over grass as
# tools/sprites/out/kawoosh-candidates/<nn>-<label>.png (never deleted), plus a copy of lib/kawoosh.js.
set -eo pipefail
cd "${0:A:h}"
if [[ -z "$1" || "$1" == -* ]]; then
  echo "Usage: ./kawoosh-candidate.sh <label> [frame] [norender]. Preview with ?kawoosh=local or bake with node kawoosh-bake.mjs." >&2
  exit 1
fi
export FACTORIO_DATA="$HOME/Library/Application Support/Steam/steamapps/common/Factorio/factorio.app/Contents/data"
[[ "$3" == "norender" ]] || node render.mjs stargate-kawoosh 2>&1 | grep -v "^\s*at " | tail -1
dir=out/kawoosh-candidates; mkdir -p $dir
pngs=($dir/[0-9][0-9]-*.png(N)); last=${pngs[-1]:t}; n=$(printf "%02d" $(( ${last%%-*} + 1 )))
read W H cols divisor gain <<< $(python3 -c "import json;s=json.load(open('out/stargate-kawoosh.json'))['sheets']['kawoosh'];print(s['width'],s['height'],s['line_length'],1 if s.get('halfRes') else 2,s['preview'].get('gain',1))")
f=${2:-16}
out=$dir/$n-$1.png
# The sheet stores half the light. Scale the composite in RGB so even translucent highlights
# can exceed their alpha, just like the second, additive pass in the preview.
ffmpeg -v error -y -f lavfi -i "color=c=0x5a5a2a:s=${W}x${H},format=rgba" -i out/stargate-kawoosh-kawoosh.png -filter_complex "
  [0]lutrgb=r=val/${gain}:g=val/${gain}:b=val/${gain}[bg];
  [1]crop=${W}:${H}:$(( (f%cols)*W )):$(( (f/cols)*H ))[k];
  [bg][k]overlay=format=rgb,lutrgb=r=val*${gain}:g=val*${gain}:b=val*${gain},scale=iw/$divisor:-1" -frames:v 1 $out
cp lib/kawoosh.js $dir/$n-$1.kawoosh.js
echo $PWD/$out
