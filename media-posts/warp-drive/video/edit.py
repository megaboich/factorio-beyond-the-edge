#!/usr/bin/env python3
"""Warp Drive demo: burns titles, captions, highlight rings, and credits into the one
continuous take at 1440p.

The director logs a mark for every step of the scenario (`<take>.marks.txt`, seconds after the
opening black). Overlay times in overlays.txt are written relative to a mark (`engage+1.5`), so they
follow the game when a take runs a little faster or slower. CUTS removes dull stretches (such as
the ship slowing down) with a short cross-fade. Text is drawn as PNGs with Pillow in Titillium Web
(the font of Factorio's interface), since ffmpeg here has no drawtext or libass.

The style follows the Stargate and Space Lab videos (white text, dark glow, orange accents), with
aqua for everything about warp and subspace: a kind written with a leading `w` (`wcaption`,
`wchapter`, `wring`, `wlabel`) is drawn in aqua.

    venv/bin/python edit.py [take]          writes v2/warp-drive-demo-1440p.mp4
    venv/bin/python edit.py [take] 30 60    a fast preview of 30 to 60 s (output time): v2/preview.mp4

`venv` is the shared Pillow environment in video-demo-output/.
"""
import os
import re
import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = Path(__file__).resolve().parent
OUT = HERE.parents[1] / "video-demo-output" / "warp-drive" / "v2"
FF = "/opt/homebrew/opt/ffmpeg-full/bin/ffmpeg"
W, H = 2560, 1440
S = H / 1080  # overlay positions and sizes are in 1080p pixels
FONTS = Path(os.environ.get("FACTORIO_DATA", Path.home() / "Library/Application Support/Steam/steamapps/common/"
                            "Factorio/factorio.app/Contents/data")) / "core" / "fonts"
ORANGE = (255, 166, 39)
AQUA = (64, 224, 255)
FADE = 0.3   # seconds each overlay takes to fade in and out
XF = 0.5     # seconds of cross-fade at each cut
RATE = "60000/1001"

# Stretches of the take left out: (from, to) as mark times, joined with a cross-fade.
CUTS = []


def font(weight, size):
    return ImageFont.truetype(str(FONTS / f"TitilliumWeb-{weight}.ttf"), round(size * S))


def spaced(draw, xy, text, f, fill, spacing):
    x, y = xy
    for c in text:
        draw.text((x, y), c, font=f, fill=fill)
        x += draw.textlength(c, font=f) + spacing


def spaced_len(draw, text, f, spacing):
    return sum(draw.textlength(c, font=f) for c in text) + spacing * (len(text) - 1)


def shadowed(img, radius=10, alpha=170):
    """Adds a soft dark glow under everything drawn, so text reads on any ground."""
    a = img.getchannel("A").filter(ImageFilter.GaussianBlur(radius * S))
    shadow = Image.new("RGBA", img.size, (0, 0, 0, 0))
    shadow.putalpha(a.point(lambda v: min(255, v * alpha // 100)))
    shadow.alpha_composite(img)
    return shadow


def glowed(img, radius, colour):
    """Adds a soft coloured glow around everything drawn (the rings)."""
    a = img.getchannel("A").filter(ImageFilter.GaussianBlur(radius * S))
    glow = Image.new("RGBA", img.size, colour + (0,))
    glow.putalpha(a.point(lambda v: min(255, v * 2)))
    glow.alpha_composite(img)
    return glow


PROBE = ImageDraw.Draw(Image.new("RGBA", (1, 1)))


def rich(d, xy, line, f, accent, base=(255, 255, 255, 255)):
    """Draws a line where `*words*` are in the accent colour."""
    x, y = xy
    for k, part in enumerate(line.split("*")):
        d.text((x, y), part, font=f, fill=accent + (255,) if k % 2 else base)
        x += PROBE.textlength(part, font=f)


def caption(text, accent):
    """`LABEL|line//line`: a small label above, `//` breaks the line, `*word*` is in the accent."""
    kicker, _, line = text.rpartition("|")
    lines = [l.strip() for l in line.split("//")]
    f, fk = font("SemiBold", 36), font("Bold", 22)
    tw = max(PROBE.textlength(l.replace("*", ""), font=f) for l in lines)
    kw = spaced_len(PROBE, kicker.upper(), fk, 4 * S) if kicker else 0
    pad_x, pad_y, bar = 26 * S, 14 * S, 6 * S
    kh = 30 * S if kicker else 0
    w, h = int(max(tw, kw) + 2 * pad_x + bar), int(f.size * 1.25 * len(lines) + kh + 2 * pad_y)
    m = int(24 * S)
    img = Image.new("RGBA", (w + 2 * m, h + 2 * m), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle((m, m, m + w, m + h), radius=6 * S, fill=(18, 18, 20, 200))
    d.rectangle((m, m, m + bar, m + h), fill=accent + (255,))
    x = m + bar + pad_x
    if kicker:
        spaced(d, (x, m + pad_y - 2 * S), kicker.upper(), fk, accent + (255,), 4 * S)
    for n, l in enumerate(lines):
        rich(d, (x, m + pad_y + kh - 4 * S + n * f.size * 1.25), l, f, accent)
    return shadowed(img, 12, 120)


# Game icons for `card` overlays, read from the installed Factorio (not stored in the repository).
FACTORIO_DATA = Path(os.environ.get("FACTORIO_DATA", Path.home() / "Library/Application Support/Steam/steamapps/common/Factorio/factorio.app/Contents/data"))


def card(text, accent):
    """`icon|line//line`: a caption with a large game icon (a path under Factorio's data) on its left."""
    icon_path, _, rest = text.partition("|")
    img = caption(rest, accent)
    icon = Image.open(FACTORIO_DATA / icon_path).convert("RGBA")
    side = int(img.height * 0.62)
    icon = icon.resize((side, side), Image.LANCZOS)
    out = Image.new("RGBA", (img.width + side + int(10 * S), img.height), (0, 0, 0, 0))
    out.alpha_composite(img, (side + int(10 * S), 0))
    out.alpha_composite(icon, (int(8 * S), (img.height - side) // 2))
    return out


def title(text, accent):
    """`Name|subtitle|second line`; the second line is in the accent."""
    name, _, subs = text.partition("|")
    subs = subs.split("|")
    f, fs = font("Bold", 96), font("SemiBold", 34)
    nw = spaced_len(PROBE, name.upper(), f, 14 * S)
    sw = max(PROBE.textlength(sub, font=fs) for sub in subs)
    m = int(40 * S)
    sub_h = fs.size * (1.6 + 1.3 * (len(subs) - 1))
    img = Image.new("RGBA", (int(max(nw, sw) + 2 * m + 30 * S), int(f.size * 1.2 + sub_h + 2 * m)), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rectangle((m, m + 18 * S, m + 8 * S, m + f.size * 1.2 + sub_h - fs.size * 0.3), fill=accent + (255,))
    spaced(d, (m + 30 * S, m), name.upper(), f, (255, 255, 255, 255), 14 * S)
    for n, sub in enumerate(subs):
        d.text((m + 32 * S, m + f.size * 1.2 + n * fs.size * 1.3), sub, font=fs,
               fill=accent + (255,) if n else (235, 235, 235, 255))
    return shadowed(img, 18, 230)


def chapter(text, accent):
    f = font("Bold", 72)
    tw = PROBE.textlength(text, font=f)
    m = int(40 * S)
    img = Image.new("RGBA", (int(tw + 2 * m), int(f.size * 1.6 + 2 * m)), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.text((m, m), text, font=f, fill=(255, 255, 255, 255))
    y, cx = m + f.size * 1.38, img.width / 2
    d.rectangle((cx - 60 * S, y, cx + 60 * S, y + 5 * S), fill=accent + (255,))
    return shadowed(img, 16, 160)


def label(text, accent):
    """A label: `TITLE//line//line`, centred. `*word*` in a line is in the accent."""
    head, *subs = [t.strip() for t in text.split("//")]
    f, fs = font("Bold", 40), font("SemiBold", 28)
    hw = spaced_len(PROBE, head.upper(), f, 7 * S)
    sw = max([PROBE.textlength(l.replace("*", ""), font=fs) for l in subs] or [0])
    m = int(30 * S)
    w = int(max(hw, sw) + 2 * m)
    img = Image.new("RGBA", (w, int(f.size * 1.5 + 8 * S + fs.size * 1.3 * len(subs) + 2 * m)), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    spaced(d, ((w - hw) / 2, m), head.upper(), f, (255, 255, 255, 255), 7 * S)
    y = m + f.size * 1.32
    d.rectangle((w / 2 - 28 * S, y, w / 2 + 28 * S, y + 4 * S), fill=accent + (255,))
    for n, line in enumerate(subs):
        x = (w - PROBE.textlength(line.replace("*", ""), font=fs)) / 2
        rich(d, (x, y + 14 * S + n * fs.size * 1.3), line, fs, accent, (225, 225, 225, 255))
    return shadowed(img, 14, 220)


def ring(place, text, accent):
    """An outline around `x,y,w,h` (1080p pixels, top left and size), with an optional tag above it.
    Returns the image and the position of its top left corner in 1440p pixels."""
    x, y, w, h = (float(v) * S for v in place.split(","))
    m = int(40 * S)
    f = font("Bold", 22)
    tag_h = int(f.size * 1.7) if text else 0
    tag_w = spaced_len(PROBE, text.upper(), f, 3 * S) + 20 * S if text else 0
    img = Image.new("RGBA", (int(max(w, tag_w) + 2 * m), int(h + 2 * m + tag_h)), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    top = m + tag_h
    d.rounded_rectangle((m, top, m + w, top + h), radius=8 * S, outline=accent + (255,), width=int(4 * S))
    if text:
        tw = spaced_len(PROBE, text.upper(), f, 3 * S)
        d.rounded_rectangle((m, top - tag_h, m + tw + 20 * S, top - 2 * S), radius=4 * S, fill=accent + (255,))
        spaced(d, (m + 10 * S, top - tag_h + 2 * S), text.upper(), f, (16, 16, 20, 255), 3 * S)
    return glowed(img, 8, accent), x - m, y - m - tag_h


HOLD = 3.5  # seconds the end of the credits stays still


def credits(name, accent):
    """The closing titles from credits.txt: '# ' lines are headings, '## ' the large title."""
    f, fh, ft = font("SemiBold", 30), font("Bold", 24), font("Bold", 64)
    rows = []
    for line in (HERE / name).read_text().splitlines():
        if line.startswith("## "):
            rows.append(("title", line[3:].upper(), ft, ft.size * 1.4))
        elif line.startswith("# "):
            rows.append(("head", line[2:].upper(), fh, fh.size * 1.7))
        elif line.strip():
            rows.append(("line", line, f, f.size * 1.4))
        else:
            rows.append(("gap", "", f, f.size * 0.9))
    width = int(W / 3 - 60 * S)
    m = int(30 * S)
    img = Image.new("RGBA", (width + 2 * m, int(sum(r[3] for r in rows) + 2 * m)), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    y = m
    last = y
    for kind, text, fnt, step in rows:
        sp = {"title": 12 * S, "head": 5 * S}.get(kind, 0)
        while kind == "title" and spaced_len(PROBE, text, fnt, sp) > width:
            fnt, sp = font("Bold", fnt.size / S - 2), sp * 0.95
        tw = spaced_len(PROBE, text, fnt, sp) if sp else PROBE.textlength(text, font=fnt)
        x = m + (width - tw) / 2
        colour = accent + (255,) if kind == "head" else (255, 255, 255, 255)
        if sp:
            spaced(d, (x, y), text, fnt, colour, sp)
        else:
            d.text((x, y), text, font=fnt, fill=colour)
        last = y + fnt.size * 0.75
        y += step
    return shadowed(img, 12, 220), last


# ---------------------------------------------------------------------------------------------
# Stage 1: the take, from the end of the opening black, with the cuts made.

def marks(take):
    """Mark times in seconds after the opening black. A fifth field is the log's wall-clock time;
    when present it is used, since the game may run slightly slower than real time while filming."""
    m, wall = {}, {}
    for line in (OUT / f"{take}.marks.txt").read_text().splitlines():
        p = line.split()
        if len(p) >= 4 and p[1] == "mark":
            m[p[2]] = float(p[3])
            if len(p) >= 5:
                wall[p[2]] = float(p[4])
    if wall and len(wall) == len(m):
        w0 = min(wall.values())
        return {k: wall[k] - w0 for k in m}
    return m


def first_frame(path):
    """Seconds into the recording where the director's opening black ends."""
    r = subprocess.run([FF, "-t", "60", "-i", str(path), "-vf", "crop=1200:700:500:250,blackdetect=d=0.05:pix_th=0.12:pic_th=0.97",
                        "-an", "-f", "null", "-"], capture_output=True, text=True)
    ends = re.findall(r"black_end:([0-9.]+)", r.stderr)
    # A take whose recording started late keeps only a sliver of the black (or none).
    return float(ends[0]) if ends else 0.0


def when(v, m, total=None):
    """`mark+off`, `mark-off`, plain seconds, or `end`, in take seconds after the opening black."""
    g = re.match(r"(.+?)([+-][0-9.]+)?$", v)
    base, off = g.group(1), float(g.group(2) or 0)
    if base == "end" and total is not None and "end" not in m:
        return total + off
    if base in m:
        return m[base] + off
    return float(v)


def pieces(m, total):
    """The kept stretches of the take, as (from, to) in take seconds."""
    keep, at = [], 0.0
    for a, b in sorted((when(a, m), when(b, m)) for a, b in CUTS):
        keep.append((at, a))
        at = b
    keep.append((at, total))
    return keep


# The quiet space bed: taken from the close-up of the drive (no clicks, no hits) and laid over the
# tachyon detector section. (mark, offset, mark, offset) pairs, in seconds.
BED_FROM = ("zoom", 1.0, "window", -0.4)
# The bed ends after the last shot's camera move (about 1 s from "last"), so the asteroid hits
# return only once the asteroids are in view.
BED_OVER = ("tachyon", -2.0, "last", 4.0)
BED_SEAM, BED_FADE = 1.5, 1.5
# On the way back the take's sound returns slowly: a BACK_FADE crossfade up to BACK_LEVEL, then a
# steady rise to full volume at BACK_FULL (mark, offset).
BACK_FADE, BACK_LEVEL, BACK_FULL = 3.0, 0.6, ("last", 20.0)


def out_time(t, keep):
    """Where take time `t` lands in the cut film, or None when it was cut."""
    acc = 0.0
    for i, (a, b) in enumerate(keep):
        if a <= t <= b:
            return acc + t - a
        acc += b - a - XF
    return None


def stage1(take, m):
    src = OUT / f"{take}.mov"
    t0 = first_frame(src)
    end = m["end"] + 1.0
    keep = pieces(m, end)
    out = OUT / "stage1.mov"
    total = sum(b - a for a, b in keep) - XF * (len(keep) - 1)
    if out.exists() and out.stat().st_mtime > max(src.stat().st_mtime, Path(__file__).stat().st_mtime):
        return keep, total
    args, chains = [], []
    for i, (a, b) in enumerate(keep):
        args += ["-ss", f"{t0 + a:.3f}", "-t", f"{b - a:.3f}", "-i", str(src)]
        chains.append(f"[{i}:v]fps={RATE},settb=1/60000,setpts=PTS-STARTPTS,format=yuv420p[v{i}]")
        chains.append(f"[{i}:a]aresample=48000,asetpts=PTS-STARTPTS[a{i}]")
    pv, pa = "[v0]", "[a0]"
    acc = keep[0][1] - keep[0][0]
    for i in range(1, len(keep)):
        chains.append(f"{pv}[v{i}]xfade=transition=fade:duration={XF}:offset={acc - XF:.3f}[x{i}]")
        chains.append(f"{pa}[a{i}]acrossfade=d={XF}[y{i}]")
        pv, pa = f"[x{i}]", f"[y{i}]"
        acc += keep[i][1] - keep[i][0] - XF
    chains.append(f"{pv}fade=t=in:st=1.5:d=4,fade=t=out:st={total - 2:.3f}:d=2[vo]")
    # The tachyon detector section plays a quiet space bed instead of the take's sound (asteroid
    # hits): BED_FROM marks a quiet stretch of the take, looped with crossfaded seams, and the
    # take's sound crossfades out and back in around BED_OVER.
    n = len(keep)
    b0, b1 = m[BED_FROM[0]] + BED_FROM[1], m[BED_FROM[2]] + BED_FROM[3]
    o0, o1 = out_time(m[BED_OVER[0]] + BED_OVER[1], keep), out_time(m[BED_OVER[2]] + BED_OVER[3], keep)
    seg, span = b1 - b0, o1 - o0
    copies = int(span // (seg - BED_SEAM)) + 2
    for k in range(copies):
        args += ["-ss", f"{t0 + b0:.3f}", "-t", f"{seg:.3f}", "-i", str(src)]
        chains.append(f"[{n + k}:a]aresample=48000,asetpts=PTS-STARTPTS[b{k}]")
    pb = "[b0]"
    for k in range(1, copies):
        chains.append(f"{pb}[b{k}]acrossfade=d={BED_SEAM}:c1=qsin:c2=qsin[bl{k}]")
        pb = f"[bl{k}]"
    chains.append(f"{pb}atrim=duration={span:.3f},afade=t=in:d={BED_FADE},"
                  f"afade=t=out:st={span - BACK_FADE:.3f}:d={BACK_FADE},adelay={int(o0 * 1000)}:all=1[bed]")
    o2 = out_time(m[BACK_FULL[0]] + BACK_FULL[1], keep)
    g = (f"if(lt(t,{o0:.3f}),1,if(lt(t,{o0 + BED_FADE:.3f}),1-(t-{o0:.3f})/{BED_FADE},"
         f"if(lt(t,{o1 - BACK_FADE:.3f}),0,if(lt(t,{o1:.3f}),{BACK_LEVEL}*(t-{o1 - BACK_FADE:.3f})/{BACK_FADE},"
         f"if(lt(t,{o2:.3f}),{BACK_LEVEL}+{1 - BACK_LEVEL}*(t-{o1:.3f})/{o2 - o1:.3f},1)))))")
    chains.append(f"{pa}volume='{g}':eval=frame[duck]")
    chains.append("[duck][bed]amix=inputs=2:normalize=0:duration=first[mix]")
    pa = "[mix]"
    chains.append(f"{pa}afade=t=in:st=0:d=2,afade=t=out:st={total - 3:.3f}:d=3[ao]")
    subprocess.run([FF, "-loglevel", "error", "-y", *args, "-filter_complex", ";".join(chains),
                    "-map", "[vo]", "-map", "[ao]", "-c:v", "h264_videotoolbox", "-b:v", "80M", "-profile:v", "high",
                    "-c:a", "pcm_s16le", str(out)], check=True)
    return keep, total


# ---------------------------------------------------------------------------------------------
# Stage 2: overlays.

def read_overlays(m, keep, total):
    items = []
    for line in (HERE / "overlays.txt").read_text().splitlines():
        if not line.strip() or line.startswith("#"):
            continue
        start, end, kind, place, *text = line.split()
        a = out_time(when(start, m), keep)
        b = total if end == "end" else out_time(when(end, m), keep)
        if a is None or b is None:
            print("skipped (in a cut):", line)
            continue
        items.append({"start": round(a, 3), "end": round(b, 3), "kind": kind, "place": place, "text": " ".join(text)})
    return items


def layout(item, i):
    """Renders one overlay and returns its PNG and ffmpeg overlay position (x, y expressions)."""
    kind, place = item["kind"], item["place"]
    accent = ORANGE
    if kind.startswith("w") and kind[1:] in ("caption", "card", "chapter", "title", "label", "ring", "credits"):
        kind, accent = kind[1:], AQUA
    rise = f"{14 * S:.1f}*pow(max(0,1-(t-{item['start']})/{FADE * 1.6}),2)"
    if kind == "credits":
        img, anchor = credits(item["text"], accent)
        x = f"{W * 2 / 3 + (W / 3 - img.width) / 2:.1f}"
        stop = H / 2 - anchor
        move = item["end"] - HOLD - item["start"]
        y = f"max({stop:.1f},{H:.1f}-(t-{item['start']})*{(H - stop) / move:.3f})"
    elif kind == "ring":
        img, rx, ry = ring(place, item["text"], accent)
        x, y = f"{rx:.1f}", f"{ry:.1f}"
    elif kind == "label":
        v = [float(n) for n in place.split(",")]
        img = label(item["text"], accent)
        x, y = f"{v[0] * S - img.width / 2:.1f}", f"{v[1] * S - img.height / 2:.1f}"
    elif kind == "scrim":
        img = Image.new("RGBA", (int(W / 3 + 200 * S), H), (0, 0, 0, 0))
        ramp = Image.linear_gradient("L").rotate(90, expand=True).resize((img.width, H))
        img.putalpha(ramp.point(lambda v: v * 150 // 255))
        x, y = f"{W - img.width}", "0"
    else:
        img = {"caption": caption, "card": card, "title": title, "chapter": chapter}[kind](item["text"], accent)
        w, h = img.size
        # The surface list takes the left 330 px: text is centred in the area right of it.
        cx = (330 * S + W) / 2
        if place == "bottom":
            x, y = f"{cx - w / 2:.1f}", f"{H - 60 * S - h:.1f}+{rise}"
        elif place == "top":
            x, y = f"{cx - w / 2:.1f}", f"{110 * S:.1f}+{rise}"
        elif place == "center":
            x, y = f"{cx - w / 2:.1f}", f"{(H - h) / 2:.1f}+{rise}"
        elif "," in place:
            px, py = (float(v) * S for v in place.split(","))
            x, y = f"{px - w / 2:.1f}", f"{py - h / 2:.1f}+{rise}"
        if kind == "title":
            x, y = f"{360 * S:.1f}", f"{H - 70 * S - h:.1f}+{rise}"
    path = OUT / "overlays" / f"{i:02d}-{kind}.png"
    path.parent.mkdir(parents=True, exist_ok=True)
    img.save(path)
    return path, x, y


def stage2(src, items, a=None, b=None):
    if a is not None:
        items = [i for i in items if i["end"] > a and i["start"] < b]
    args = ["-i", str(src)]
    chains = [f"[0:v]scale={W}:{H}:flags=lanczos,format=yuv420p[b0]"]
    for n, item in enumerate(items):
        path, x, y = layout(item, n)
        d = item["end"] - item["start"]
        args += ["-loop", "1", "-framerate", RATE, "-t", f"{d:.3f}", "-i", str(path)]
        chains.append(f"[{n + 1}:v]format=rgba,fade=t=in:st=0:d={FADE}:alpha=1,"
                      f"fade=t=out:st={d - FADE:.3f}:d={FADE}:alpha=1,setpts=PTS-STARTPTS+{item['start']}/TB[o{n}]")
        chains.append(f"[b{n}][o{n}]overlay=x='{x}':y='{y}':eval=frame:eof_action=pass:"
                      f"enable='between(t,{item['start']},{item['end']})'[b{n + 1}]")
    last = f"[b{len(items)}]"
    if a is not None:
        out = OUT / "preview.mp4"
        span = ["-ss", f"{a}", "-to", f"{b}"]
        enc = ["-c:v", "h264_videotoolbox", "-b:v", "30M", "-c:a", "aac", "-b:a", "192k"]
    else:
        out = OUT / "warp-drive-demo-1440p.mp4"
        span = []
        enc = ["-c:v", "libx264", "-preset", "slow", "-crf", "15", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a",
               "320k", "-movflags", "+faststart"]
    subprocess.run([FF, "-loglevel", "error", "-y", *args, "-filter_complex", ";".join(chains), "-map", last,
                    "-map", "0:a", *span, *enc, str(out)], check=True)
    print(out)


def main():
    take = sys.argv[1] if len(sys.argv) > 1 else "take"
    m = marks(take)
    keep, total = stage1(take, m)
    items = read_overlays(m, keep, total)
    for n, t in m.items():
        o = out_time(t, keep)
        print(f"{t:7.2f}  {'cut' if o is None else f'{o:7.2f}'}  {n}")
    print(f"total {total:.2f}")
    if len(sys.argv) > 3:
        stage2(OUT / "stage1.mov", items, float(sys.argv[2]), float(sys.argv[3]))
    else:
        stage2(OUT / "stage1.mov", items)


if __name__ == "__main__":
    main()
