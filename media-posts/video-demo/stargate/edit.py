#!/usr/bin/env python3
"""Builds the stage 1 intermediate: the clips in edit.txt joined frame-exactly into one video.

Each line of edit.txt renders to its own file in stage1/segments/, named by a hash of the line, so a
changed line re-renders only its own segment; segments render in parallel. The segments are then
joined without re-encoding. Output: H.264 from the Mac's hardware encoder at 80 Mb/s, 1920x1080 at
59.94 fps (the recordings' rate), PCM audio, so the final render (captions, overlays, and the 1440p
upscale) starts from an almost lossless master.

    ./edit.py      writes video-demo-output/stargate/stage1/journey.mov and prints the time map
"""
import hashlib
import subprocess
from concurrent.futures import ThreadPoolExecutor
from fractions import Fraction
from pathlib import Path

HERE = Path(__file__).resolve().parent
OUT = HERE.parent.parent / "video-demo-output" / "stargate"
STAGE = OUT / "stage1"
RATE = Fraction(60000, 1001)
FIT = 3  # seconds a `fit3` stretch plays for
J = 0.5  # seconds of the next clip's sound heard over the black of a dip (J-cut)
RISE = 1.5  # seconds that sound takes to rise to full volume
VIDEO = ["-c:v", "h264_videotoolbox", "-b:v", "80M", "-profile:v", "high", "-c:a", "pcm_s16le"]
AUDIO = "aresample=48000,aformat=sample_fmts=s16:channel_layouts=stereo"


def probe(path, entry, stream=None):
    sel = ["-select_streams", stream] if stream else []
    return subprocess.run(["ffprobe", "-v", "error", *sel, "-show_entries", entry, "-of", "csv=p=0", str(path)],
                          capture_output=True, text=True, check=True).stdout.strip()


def read_edit():
    segments = []
    for line in (HERE / "edit.txt").read_text().splitlines():
        if not line.strip() or line.startswith("#"):
            continue
        name, start, end, speed, *note = line.split()
        path = OUT / name
        end = float(probe(path, "format=duration")) if end == "end" else float(end)
        # `in` is the first frame kept and `out` the first frame dropped, both as measured timestamps.
        # Screen recordings have a variable frame rate, so times are not rounded to a frame grid: that
        # would move a cut past the measured frame. The 2 ms margin keeps a frame exactly at `in`.
        t0, t1 = max(0.0, float(start) - 0.002), end - 0.002
        if speed == "ramp":
            # Eases up to 1.5x and back down over a second at each step.
            if t1 - t0 >= 4.5:
                steps = [(t0, t0 + 1, "1.1"), (t0 + 1, t0 + 2, "1.3"), (t0 + 2, t1 - 2, "1.5"),
                         (t1 - 2, t1 - 1, "1.3"), (t1 - 1, t1, "1.1")]
            else:
                steps = [(t0, t1, "1")]
            for a, b, x in steps:
                key = hashlib.sha1(f"{name} {a:.6f} {b:.6f} {x} {VIDEO}".encode()).hexdigest()[:12]
                segments.append({"path": path, "t0": a, "t1": b, "speed": x, "note": " ".join(note),
                                 "file": STAGE / "segments" / f"{key}.mov"})
            continue
        key = hashlib.sha1(f"{name} {float(t0):.6f} {float(t1):.6f} {speed} {VIDEO}".encode()).hexdigest()[:12]
        segments.append({"path": path, "t0": t0, "t1": t1, "speed": speed, "note": " ".join(note),
                         "file": STAGE / "segments" / f"{key}.mov"})
    return segments


def render(s):
    if s["file"].exists():
        return
    t0, t1, length = s["t0"], s["t1"], s["t1"] - s["t0"]
    fps = f"fps={RATE.numerator}/{RATE.denominator},format=nv12"
    src = str(s["path"])
    if s["speed"] == "fit3":
        # Picture squeezed into FIT s; sound: the stretch's own first 2 s fading out, and its last
        # 2 s fading in 1 s later, so the two overlap for 1 s.
        inputs = ["-ss", f"{t0:.6f}", "-t", f"{length:.6f}", "-i", src, "-ss", f"{t1 - 2:.6f}", "-t", "2", "-i", src]
        graph = (f"[0:v]setpts=(PTS-STARTPTS)*{FIT / length:.6f},{fps}[v];"
                 f"[0:a]atrim=end=2,asetpts=PTS-STARTPTS,{AUDIO},afade=t=out:st=0:d=2[h];"
                 f"[1:a]asetpts=PTS-STARTPTS,{AUDIO},afade=t=in:st=0:d=2,adelay=1000:all=1[t];"
                 f"[h][t]amix=inputs=2:normalize=0:duration=longest,atrim=end={FIT}[a]")
    elif s["speed"].startswith("black"):
        # A dip to black: `black1` is 1 s of black picture. Its sound is the next clip's first
        # (out - in) seconds, placed at the end and rising (J-cut), so the new place is heard first.
        black = float(s["speed"][5:])
        inputs = ["-f", "lavfi", "-i", f"color=black:s=1920x1080:r={RATE.numerator}/{RATE.denominator}:d={black}",
                  "-ss", f"{t0:.6f}", "-t", f"{length:.6f}", "-i", src]
        delay = int(round((black - length) * 1000))
        graph = (f"[0:v]format=nv12[v];"
                 f"[1:a]asetpts=PTS-STARTPTS,{AUDIO},volume='t/{RISE}':eval=frame,"
                 f"adelay={delay}:all=1,apad,atrim=end={black}[a]")
    else:
        # Effects after the speed, each "+<name><seconds>":
        #   fade2  picture fades in from black over 2 s, the sound over 1 s longer (the start)
        #   out1   picture fades out to black over the last 1 s, the sound over the last 1.5 s
        #   in1    picture fades in from black over 1 s; the sound keeps rising from the J-cut
        speed, *effects = s["speed"].split("+")
        x = float(speed)
        inputs = ["-ss", f"{t0:.6f}", "-t", f"{length:.6f}", "-i", src]
        v, a = "", f",atempo={x}" if x != 1 else ""
        out_len = length / x
        for e in effects:
            d = float(e[-1]) if e[-1].isdigit() else 1.0
            if e.startswith("fade"):
                v += f",fade=t=in:st=0:d={d}"
                a += f",afade=t=in:st=0:d={d + 1}"
            elif e.startswith("out"):
                v += f",fade=t=out:st={out_len - d:.6f}:d={d}"
                a += f",afade=t=out:st={out_len - d * 1.5:.6f}:d={d * 1.5}"
            elif e.startswith("in"):
                v += f",fade=t=in:st=0:d={d}"
                a += f",volume='min(1,(t+{J})/{RISE})':eval=frame"
        graph = (f"[0:v]setpts=(PTS-STARTPTS)/{x},{fps}{v}[v];"
                 f"[0:a]asetpts=PTS-STARTPTS,{AUDIO}{a}[a]")
    s["file"].parent.mkdir(parents=True, exist_ok=True)
    tmp = s["file"].with_suffix(".tmp.mov")
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", *inputs, "-filter_complex", graph, "-map", "[v]",
                    "-map", "[a]", *VIDEO, str(tmp)], check=True)
    tmp.rename(s["file"])


def main():
    segments = read_edit()
    with ThreadPoolExecutor(max_workers=4) as pool:
        list(pool.map(render, segments))
    listing = STAGE / "segments.txt"
    listing.write_text("".join(f"file '{s['file']}'\n" for s in segments))
    out = STAGE / "journey.mov"
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-f", "concat", "-safe", "0", "-i", str(listing),
                    "-c", "copy", str(out)], check=True)

    print("| Output (s) | Source | Source (s) | Speed | Part |")
    print("| --- | --- | --- | --- | --- |")
    at = 0.0
    for s in segments:
        length = float(probe(s["file"], "format=duration"))  # the rendered segment
        print(f"| {at:.3f} to {at + length:.3f} | `{s['path'].relative_to(OUT)}` | {s['t0']:.3f} to {s['t1']:.3f} | "
              f"{s['speed']} | {s['note']} |")
        at += length
    print(f"Total {at:.3f} s, {out}")


if __name__ == "__main__":
    main()
