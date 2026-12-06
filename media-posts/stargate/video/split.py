#!/usr/bin/env python3
"""Opening sequence: 1a and 1b on one timeline, with a split screen while the train passes.

Both recordings come from takes that play out tick for tick the same (director/control.lua), so
their pictures can run side by side in sync. A divider at x = D(t) splits the frame: Nauvis (1a)
on the left, Vulcanus (1b) on the right, each panel centred on its gate.

- Nauvis full screen while the train approaches.
- Vulcanus slides in from the right as the train nears the gate (D: 1920 to 960).
- Once the whole train is through, Nauvis collapses to the left (D: 960 to 0).
- For the second transfer, Nauvis (1c) slides back in from the left (D: 0 to 960): the copper
  train goes in there while the iron train goes into Vulcanus, then the third train follows. The
  split stays to the end.

    ./split.py          writes video-demo-output/stargate/opening.mp4
"""
import re
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
OUT = HERE.parent.parent / "video-demo-output" / "stargate"
W, H = 1920, 1080

# Ticks before the send at which each clip starts (clips.lua `start`), and the trip's events in ticks
# after the send (clips.lua `ticks`).
A_START, B_START = 300, 180
GONE = 120
# 1c starts 300 ticks before the second train is sent, which is this many ticks after the first.
C_SENT = 2141 - 1141
C_START = C_SENT - 300

# On the common timeline (seconds from the start of 1a):
SLIDE_IN = (A_START - 120) / 60            # 2 s before the locomotive reaches the veil
COLLAPSE = (A_START + GONE + 60) / 60      # 1 s after the last carriage has gone in
MOVE = 1.0                                 # each move takes a second
B_OFFSET = (A_START - B_START) / 60        # 1b starts this much later than 1a
C_OFFSET = (A_START + C_START) / 60        # and 1c this much
SPLIT_AGAIN = (A_START + C_SENT - 120) / 60  # 2 s before the copper train reaches the veil


def live_span(path):
    log = subprocess.run(["ffmpeg", "-i", str(path), "-vf", "blackdetect=d=0.2:pix_th=0.05", "-an",
                          "-f", "null", "-"], capture_output=True, text=True).stderr
    ends = [float(x) for x in re.findall(r"black_end:([0-9.]+)", log)]
    starts = [float(x) for x in re.findall(r"black_start:([0-9.]+)", log)]
    a = ends[0]
    return a, next(s for s in starts if s > a)


def ease(start):
    """Smoothstep from 0 to 1 over MOVE seconds from `start`, as an ffmpeg expression in t."""
    f = f"clip((t-{start:.3f})/{MOVE},0,1)"
    return f"({f}*{f}*(3-2*{f}))"


def main():
    a0, a1 = live_span(OUT / "1a.mov")
    b0, b1 = live_span(OUT / "1b.mov")
    c0, c1 = live_span(OUT / "1c.mov")
    length = B_OFFSET + (b1 - b0)
    print(f"1a {a1 - a0:.1f} s, 1b {b1 - b0:.1f} s from {B_OFFSET:.1f} s, total {length:.1f} s")
    d = f"({W}-{W // 2}*{ease(SLIDE_IN)}-{W // 2}*{ease(COLLAPSE)}+{W // 2}*{ease(SPLIT_AGAIN)})"
    # Each panel shows its source centred on the middle of the panel: left [0, D], right [D, W].
    # Left: 1a shifted so its centre sits at D/2. Right: 1b from its column D/2 on, placed at D
    # (padded on the right so the per-frame crop never runs off the picture).
    graph = ";".join([
        f"color=black:s={W}x{H}:r=60:d={length:.3f}[bg]",
        f"[0:v]setpts=PTS-STARTPTS,fps=60,format=yuv420p[a]",
        f"[1:v]setpts=PTS-STARTPTS+{B_OFFSET}/TB,fps=60,format=yuv420p,pad={2 * W}:{H},"
        f"crop={W}:{H}:x='{d}/2':y=0[b]",
        f"[2:v]setpts=PTS-STARTPTS+{C_OFFSET:.4f}/TB,fps=60,format=yuv420p[c]",
        f"[bg][a]overlay=x='{d}/2-{W}/2':y=0:eof_action=pass[withaa]",
        f"[withaa][c]overlay=x='{d}/2-{W}/2':y=0:eof_action=pass:enable='gte(t,{C_OFFSET:.4f})'[witha]",
        f"[witha][b]overlay=x='{d}':y=0:eof_action=pass[split]",
        # A thin dark line on the divider while both panels show. An overlay, because drawbox
        # works out its position once, not every frame.
        f"color=black@0.8:s=4x{H}:r=60:d={length:.3f},format=yuva420p[line]",
        f"[split][line]overlay=x='{d}-2':y=0:"
        f"enable='between(t,{SLIDE_IN},{COLLAPSE + MOVE})+gte(t,{SPLIT_AGAIN})'[v]",
        f"[0:a]asetpts=PTS-STARTPTS[aa]",
        f"[1:a]asetpts=PTS-STARTPTS,adelay={int(B_OFFSET * 1000)}:all=1[ba]",
        f"[2:a]asetpts=PTS-STARTPTS,adelay={int(C_OFFSET * 1000)}:all=1[ca]",
        f"[aa][ba][ca]amix=inputs=3:duration=longest:normalize=0[au]",
    ])
    out = OUT / "opening.mp4"
    subprocess.run(["ffmpeg", "-v", "error", "-y",
                    "-ss", f"{a0:.3f}", "-to", f"{a1 - 1 / 60:.3f}", "-i", str(OUT / "1a.mov"),
                    "-ss", f"{b0:.3f}", "-to", f"{b1 - 1 / 60:.3f}", "-i", str(OUT / "1b.mov"),
                    "-ss", f"{c0:.3f}", "-to", f"{c1 - 1 / 60:.3f}", "-i", str(OUT / "1c.mov"),
                    "-filter_complex", graph, "-map", "[v]", "-map", "[au]", "-t", f"{length:.3f}",
                    "-c:v", "libx264", "-crf", "18", "-preset", "medium", "-pix_fmt", "yuv420p",
                    "-c:a", "aac", "-b:a", "160k", "-movflags", "+faststart", str(out)], check=True)
    print(out)


if __name__ == "__main__":
    sys.exit(main())
