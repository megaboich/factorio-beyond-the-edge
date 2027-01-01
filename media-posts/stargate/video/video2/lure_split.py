#!/usr/bin/env python3
"""Joins the biter lure takes 7 (Nauvis) and 7b (Aquilo) into lure-split.mp4 at 1440p (README.md).

A divider at x = D(t) splits the frame, as in ../video1/split.py: Nauvis on the left, Aquilo on the right, each
panel centred on its own picture. The takes are in v7-final/, or in the folder given as the argument. Aquilo slides in to 40% just before the burst, and to the full frame as
the biters come through. All times are game ticks. The picture appears at the director's `start` event,
found as the end of the recording's black frames, and the wall-clock times in the log place later ticks.
"""
import pathlib
import re
import subprocess
import sys

FFMPEG = "/opt/homebrew/opt/ffmpeg-full/bin/ffmpeg"
OUT = pathlib.Path(__file__).resolve().parent / "../../../video-demo-output/stargate" / (sys.argv[1] if len(sys.argv) > 1 else "v7-final")
W, H = 2560, 1440
FIRST, LAST = -108, 1600
SYNC = 487                   # both gates burst on this tick, so the takes are lined up here
SLIDE_IN = (418, 480)        # from tick, to tick
SLIDE_FULL = (950, 1015)
SHARE = 0.40                 # Aquilo's share of the width in between


def clock(take):
    """Returns a function from game tick to seconds in the take's recording."""
    log = (OUT / f"{take}.log").read_text()
    marks = sorted({(int(m[2]), float(m[1])) for m in
                    re.finditer(r"^\s*([\d.]+) .*DIRECTOR (?:event \w+|state) (-?\d+)", log, re.M)})
    marks = [m for m in marks if m[0] >= -110]
    probe = subprocess.run([FFMPEG, "-hide_banner", "-i", OUT / f"{take}.mov", "-t", "12", "-vf",
                            "blackdetect=d=0.3:pix_th=0.05", "-an", "-f", "null", "-"], capture_output=True, text=True).stderr
    shift = float(re.search(r"black_end:([\d.]+)", probe)[1]) - marks[0][1]

    def at(tick):
        for (n0, t0), (n1, t1) in zip(marks, marks[1:]):
            if n0 <= tick <= n1:
                return t0 + (t1 - t0) * (tick - n0) / (n1 - n0) + shift
        sys.exit(f"tick {tick} is outside take {take}")
    return at


nauvis, aquilo = clock("7"), clock("7b")
start = nauvis(FIRST)
offset = aquilo(SYNC) - nauvis(SYNC)     # Aquilo's recording time minus Nauvis's
length = aquilo(LAST) - offset - start
print(f"length {length:.2f} s; the takes drift apart by {(aquilo(1000) - offset - nauvis(1000)) * 1000:.0f} ms by the last slide")


def ease(move):
    """Smoothstep from 0 to 1 over the move, as an ffmpeg expression in t."""
    a, b = (nauvis(tick) - start for tick in move)
    print(f"slide {a:.2f} to {b:.2f} s")
    f = f"clip((t-{a:.3f})/{b - a:.3f},0,1)"
    return f"({f}*{f}*(3-2*{f}))"


into, full = ease(SLIDE_IN), ease(SLIDE_FULL)
divider = f"({W}-{W * SHARE:.0f}*{into}-{W * (1 - SHARE):.0f}*{full})"
nauvis_end = nauvis(SLIDE_FULL[1]) + 0.2 - start
# The crop removes the game window's rounded corners.
fit = f"setpts=PTS-STARTPTS,fps=60,crop=1888:1062,scale={W}:{H}:flags=lanczos,setsar=1,format=yuv420p"
graph = ";".join([
    f"color=black:s={W}x{H}:r=60:d={length:.3f}[bg]",
    f"[0:v]{fit}[n]",
    f"[1:v]{fit},pad={2 * W}:{H},crop={W}:{H}:x='{divider}/2':y=0[a]",
    f"[bg][n]overlay=x='{divider}/2-{W // 2}':y=0:eof_action=pass[left]",
    f"[left][a]overlay=x='{divider}':y=0:eof_action=pass[split]",
    f"color=black@0.8:s=6x{H}:r=60:d={length:.3f},format=yuva420p[line]",
    f"[split][line]overlay=x='{divider}-3':y=0[v]",
    # Aquilo is heard at half volume beside Nauvis, then alone.
    f"[0:a]asetpts=PTS-STARTPTS,aresample=48000,volume='1-{full}':eval=frame,apad[na]",
    f"[1:a]asetpts=PTS-STARTPTS,aresample=48000,volume='0.5*{into}+0.5*{full}':eval=frame,apad[aa]",
    f"[na][aa]amix=inputs=2:duration=longest:normalize=0,afade=in:d=0.1,afade=out:st={length - 0.3:.3f}:d=0.3[au]",
])
subprocess.run([FFMPEG, "-v", "error", "-y",
                "-ss", f"{start:.4f}", "-t", f"{nauvis_end:.4f}", "-i", OUT / "7.mov",
                "-ss", f"{start + offset:.4f}", "-t", f"{length:.4f}", "-i", OUT / "7b.mov",
                "-filter_complex", graph, "-map", "[v]", "-map", "[au]", "-t", f"{length:.3f}",
                "-c:v", "libx264", "-crf", "15", "-preset", "medium", "-c:a", "aac", "-b:a", "320k",
                "-movflags", "+faststart", OUT / "lure-split.mp4"], check=True)
