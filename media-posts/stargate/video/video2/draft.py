#!/usr/bin/env python3
"""Checks the trailer's overlays and builds a rough draft of it, to judge the story and the pace before filming.

    ./draft.py --check      prints the time map and checks the overlays against the reading rules
    ./draft.py              also writes video-demo-output/stargate/trailer-draft/draft.mp4
    ./draft.py --music automation     tries another track of the game, as draft-automation.mp4
    ./draft.py --final      writes trailer-1440p.mp4, the version to publish. It is slow.
    ./draft.py --part 2     only the second story, as part-2.mp4. Black shots and bridges separate the parts.

Each shot is rendered with its texts to a file of its own, which stays until something it is made from changes. An edit
renders only the shots it touches, and the files are joined without encoding them again. The draft is for judging, not for
publishing: 1080p, from the Mac's hardware encoder.

A `take` shot is cut from the recording of its timeline by `live.py take` (video-demo-output/live/<timeline>.mov).
Without one, it is made of screenshots, 10 a second, in trailer-draft/frames/ (<timeline>-<tick>.jpg), and has no sound.
A `todo` shot is a text card. The text is drawn by ../video1/stage2.py, so it looks as in the published video.
Needs Pillow, as stage2.py does.
"""
import hashlib
import json
import os
import re
import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor
from functools import lru_cache
from pathlib import Path

HERE = Path(__file__).resolve().parent
VIDEO1 = HERE.parent / "video1"
OUT = HERE.parents[2] / "video-demo-output" / "stargate" / "trailer-draft"
FF = "/opt/homebrew/opt/ffmpeg-full/bin/ffmpeg"
LIVE = OUT.parents[1] / "live"
FPS = 60
STEP = 6  # ticks between two screenshots
READ = {"caption", "research"}  # one at a time
SECOND = {"split", "dissolve"}  # made from another recording, below the texts
BREAKS = {"black", "bridge"}
DATA = Path(os.environ.get("FACTORIO_DATA", "/Applications/factorio.app/Contents/data"))
FINAL = "--final" in sys.argv
# The recordings are 1080p. The final version enlarges them, because YouTube keeps more detail of a 1440p video, and draws
# the texts at that size. All positions are in 1080p pixels: px() converts them.
SCALE = 4 / 3 if FINAL else 1
WIDTH, HEIGHT = round(1920 * SCALE), round(1080 * SCALE)
FIT = f"scale={WIDTH}:{HEIGHT}" + (":flags=lanczos" if FINAL else "")
# The same settings for every shot, and no B-frames, so that the files can be joined as they are.
ENCODER = ["-c:v", "libx264", "-preset", "slow", "-crf", "15", "-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709",
           "-color_range", "tv"] if FINAL else ["-c:v", "h264_videotoolbox", "-b:v", "16M"]
TAKE_GAIN = 6  # dB: the recordings of the live director are quieter than the music
RATE, LINE, SHORTEST = 15, 40, 2.0  # characters a second at most (12 is comfortable), characters a line, seconds


def px(length):
    return round(length * SCALE)


def rows(name, columns):
    for line in (HERE / name).read_text().splitlines():
        if line.strip() and not line.startswith("#"):
            yield (line.split(None, columns - 1) + [""] * columns)[:columns]


def read_shots():
    shots, at = [], 0.0
    for name, length, source, note in rows("shots.txt", 4):
        shot = {"name": name, "start": round(at, 3), "source": source, "note": note.strip()}
        shot["length"] = seconds(shot, length)
        shots.append(shot)
        at += shot["length"]
    return shots


def seconds(shot, when):
    """A time within a shot: seconds, or @ and a tick of the timeline the shot is taken from."""
    if not when.startswith("@"):
        return float(when)
    take, _, first = shot["source"].removeprefix("take:").partition("@")
    a, b = recorded(take, int(first)), recorded(take, int(when[1:]))
    return round(b[1] - a[1], 3) if a and b else (int(when[1:]) - int(first)) / 60


def read_overlays(shots):
    starts = {s["name"]: s for s in shots}
    items = []
    for start, end, kind, place, text in rows("overlays.txt", 5):
        (a, da), (b, db) = (re.fullmatch(r"(\w+?)\+?(@?[\d.]+)", t).groups() for t in (start, end))
        items.append({"shot": a, "last": b, "start": round(starts[a]["start"] + seconds(starts[a], da), 3),
                      "end": round(starts[b]["start"] + seconds(starts[b], db), 3), "kind": kind, "place": place, "text": text.strip()})
        if kind == "schedule":
            # Use the same recording marks as the picture. The game ran a little below 60 ticks a second.
            gate, lit = text.split("|")
            slots, first, last = SCHEDULES[gate][1], int(da[1:]), int(db[1:])
            if int(lit) not in {n for n, _, _ in slots}:
                raise ValueError(f"The gate does not open at that tick: {text}")
            ticks = [first, *(n for n, _, _ in slots if first < n < last), last]
            items[-1]["marks"] = [(seconds(starts[a], f"@{n}"), slot_x(gate, n)) for n in ticks]
    return items


def check(shots, items):
    ends = {s["name"]: s["start"] + s["length"] for s in shots}
    problems, before = [], None
    for i in items:
        if i["last"] != i["shot"] or i["end"] > ends[i["shot"]] + 1e-6:
            problems.append(f"crosses a cut: {i['text']}")
        if i["kind"] not in READ:
            continue
        lines = [part.strip() for part in re.split(r"//|\|", i["text"])]
        length, held = sum(map(len, lines)), i["end"] - i["start"]
        if max(map(len, lines)) > LINE:
            problems.append(f"longer than {LINE} characters: {i['text']}")
        if held < SHORTEST - 1e-6 or length / held > RATE + 0.05:
            problems.append(f"{length} characters in {held:.1f} s: {i['text']}")
        if before and i["start"] < before["end"]:
            problems.append(f"overlaps the caption before it: {i['text']}")
        before = i
    return problems


def clock(t):
    return f"{int(t // 60)}:{t % 60:04.1f}"


def ffmpeg(*args):
    subprocess.run([FF, "-v", "error", "-y", *map(str, args)], check=True)


def todo_card(shot, path):
    from PIL import Image, ImageDraw
    import stage2
    img = Image.new("RGB", (1920, 1080), (34, 38, 44))
    d = ImageDraw.Draw(img)
    d.text((960, 300), "TO BUILD", font=stage2.font("Bold", 30), fill=stage2.ORANGE, anchor="mm")
    words, lines = shot["note"].split(), [""]
    for word in words:
        if len(lines[-1]) + len(word) > 52:
            lines.append("")
        lines[-1] = f"{lines[-1]} {word}".strip()
    for n, line in enumerate(lines):
        d.text((960, 370 + 62 * n), line, font=stage2.font("SemiBold", 44), fill=(225, 225, 225), anchor="mm")
    img.save(path)


@lru_cache
def recording(take):
    """The recording of a timeline, its marks, and the second its picture appears, or None."""
    movie, marks = LIVE / f"{take}.mov", LIVE / f"{take}.marks.json"
    if not movie.exists() or not marks.exists():
        return None
    found = OUT / f"{take}-start.json"
    age = movie.stat().st_mtime
    if found.exists() and json.loads(found.read_text())["made"] == age:
        return movie, json.loads(marks.read_text()), json.loads(found.read_text())["start"]
    # The recording starts first, and the picture appears at the mark `start`.
    log = subprocess.run([FF, "-hide_banner", "-t", "30", "-i", movie, "-an", "-vf", "blackdetect=d=0.3:pix_th=0.05",
                          "-f", "null", "-"], capture_output=True, text=True).stderr
    black = re.search(r"black_end:([\d.]+)", log)
    if not black:
        sys.exit(f"no black before the start of {movie}")
    found.write_text(json.dumps({"made": age, "start": float(black[1])}))
    return movie, json.loads(marks.read_text()), float(black[1])


def recorded(take, tick):
    """The recording of a timeline and the second a tick is at, or None."""
    found = recording(take)
    if not found:
        return None
    movie, marks, zero = found
    # The speed of the game changes, so the marks on both sides of the tick place it.
    a = max((m for m in marks if m["n"] <= tick), key=lambda m: m["n"])
    b = min((m for m in marks if m["n"] > tick), key=lambda m: m["n"], default=None)
    pace = (b["seconds"] - a["seconds"]) / (b["n"] - a["n"]) if b else 1 / 60
    return movie, round(zero + a["seconds"] + (tick - a["n"]) * pace, 3)


def footage(shot):
    """The movie a shot is cut from and the second it starts at, or None."""
    kind, _, where = shot["source"].partition(":")
    name, _, at = where.partition("@")
    if kind == "clip":
        return OUT / name, float(at)
    return recorded(name, int(at)) if kind == "take" else None


def pictures(shot):
    """The screenshots of a `take` shot that has no recording."""
    take, _, tick = shot["source"].removeprefix("take:").partition("@")
    first, last = int(tick), int(tick) + shot["length"] * 60
    have = {int(p.stem.rpartition("-")[2]): p for p in (OUT / "frames").glob(f"{take}-[0-9]*.jpg")}
    found = [have[t] for t in sorted(have) if first <= t < last]
    if not found:
        sys.exit(f"no recording and no screenshots for {shot['name']} from tick {tick}")
    return found


def last_frame(shot, path):
    if shot["footage"]:
        movie, at = shot["footage"]
        ffmpeg("-ss", f"{at + shot['length'] - 0.05:.3f}", "-i", movie, "-frames:v", "1", "-update", "1", path)
        return path
    return pictures(shot)[-1]


def render(n, shot, before, after, items, out):
    """Renders one shot with its texts. The overlays' times count from the start of the shot."""
    kind, length = shot["source"].partition(":")[0], shot["length"]
    still = out.with_suffix(".png")
    if kind == "bridge":
        # Hold the last frame, then dissolve to the next story, if there is one yet. The next picture must already move
        # as it fades in: a still one that starts to move after the dissolve looks like a stutter.
        # Only the last 0.8 s before the yard are clear of the recording's black lead-in.
        still = last_frame(before, still)
        source = ["-loop", "1", "-framerate", FPS, "-t", length, "-i", still]
        if after:
            movie, at = after["footage"]
            begins = recording(after["source"].removeprefix("take:").partition("@")[0])[2]
            lead = 3.6 if at - 3.7 > begins else 0.8
            source += ["-ss", f"{at - lead:.3f}", "-i", movie]
    elif shot["footage"]:
        movie, at = shot["footage"]
        source = ["-ss", f"{at:.3f}", "-i", movie]
    elif kind == "take":
        listing = out.with_suffix(".txt")
        listing.write_text("".join(f"file '{p}'\nduration {STEP / 60}\n" for p in pictures(shot)))
        source = ["-f", "concat", "-safe", "0", "-i", listing]
    elif kind == "black":
        source = ["-f", "lavfi", "-i", f"color=black:s={WIDTH}x{HEIGHT}:r={FPS}:d={length}"]
    else:
        if kind == "freeze":
            still = last_frame(before, still)
        else:
            todo_card(shot, still)
        source = ["-loop", "1", "-framerate", FPS, "-t", length, "-i", still]
    args = list(source)
    graph = [f"[0:v]setpts=PTS-STARTPTS,{FIT},fps={FPS},setsar=1,tpad=stop_mode=clone:stop_duration={length}[b0]"]
    inputs = 1
    if kind == "bridge":
        inputs = 2 if after else 1
        base = f"{FIT},fps={FPS},setsar=1,format=yuv444p,settb=AVTB,setpts=PTS-STARTPTS"
        dark = 2 if before["source"].startswith("take:") else 0.8
        shade = f"color=c=black@0.7:s={WIDTH}x{HEIGHT}:r={FPS}:d={length},format=yuva420p,fade=in:d={dark}:alpha=1"
        graph = [f"[0:v]{base}[places]", f"{shade}[shade]"]
        if after:
            # Not xfade: after a long still picture, it froze the second one too.
            graph = [f"[0:v]{base}[first]", f"[1:v]{base},format=yuva444p,fade=in:d={min(2.5, lead)}:alpha=1,"
                     f"setpts=PTS+{length - lead}/TB[second]", "[first][second]overlay=eof_action=pass:format=yuv444[places]",
                     f"{shade},fade=out:st={length - 1}:d=1:alpha=1[shade]"]
        graph.append("[places][shade]overlay[b0]")
        import tree
        items = [layer for i in items for layer in (tree.layers(i) if i["kind"] == "tree" else [i])]
    for item in (i for i in items if i["kind"] in SECOND):
        args += split(item, length, inputs, graph) if item["kind"] == "split" else dissolve(item, inputs, graph)
        inputs += 1
    items = [x for i in items if i["kind"] not in SECOND for x in ([i, {**i, "kind": "now"}] if i["kind"] == "schedule" else [i])]
    for k, item in enumerate(items):
        path, x, y = drawn(item, f"{n:02d}{k:02d}")
        held = item["end"] - item["start"]
        # An overlay switches without a fade where the next one of its kind takes its place, and at a cut.
        same = [i for i in items if (i["kind"], i["place"]) == (item["kind"], item["place"])]
        fade_in = 0.001 if item["start"] < 0.01 or any(i["end"] == item["start"] for i in same) else 0.3
        fade_out = 0.001 if item["end"] > length - 0.01 or any(i["start"] == item["end"] for i in same) else 0.3
        # A progress bar gets wider from its left end.
        grow = f",scale=w='max(2,iw*min(1,(t-{item['start']})/{item['grow']}))':h=ih:eval=frame" if "grow" in item else ""
        args += ["-loop", "1", "-framerate", FPS, "-t", f"{held:.3f}", "-i", path]
        graph.append(f"[{k + inputs}:v]format=rgba,fade=t=in:st=0:d={fade_in}:alpha=1,fade=t=out:st={held - fade_out:.3f}:d={fade_out}:"
                     f"alpha=1,setpts=PTS-STARTPTS+{item['start']}/TB{grow}[o{k}]")
        graph.append(f"[b{k}][o{k}]overlay=x='{x}':y='{y}':eval=frame:eof_action=pass:"
                     f"enable='between(t,{item['start']},{item['end']})'[b{k + 1}]")
    end = f"fade=t=out:st={length - 0.8:.3f}:d=0.8," if shot["last"] else ""
    graph.append(f"[b{len(items)}]{end}format=yuv420p[v]")
    ffmpeg(*args, "-filter_complex", ";".join(graph), "-map", "[v]", "-an", "-frames:v", round(length * FPS), *ENCODER,
           "-bf", "0", "-g", FPS, "-video_track_timescale", 60000, out)


def split(item, length, n, graph):
    """Another recording of the same ticks slides in from the left within a second. It slides out in its last second, or stays until the cut.

    The place is its width, and the x of the center to show in its picture and in the shot's."""
    width, left, right = (px(int(v)) for v in item["place"].split(","))
    take, _, tick = item["text"].partition("@")
    movie, at = recorded(take, int(tick))
    f = f"clip(t-{item['start']},0,1)"
    if item["end"] < length - 0.01:
        f += f"*clip({item['end']}-t,0,1)"
    edge = f"{width}*(({f})*({f})*(3-2*{f}))"
    shift = width + (WIDTH - width) / 2 - right
    graph[-1] = graph[-1].replace("[b0]", "[whole]")
    graph += [f"color=black:s={WIDTH}x{HEIGHT}:r={FPS}:d={length}[under]",
              f"[under][whole]overlay=x='{edge}*{shift / width:.4f}':y=0:eval=frame[moved]",
              f"[{n}:v]setpts=PTS-STARTPTS,{FIT},fps={FPS},setsar=1,crop={width}:{HEIGHT}:{left - width // 2}:0,"
              f"drawbox=x={width - px(6)}:y=0:w={px(6)}:h={HEIGHT}:color=black:t=fill,setpts=PTS+{item['start']}/TB[side]",
              f"[moved][side]overlay=x='{edge}-{width}':y=0:eval=frame:eof_action=repeat:enable='between(t,{item['start']},{item['end']})'[b0]"]
    return ["-ss", f"{at:.3f}", "-t", f"{item['end'] - item['start']:.3f}", "-i", movie]


def dissolve(item, n, graph):
    """The recording that the last shot was cut from goes on for a moment, and fades out over this shot."""
    take, _, tick = item["text"].partition("@")
    movie, at = recorded(take, int(tick))
    held = item["end"] - item["start"]
    graph[-1] = graph[-1].replace("[b0]", "[whole]")
    graph += [f"[{n}:v]setpts=PTS-STARTPTS,{FIT},fps={FPS},setsar=1,format=yuva420p,fade=t=out:st=0:d={held}:alpha=1[last]",
              "[whole][last]overlay=eof_action=pass[b0]"]
    return ["-ss", f"{at:.3f}", "-t", f"{held:.3f}", "-i", movie]


def drawn(item, name):
    """The overlay's picture and its position, as ffmpeg expressions."""
    from PIL import Image, ImageDraw
    import stage2
    path = OUT / "overlays" / f"{name}-{item['kind']}.png"
    if item["kind"] == "tree":
        import tree
        img, x, y = tree.image(item["place"], item["text"])
        img.save(path)
        return path, str(x), str(y)
    if item["kind"] == "tag" and "," in item["place"]:
        stage2.tag(item["text"]).save(path)
        x, y = (px(int(v)) for v in item["place"].split(","))
        return path, str(x), str(y)
    if item["kind"] not in ("research", "ring", "name", "callout", "status", "schedule", "now"):
        return stage2.layout(item, int(name))
    if item["kind"] == "name":
        x, y, *right = item["place"].split(",")
        x, y, line = px(int(x)), px(int(y)), px(int(right[1]) - int(x)) if len(right) > 1 else 0
        size = 24
        # A long name gets smaller letters, so that it stays in the picture.
        while (w := round(stage2.write(None, (0, 0), item["text"], stage2.font("SemiBold", size), None)) + px(16)) > x - px(12) and right:
            size -= 1
        font = stage2.font("SemiBold", size)
        img = Image.new("RGBA", (w + line, px(30)), (0, 0, 0, 0))
        d = ImageDraw.Draw(img)
        d.rectangle((0, 0, w - 1, px(30) - 1), fill=(20, 20, 20, 215))
        if line:
            d.rectangle((w, px(13), w + line - 1, px(18) - 1), fill=stage2.ORANGE + (255,))
        stage2.write(img, (px(8), px(14)), item["text"], font, (255, 255, 255, 255), middle=True)
        img.save(path)
        return path, str(x - w if right else x), str(y - px(15))
    if item["kind"] == "callout":
        x, y, corner, level, end = (px(int(v)) for v in item["place"].split(","))
        m, top = px(30), min(y, level - px(50))
        img = Image.new("RGBA", (x - end + 2 * m, max(y, level) - top + 2 * m), (0, 0, 0, 0))
        d = ImageDraw.Draw(img)
        (x1, y1), (x2, y2), x3 = (x - end + m, y - top + m), (corner - end + m, level - top + m), m
        d.line((x1, y1, x2, y2, x3, y2), fill=stage2.ORANGE + (255,), width=px(3), joint="curve")
        d.ellipse((x1 - px(5), y1 - px(5), x1 + px(5), y1 + px(5)), fill=stage2.ORANGE + (255,))
        d.text((x3, y2 - px(10)), item["text"], font=stage2.font("SemiBold", 34), fill="white", anchor="ls")
        stage2.shadowed(img, 8, 200).save(path)
        return path, str(end - m), str(top - m)
    if item["kind"] == "status":
        status(item["text"]).save(path)
        return path, *(str(px(int(v))) for v in (item["place"].split(",") if "," in item["place"] else (1500, 36 + 92 * (int(item["place"]) - 1))))
    if item["kind"] == "schedule":
        schedule(item["text"]).save(path)
        return path, *(str(px(int(v))) for v in item["place"].split(","))
    if item["kind"] == "now":
        img = playhead()
        img.save(path)
        x, y = (px(int(v)) for v in item["place"].split(","))
        # Anchor the center of the line at the left edge of each interval as it opens.
        marks = [(t, x + px(at) - img.width // 2) for t, at in item["marks"]]
        pos = str(marks[-1][1])
        for (t0, x0), (t1, x1) in reversed(list(zip(marks, marks[1:]))):
            pos = f"if(lt(t,{t1}),{x0}+(t-{t0})*{(x1 - x0) / (t1 - t0)},{pos})"
        return path, pos, str(y + px(66))
    if item["kind"] == "ring":
        x, y, w, h = (px(int(v)) for v in item["place"].split(","))
        img = Image.new("RGBA", (w + px(60), h + px(60)), (0, 0, 0, 0))
        ImageDraw.Draw(img).rounded_rectangle((px(24), px(24), w + px(36), h + px(36)), radius=px(8), outline=stage2.ORANGE + (255,), width=px(5))
        stage2.shadowed(img, 8, 160).save(path)
        return path, str(x - px(30)), str(y - px(30))
    img = stage2.caption(f"Researched|{item['text']}")
    img.save(path)
    slide = f"{px(60)}*pow(max(0,1-(t-{item['start']})/0.5),2)"
    return path, f"{px(70)}-{slide}", str(HEIGHT - px(90) - img.height)


def status(text):
    """What a gate does now. The color of the dot is that of the first words."""
    from PIL import Image, ImageDraw
    import stage2
    gate, state = text.split("|")
    color = {"Open to": (90, 220, 90), "Open from": (80, 180, 255), "Opening": stage2.YELLOW, "Closed": (140, 140, 140)}
    img = Image.new("RGBA", (px(338), px(76)), (18, 18, 20, 205))
    d = ImageDraw.Draw(img)
    d.text((px(16), px(19)), gate.upper(), font=stage2.font("Bold", 20), fill=stage2.ORANGE, anchor="lm")
    d.ellipse((px(16), px(43), px(30), px(57)), fill=next(c for words, c in color.items() if state.startswith(words)))
    d.text((px(42), px(49)), state, font=stage2.font("SemiBold", 28), fill="white", anchor="lm")
    return img


# Fulgora Terminal and Nauvis Terminal in take.log: open (or steady when receiving) until closing.
# The circuit starts each opening 252 ticks earlier, while trains still have to wait.
# The width comes first. Half of the picture is 960 pixels.
SCHEDULES = {
    "Fulgora gate": (1080, [(1451, 2579, "From Aquilo"), (3851, 4979, "From Nauvis"), (5351, 6479, "To Aquilo"),
                            (7751, 8879, "To Nauvis")]),
    "Nauvis gate": (930, [(1451, 2579, "To Vulcanus"), (2951, 3479, "From Gleba"), (3851, 4979, "To Fulgora"),
                          (5351, 6479, "From Vulcanus"), (6851, 7379, "To Gleba"), (7751, 8879, "From Fulgora")]),
}
ROUND, SECONDS = 1139, 130  # tick at second zero of the clock, and the length of a round


def slot_x(gate, tick):
    # ffmpeg places overlays on even pixels in 4:2:0 video.
    return 20 + 2 * round((tick - ROUND) / 60 * (SCHEDULES[gate][0] - 40) / SECONDS / 2)


def schedule(text):
    """One gate, with the connection the picture is about in orange."""
    from PIL import Image, ImageDraw
    import stage2
    gate, tick = text.split("|")
    width, slots = SCHEDULES[gate]
    size = 25 if width > 1000 else 24
    img = Image.new("RGBA", (px(width), px(110)), (18, 18, 20, 208))
    d = ImageDraw.Draw(img)
    d.text((px(20), px(20)), gate.upper(), font=stage2.font("Bold", 20), fill=stage2.ORANGE, anchor="lm")
    d.line((px(20), px(86), px(width - 20), px(86)), fill=(110, 110, 110), width=px(2))
    for first, last, route in slots:
        left, right, lit = px(slot_x(gate, first)), px(slot_x(gate, last)), first == int(tick)
        d.rectangle((left, px(80), right - 1, px(92) - 1), fill=stage2.ORANGE if lit else (125, 132, 140))
        d.text(((left + right) / 2, px(51)), route, font=stage2.font("Bold" if lit else "SemiBold", size),
               fill="white" if lit else (197, 201, 205), anchor="mm")
    return img


def playhead():
    """The line that moves over the schedule and shows the time."""
    from PIL import Image, ImageDraw
    import stage2
    img = Image.new("RGBA", (px(24), px(36)), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rectangle((px(8), px(8), px(16) - 1, px(36) - 1), fill=(20, 20, 20, 200))
    d.polygon(((px(1), 0), (px(22), 0), (px(12), px(14))), fill=stage2.YELLOW + (255,), outline=(20, 20, 20, 200))
    d.rectangle((px(10), px(8), px(14) - 1, px(36) - 1), fill=stage2.YELLOW + (255,))
    return img


def key(*parts):
    """A name for a file that changes when anything it is made from changes."""
    code = [(HERE / "draft.py").read_text(), (VIDEO1 / "stage2.py").read_text()]
    return hashlib.sha1(json.dumps([*parts, *code], default=str).encode()).hexdigest()[:12]


def stamp(shot):
    """What the picture of a shot is made from."""
    files = [shot["footage"][0]] if shot["footage"] else pictures(shot) if shot["source"].startswith("take:") else []
    return [shot["source"], shot["length"], shot["footage"], [(p, p.stat().st_mtime) for p in files]]


def mix(shots, items, music, out):
    """The sound of all shots. At a cut, both sides overlap for a second. A split screen is heard at half volume."""
    def cut(a, b):
        return bool(a and b and a["footage"] and b["footage"])

    args, graph, names = [], [], []
    for n, shot in enumerate(shots):
        if not shot["footage"]:
            continue
        before, after = shots[n - 1] if n else None, shots[n + 1] if n + 1 < len(shots) else None
        # A shot after black is heard half a second before it is seen.
        early = 0.5 if cut(before, shot) or before and before["source"] in BREAKS else 0.0
        late = 0.5 if cut(shot, after) else 0.0
        fade = 1.0 if late else 1.5 if after and after["source"] in BREAKS else 0.05
        rise = 1.0 if cut(before, shot) else early or 0.05
        movie, at = shot["footage"]
        length = shot["length"] + early + late
        args += ["-ss", f"{at - early:.3f}", "-t", f"{length:.3f}", "-i", movie]
        gain = TAKE_GAIN if shot["source"].startswith("take:") else 0
        graph.append(f"[{len(names)}:a]aresample=48000,aformat=channel_layouts=stereo,volume={gain}dB,afade=t=in:d={rise}:curve=qsin,"
                     f"afade=t=out:st={length - fade:.3f}:d={fade}:curve=qsin,adelay={round((shot['start'] - early) * 1000)}:all=1[a{n}]")
        names.append(f"[a{n}]")
    for n, shot in enumerate(shots):
        if shot["source"] != "bridge":
            continue
        import tree
        # Crossfade the two places' ambience under the research sounds. The recording of the island
        # has no tail, so use a few quiet seconds from it again. After a take, the picture stands still
        # and the music plays on, so trains must not be heard: its sound ends, and the next one starts with the picture.
        before, after = shots[n - 1], shots[n + 1] if n + 1 < len(shots) else None
        first, a = before["footage"]
        a, start, length = a + before["length"], shot["start"], shot["length"]
        sounds = [(tree.CHIME, 0, start + t, 3.27, -10 - 3 * min(k, 1), 0.01, 0.2) for k, t in enumerate(tree.done(shot["tree"]))]
        quiet = before["source"].startswith("take:")
        if quiet:
            sounds.append((first, a - 1.5, start - 1.5, 3.5, TAKE_GAIN, 1.5, 2))
        else:
            sounds.append((first, a - 6, start - 1.5, 6, -4, 1.5, 2))
        if after:
            second, b = after["footage"]
            lead = min(1 if quiet else 7, b)  # A take can start less than 7 s before its first shot.
            sounds.append((second, b - lead, start + length - lead, lead, TAKE_GAIN, min(2.25, lead), 0.5))
        for file, at, when, duration, gain, rise, fall in sounds:
            k = len(names)
            args += ["-ss", at, "-t", duration, "-i", file]
            graph.append(f"[{k}:a]aresample=48000,aformat=channel_layouts=stereo,volume={gain}dB,afade=t=in:d={rise},"
                         f"afade=t=out:st={duration - fall}:d={fall},adelay={round(when * 1000)}:all=1[bridge{k}]")
            names.append(f"[bridge{k}]")
    total = shots[-1]["start"] + shots[-1]["length"]
    for item in (i for i in items if i["kind"] == "split"):
        take, _, tick = item["text"].partition("@")
        movie, at = recorded(take, int(tick))
        length = item["end"] - item["start"]
        args += ["-ss", f"{at:.3f}", "-t", f"{length:.3f}", "-i", movie]
        graph.append(f"[{len(names)}:a]aresample=48000,aformat=channel_layouts=stereo,volume={TAKE_GAIN - 6}dB,afade=t=in:d=1,"
                     f"afade=t=out:st={length - 0.5:.3f}:d=0.5,adelay={round(item['start'] * 1000)}:all=1[a{len(names)}]")
        names.append(f"[a{len(names)}]")
    for track in music:
        length = track["end"] - track["start"]
        args += ["-i", track["file"]]
        n, cuts, at = len(names), [], float(track["from"])
        for leave, enter in track["jumps"]:
            cuts.append((at, leave + 0.06))
            at = enter - 0.06
        cuts.append((at, at + length + 1))
        graph.append(f"[{n}:a]asplit={len(cuts)}" + "".join(f"[m{n}_{k}]" for k in range(len(cuts))))
        for k, (a, b) in enumerate(cuts):
            graph.append(f"[m{n}_{k}]atrim={a}:{b},asetpts=PTS-STARTPTS[c{n}_{k}]")
        joined = f"c{n}_0"
        for k in range(1, len(cuts)):
            graph.append(f"[{joined}][c{n}_{k}]acrossfade=d=0.12:c1=qsin:c2=qsin[j{n}_{k}]")
            joined = f"j{n}_{k}"
        # loudnorm also evens out the loud and quiet passages of the track.
        graph.append(f"[{joined}]atrim=0:{length:.3f},loudnorm=I={track['loudness']}:LRA=4:TP=-3,aresample=48000,aformat=channel_layouts=stereo,"
                     f"afade=t=in:d={track['rise']},afade=t=out:st={length - track['fall']:.3f}:d={track['fall']},adelay={round(track['start'] * 1000)}:all=1[a{len(names)}]")
        names.append(f"[a{len(names)}]")
    graph.append(f"{''.join(names)}amix=inputs={len(names)}:normalize=0:duration=longest,alimiter=limit=0.8:level=false,apad[a]")
    ffmpeg(*args, "-filter_complex", ";".join(graph), "-map", "[a]", "-t", f"{total:.3f}", "-c:a", "aac", "-b:a", "320k" if FINAL else "192k", out)


def read_music(shots, chosen=None):
    """The tracks under the shots that are built. `chosen` is another track to try, as in music.txt."""
    at, found = {s["name"]: s for s in shots}, []
    for first, last, file, loudness, rise, fall in rows("music.txt", 6):
        (first, begin), (last, end) = (re.fullmatch(r"(\w+?)(?:\+?(@?[\d.]+))?", x).groups() for x in (first, last))
        if first not in at:
            continue
        begin = seconds(at[first], begin) if begin else 0
        if last not in at:  # One story alone: the music is cut off where the story ends.
            last, end = shots[-1]["name"], None
        end = seconds(at[last], end) if end else at[last]["length"]
        name, _, second = (chosen or file).partition("@")
        second, *jumps = second.split(",")
        path = next(iter(sorted(DATA.glob(f"*/sound/ambient/**/{name}.ogg"))), None)
        if not path:
            sys.exit(f"no track {name} in {DATA}: set FACTORIO_DATA")
        found.append({"start": at[first]["start"] + begin, "end": at[last]["start"] + end, "file": path,
                      "from": second or "0", "loudness": loudness, "rise": float(rise), "fall": float(fall),
                      "jumps": [tuple(map(float, j.split(">"))) for j in jumps]})
    return found


def only(part, shots, items):
    """One story without its transitions to other stories, from 0:00."""
    parts = [[]]
    for shot in shots:
        if shot["source"] in BREAKS:
            parts.append([])
        else:
            parts[-1].append(shot)
    parts = [p for p in parts if p]
    if not 1 <= part <= len(parts):
        sys.exit(f"there is no part {part}")
    chosen = parts[part - 1]
    zero, names = chosen[0]["start"], {s["name"] for s in chosen}
    items = [i for i in items if i["shot"] in names]
    for x in chosen:
        x["start"] = round(x["start"] - zero, 3)
    for x in items:
        x["start"], x["end"] = round(x["start"] - zero, 3), round(x["end"] - zero, 3)
    return chosen, items


def build(shots, items, music, movie):
    """Renders the shots that have changed, and joins all of them without encoding them again."""
    sys.path.insert(0, str(VIDEO1))
    import credits
    import stage2
    stage2.W, stage2.H, stage2.S, stage2.STAGE, stage2.PLANETS = WIDTH, HEIGHT, SCALE, OUT, True
    stage2.HERE, stage2.credits = HERE, credits.image  # this video's closing titles have their own format
    began, parts = time.monotonic(), OUT / ("segments-final" if FINAL else "segments")
    for folder in (parts, OUT / "overlays"):
        folder.mkdir(parents=True, exist_ok=True)
    for shot in shots:
        shot["footage"], shot["last"] = footage(shot), shot is shots[-1]
    files, jobs, beside = [], [], []
    for n, shot in enumerate(shots):
        texts = [{**i, "start": round(i["start"] - shot["start"], 3), "end": round(i["end"] - shot["start"], 3)}
                 for i in items if i["shot"] == shot["name"]]
        before = shots[n - 1] if n else None
        after = shots[n + 1] if n + 1 < len(shots) else None
        at_side = [recorded(i["text"].partition("@")[0], int(i["text"].partition("@")[2])) for i in texts if i["kind"] in SECOND]
        beside += [(m, at, m.stat().st_mtime) for m, at in at_side]
        made_from = [stamp(shot), texts, [(m, at, m.stat().st_mtime) for m, at in at_side], shot["last"], shot["note"] if shot["source"] == "todo" else "",
                      stamp(before) if shot["source"] == "freeze" else ""]
        made_from += [(HERE / f).read_text() for i in texts if i["kind"] == "credits" for f in (i["text"], "credits.py")]
        if shot["source"] == "bridge":
            import tree
            shot["tree"] = next(i["place"] for i in texts if i["kind"] == "tree")
            made_from += [stamp(before), after and stamp(after), [(f, f.stat().st_mtime) for f in tree.FILES]]
            beside.append((tree.CHIME, tree.done(shot["tree"])))
        out = parts / f"{shot['name']}-{key(made_from)}.mp4"
        files.append(out)
        if not out.exists():
            jobs.append((n, shot, before, after, texts, out))
    sound = parts / f"sound-{key([[s['start'], stamp(s)] for s in shots], [i for i in items if i['kind'] == 'split'], beside, music)}.m4a"

    def make(job):
        *what, out = job
        new = out.with_name(f"new-{out.name}")  # A run that was stopped leaves no half-finished shot behind.
        render(*what, new)
        new.rename(out)

    with ThreadPoolExecutor(4) as pool:
        list(pool.map(make, jobs))
    if not sound.exists():
        mix(shots, items, music, sound)
    listing = parts / "all.txt"
    listing.write_text("".join(f"file '{f}'\n" for f in files))
    ffmpeg("-f", "concat", "-safe", "0", "-i", listing, "-i", sound, "-map", "0:v", "-map", "1:a", "-c", "copy",
           "-movflags", "+faststart", OUT / movie)
    names = {s["name"] for s in shots} | {"sound"}
    for old in parts.iterdir():
        if old not in files and old not in (sound, listing) and old.stem.rpartition("-")[0] in names:
            old.unlink()
    print(f"{', '.join(job[1]['name'] for job in jobs) or 'no shot'} rendered, {time.monotonic() - began:.1f} s")
    print(OUT / movie)


def main():
    shots = read_shots()
    items, movie = read_overlays(shots), "trailer-1440p.mp4" if FINAL else "draft.mp4"
    if "--part" in sys.argv:
        part = int(sys.argv[sys.argv.index("--part") + 1])
        shots, items = only(part, shots, items)
        movie = f"part-{part}.mp4"
    chosen = sys.argv[sys.argv.index("--music") + 1] if "--music" in sys.argv else None
    if chosen:
        movie = movie.replace(".mp4", f"-{chosen.partition('@')[0]}.mp4")
    for s in shots:
        print(f"{clock(s['start'])} to {clock(s['start'] + s['length'])}  {s['name']:<11} {s['note']}")
        for i in items:
            if i["shot"] == s["name"]:
                print(f"    {clock(i['start'])} to {clock(i['end'])}  {i['kind']:<9} {i['text']}")
    problems = check(shots, items)
    print("\n".join(problems) or "The overlays pass the reading rules.")
    if problems:
        sys.exit(1)
    if "--check" not in sys.argv:
        build(shots, items, read_music(shots, chosen), movie)


if __name__ == "__main__":
    main()
