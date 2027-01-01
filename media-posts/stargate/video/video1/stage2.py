#!/usr/bin/env python3
"""Stage 2: the stage 1 edit upscaled to 1440p with titles, captions, and overlays burned in.

Each line of overlays.txt becomes a transparent PNG (Pillow, Factorio's own Titillium Web font),
faded and slid in over the upscaled picture by ffmpeg.
The ffmpeg here has no libass or drawtext, so text is drawn as images.

    ./stage2.py              writes stage2/journey-1440p.mp4
    ./stage2.py 0 90         a fast preview of 0 to 90 s: stage2/preview.mp4

Needs Pillow (`python3 -m venv venv && venv/bin/pip install pillow`, then run with venv/bin/python).
"""
import os
import re
import subprocess
import sys
from functools import lru_cache
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = Path(__file__).resolve().parent
OUT = HERE.parents[2] / "video-demo-output" / "stargate"
SRC = OUT / "stage1" / "journey.mov"
STAGE = OUT / "stage2"
W, H = 2560, 1440
S = H / 1080  # overlays.txt positions are in 1080p pixels
FONTS = Path(os.environ.get("FACTORIO_DATA", Path.home() / "Library/Application Support/Steam/steamapps/common/"
                            "Factorio/factorio.app/Contents/data")) / "core" / "fonts"
ORANGE = (255, 166, 39)
YELLOW = (255, 214, 64)
FADE = 0.3  # seconds each overlay takes to fade in and out
RATE = "60000/1001"
PLANETS = False  # icons for trailer place names and map labels only


def font(weight, size):
    return ImageFont.truetype(str(FONTS / f"TitilliumWeb-{weight}.ttf"), round(size * S))


def text_size(draw, text, f, spacing=0):
    if spacing:
        return sum(draw.textlength(c, font=f) for c in text) + spacing * (len(text) - 1), f.size
    return draw.textlength(text, font=f), f.size


def spaced(draw, xy, text, f, fill, spacing):
    x, y = xy
    for c in text:
        draw.text((x, y), c, font=f, fill=fill)
        x += draw.textlength(c, font=f) + spacing


@lru_cache
def planet(name, size):
    """The game's picture of a planet."""
    path = next(FONTS.parents[1].glob(f"*/graphics/icons/starmap-planet-{name.lower()}.png"))
    return Image.open(path).convert("RGBA").resize((size, size), Image.LANCZOS)


def write(img, xy, text, f, fill, spacing=0, middle=False):
    """Draws a line with its planets' icons and returns its width. Without `img`, it only measures it.

    `xy` is the top left corner of the line, or the middle of its left end."""
    d = ImageDraw.Draw(img or Image.new("RGBA", (1, 1)))
    (x, y), size, (up, down) = xy, round(f.size * 1.1), f.getmetrics()
    base = y + ((up - down) / 2 if middle else up)
    for part in re.split(r"(?i)\b(?=nauvis|vulcanus|fulgora|gleba|aquilo)", text) if PLANETS else [text]:
        name = PLANETS and re.match(r"(?i)nauvis|vulcanus|fulgora|gleba|aquilo", part)
        if name:
            if img:
                img.alpha_composite(planet(name[0], size), (round(x), round(base - f.size * 0.34 - size / 2)))
            x += size + f.size * 0.2 + spacing / 2
        for piece in part if spacing else [part]:
            if img:
                d.text((x, base), piece, font=f, fill=fill, anchor="ls")
            x += d.textlength(piece, font=f) + spacing
    return x - xy[0] - spacing


def shadowed(img, radius=10, alpha=170):
    """Adds a soft dark glow under everything drawn, so text reads on any ground."""
    a = img.getchannel("A").filter(ImageFilter.GaussianBlur(radius * S))
    shadow = Image.new("RGBA", img.size, (0, 0, 0, 0))
    shadow.putalpha(a.point(lambda v: min(255, v * alpha // 100)))
    shadow.alpha_composite(img)
    return shadow


def caption(text):
    kicker, _, line = text.rpartition("|")
    lines = [l.strip() for l in line.split("//")]
    f, fk = font("SemiBold", 36), font("Bold", 22)
    probe = ImageDraw.Draw(Image.new("RGBA", (1, 1)))
    fonts = [font("SemiBold", 25) if l.startswith("*") else f for l in lines]  # a footnote is small
    tw = max(probe.textlength(l, font=g) for l, g in zip(lines, fonts))
    kw = text_size(probe, kicker, fk, 4 * S)[0] if kicker else 0
    pad_x, pad_y, bar = 26 * S, 14 * S, 6 * S
    kh = 30 * S if kicker else 0
    w, h = int(max(tw, kw) + 2 * pad_x + bar), int(sum(g.size for g in fonts) * 1.25 + kh + 2 * pad_y)
    m = int(24 * S)
    img = Image.new("RGBA", (w + 2 * m, h + 2 * m), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle((m, m, m + w, m + h), radius=6 * S, fill=(18, 18, 20, 196))
    d.rectangle((m, m, m + bar, m + h), fill=ORANGE + (255,))
    x = m + bar + pad_x
    if kicker:
        spaced(d, (x, m + pad_y - 2 * S), kicker.upper(), fk, ORANGE + (255,), 4 * S)
    y = m + pad_y + kh - 4 * S
    for l, g in zip(lines, fonts):
        d.text((x, y), l, font=g, fill=(255, 255, 255, 255) if g is f else (205, 205, 205, 255))
        y += g.size * 1.25
    return shadowed(img, 12, 120)


def tag(text):
    f = font("Bold", 40)
    tw = write(None, (0, 0), text.upper(), f, None, 8 * S)
    m = int(30 * S)
    img = Image.new("RGBA", (int(tw + 2 * m), int(f.size * 1.6 + 2 * m)), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    write(img, (m, m), text.upper(), f, (255, 255, 255, 255), 8 * S)
    y = m + f.size * 1.32
    x = m + tw - text_size(d, text.upper(), f, 8 * S)[0]  # below the letters, not below a planet's icon
    d.rectangle((x, y, x + 56 * S, y + 4 * S), fill=ORANGE + (255,))
    return shadowed(img, 14, 200)


def title(text):
    name, _, sub = text.partition("|")
    f, fs = font("Bold", 96), font("SemiBold", 34)
    probe = ImageDraw.Draw(Image.new("RGBA", (1, 1)))
    nw = text_size(probe, name.upper(), f, 14 * S)[0]
    sw = probe.textlength(sub, font=fs)
    m = int(40 * S)
    img = Image.new("RGBA", (int(max(nw, sw) + 2 * m + 30 * S), int(f.size * 1.2 + fs.size * 1.6 + 2 * m)), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rectangle((m, m + 18 * S, m + 8 * S, m + f.size * 1.2 + fs.size * 1.3), fill=ORANGE + (255,))
    spaced(d, (m + 30 * S, m), name.upper(), f, (255, 255, 255, 255), 14 * S)
    d.text((m + 32 * S, m + f.size * 1.2), sub, font=fs, fill=(235, 235, 235, 255))
    return shadowed(img, 18, 230)


def chapter(text):
    f = font("Bold", 72)
    probe = ImageDraw.Draw(Image.new("RGBA", (1, 1)))
    tw = probe.textlength(text, font=f)
    m = int(40 * S)
    img = Image.new("RGBA", (int(tw + 2 * m), int(f.size * 1.6 + 2 * m)), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.text((m, m), text, font=f, fill=(255, 255, 255, 255))
    y, cx = m + f.size * 1.38, img.width / 2
    d.rectangle((cx - 60 * S, y, cx + 60 * S, y + 5 * S), fill=ORANGE + (255,))
    return shadowed(img, 16, 160)


def arrow():
    """A fat yellow arrow pointing left; its tip is at the image's left edge, vertically centred."""
    L, T, HW, HL = 230 * S, 34 * S, 80 * S, 90 * S
    m = int(20 * S)
    img = Image.new("RGBA", (int(L + 2 * m), int(HW + 2 * m)), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    cy = m + HW / 2
    pts = [(m, cy), (m + HL, cy - HW / 2), (m + HL, cy - T / 2), (m + L, cy - T / 2), (m + L, cy + T / 2),
           (m + HL, cy + T / 2), (m + HL, cy + HW / 2)]
    d.polygon(pts, fill=(30, 22, 0, 255))
    inner = Image.new("RGBA", img.size, (0, 0, 0, 0))
    ImageDraw.Draw(inner).polygon(pts, fill=YELLOW + (255,))
    inner = inner.resize((int(img.width * 0.94), int(img.height * 0.94)))
    img.alpha_composite(inner, (int(img.width * 0.045), int(img.height * 0.03)))
    return shadowed(img, 10, 160), m


HOLD = 3.5  # seconds the end of the credits stays still


def credits(name):
    """The closing titles from credits.txt: '# ' lines are headings, '## ' the large title."""
    f, fh, ft = font("SemiBold", 30), font("Bold", 24), font("Bold", 64)
    probe = ImageDraw.Draw(Image.new("RGBA", (1, 1)))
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
    for kind, text, fnt, step in rows:
        sp = {"title": 12 * S, "head": 5 * S}.get(kind, 0)
        while kind == "title" and text_size(probe, text, fnt, sp)[0] > width:
            fnt, sp = font("Bold", fnt.size / S - 2), sp * 0.95
        tw = text_size(probe, text, fnt, sp)[0] if sp else probe.textlength(text, font=fnt)
        x = m + (width - tw) / 2
        colour = ORANGE + (255,) if kind == "head" else (255, 255, 255, 255)
        if sp:
            spaced(d, (x, y), text, fnt, colour, sp)
        else:
            d.text((x, y), text, font=fnt, fill=colour)
        last = y + fnt.size * 0.75
        y += step
    return shadowed(img, 12, 220), last


def read_overlays():
    items = []
    for line in (HERE / "overlays.txt").read_text().splitlines():
        if not line.strip() or line.startswith("#"):
            continue
        start, end, kind, place, *text = line.split()
        items.append({"start": float(start), "end": float(end), "kind": kind, "place": place, "text": " ".join(text)})
    return items


def layout(item, i):
    """Renders one overlay and returns its PNG and ffmpeg overlay position (x, y expressions)."""
    kind, place = item["kind"], item["place"]
    rise = f"{14 * S:.1f}*pow(max(0,1-(t-{item['start']})/{FADE * 1.6}),2)"
    if kind == "arrow":
        img, m = arrow()
        tx, ty, *way = place.split(",")
        tx, ty = float(tx) * S, float(ty) * S
        bob = f"{12 * S:.1f}*(1+sin(2*PI*1.4*(t-{item['start']})))"
        if way == ["right"]:
            img = img.transpose(Image.FLIP_LEFT_RIGHT)
            x = f"{tx - img.width + m:.1f}-{bob}"
        else:
            x = f"{tx - m:.1f}+{bob}"
        y = f"{ty - img.height / 2:.1f}"
    elif kind == "credits":
        img, anchor = credits(item["text"])
        # Scrolls up the right third from below the frame, stopping with the last line held at the
        # centre for the final HOLD seconds.
        x = f"{W * 2 / 3 + (W / 3 - img.width) / 2:.1f}"
        stop = H / 2 - anchor
        move = item["end"] - HOLD - item["start"]
        y = f"max({stop:.1f},{H:.1f}-(t-{item['start']})*{(H - stop) / move:.3f})"
    elif kind == "scrim":
        img = Image.new("RGBA", (int(W / 3 + 200 * S), H), (0, 0, 0, 0))
        ramp = Image.linear_gradient("L").rotate(90, expand=True).resize((img.width, H))
        img.putalpha(ramp.point(lambda v: v * 150 // 255))
        x, y = f"{W - img.width}", "0"
    else:
        img = {"caption": caption, "tag": tag, "title": title, "chapter": chapter}[kind](item["text"])
        w, h = img.size
        if place == "bottom":
            x, y = f"{(W - w) / 2:.1f}", f"{H - 70 * S - h:.1f}+{rise}"
        elif place == "right":
            x, y = f"{W - 8 * S - w:.1f}", f"{H * 0.62 - h / 2:.1f}+{rise}"
        elif place == "center":
            x, y = f"{(W - w) / 2:.1f}", f"{(H - h) / 2:.1f}+{rise}"
        elif place == "top-left":
            x, y = f"{40 * S:.1f}", f"{34 * S:.1f}"
        elif place == "top-right":
            x, y = f"{W - 40 * S - w:.1f}", f"{34 * S:.1f}"
        if kind == "title":
            x, y = f"{70 * S:.1f}", f"{H - 90 * S - h:.1f}+{rise}"
    path = STAGE / "overlays" / f"{i:02d}-{kind}.png"
    path.parent.mkdir(parents=True, exist_ok=True)
    img.save(path)
    return path, x, y


def main():
    a, b = (float(v) for v in sys.argv[1:3]) if len(sys.argv) > 2 else (None, None)
    STAGE.mkdir(parents=True, exist_ok=True)
    items = read_overlays()
    if a is not None:
        items = [i for i in items if i["end"] > a and i["start"] < b]
    args = ["-i", str(SRC)]
    chains = [f"[0:v]scale={W}:{H}:flags=lanczos,format=yuv420p[b0]"]
    for n, item in enumerate(items):
        path, x, y = layout(item, n)
        d = item["end"] - item["start"]
        args += ["-loop", "1", "-framerate", RATE, "-t", f"{d:.3f}", "-i", str(path)]
        chains.append(f"[{n + 1}:v]format=rgba,fade=t=in:st=0:d={FADE}:alpha=1,"
                      f"fade=t=out:st={d - FADE:.3f}:d={FADE}:alpha=1,setpts=PTS-STARTPTS+{item['start']}/TB[o{n}]")
        chains.append(f"[b{n}][o{n}]overlay=x='{x}':y='{y}':eval=frame:eof_action=pass:"
                      f"enable='between(t,{item['start']},{item['end']})'[b{n + 1}]")
    graph = ";".join(chains)
    last = f"[b{len(items)}]"
    if a is not None:
        out = STAGE / "preview.mp4"
        span = ["-ss", f"{a}", "-to", f"{b}"]
        enc = ["-c:v", "h264_videotoolbox", "-b:v", "30M", "-c:a", "aac", "-b:a", "192k"]
    else:
        out = STAGE / "journey-1440p.mp4"
        span = []
        enc = ["-c:v", "libx264", "-preset", "slow", "-crf", "15", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a",
               "320k", "-movflags", "+faststart"]
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", *args, "-filter_complex", graph, "-map", last, "-map", "0:a",
                    *span, *enc, str(out)], check=True)
    print(out)


if __name__ == "__main__":
    main()
