#!/usr/bin/env python3
"""Joins recorded clips into one preview.

Each recording is black outside its clip (director/control.lua), so each clip is the part between
the first and the second black stretch. Clips are joined with hard cuts, in EDIT order.

    ./cut.py            writes video-demo-output/stargate/preview.mp4
"""
import re
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
OUT = HERE.parent.parent / "video-demo-output" / "stargate"

EDIT = ["1a", "1b"]


def live_span(path):
    log = subprocess.run(["ffmpeg", "-i", str(path), "-vf", "blackdetect=d=0.2:pix_th=0.05", "-an",
                          "-f", "null", "-"], capture_output=True, text=True).stderr
    ends = [float(x) for x in re.findall(r"black_end:([0-9.]+)", log)]
    starts = [float(x) for x in re.findall(r"black_start:([0-9.]+)", log)]
    a = ends[0]
    b = next(s for s in starts if s > a)
    return a, b


def main():
    inputs, parts = [], []
    for i, clip in enumerate(EDIT):
        path = OUT / f"{clip}.mov"
        a, b = live_span(path)
        print(f"{clip}: {a:.3f} to {b:.3f} ({b - a:.1f} s)")
        inputs += ["-ss", f"{a:.3f}", "-to", f"{b - 1 / 60:.3f}", "-i", str(path)]
        parts.append(f"[{i}:v]setpts=PTS-STARTPTS[v{i}];[{i}:a]asetpts=PTS-STARTPTS[a{i}]")
    joined = "".join(f"[v{i}][a{i}]" for i in range(len(EDIT)))
    graph = ";".join(parts) + f";{joined}concat=n={len(EDIT)}:v=1:a=1[v][a]"
    out = OUT / "preview.mp4"
    subprocess.run(["ffmpeg", "-v", "error", "-y", *inputs, "-filter_complex", graph, "-map", "[v]",
                    "-map", "[a]", "-c:v", "libx264", "-crf", "18", "-preset", "medium", "-pix_fmt",
                    "yuv420p", "-c:a", "aac", "-b:a", "160k", "-movflags", "+faststart", str(out)],
                   check=True)
    print(out)


if __name__ == "__main__":
    sys.exit(main())
