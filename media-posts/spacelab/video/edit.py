#!/usr/bin/env python3
"""Space Lab demo (v3): cuts the shots out of a take, joins them, and burns in titles, captions,
and recipe cards at 1440p.

The director shows black before, between, and after its shots, so blackdetect finds every shot.
Shots are joined with a short cross-fade (stage 1, 1080p, near lossless). Stage 2 upscales to
2560x1440 (lanczos) and draws every line of overlays.txt over it, as PNGs made with Pillow in
Titillium Web (the font of Factorio's interface): ffmpeg here has no drawtext or libass.
Overlay times in overlays.txt are written relative to a shot (`synthesis+1.5`), so they follow
the shot when its length or the cut changes.

    venv/bin/python edit.py [take]          writes v3/spacelab-demo-1440p.mp4
    venv/bin/python edit.py [take] 30 60    a fast preview of 30 to 60 s: v3/preview.mp4

`venv` is a throwaway virtual environment with Pillow: python3 -m venv venv && venv/bin/pip install pillow.
"""
import os
import re
import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = Path(__file__).resolve().parent
OUT = HERE.parent.parent / "video-demo-output" / "spacelab" / "v3"
ICONS = HERE.parent.parent.parent / "docs" / "icons"
FF = "/opt/homebrew/opt/ffmpeg-full/bin/ffmpeg"
W, H = 2560, 1440
S = H / 1080  # overlay positions and sizes are in 1080p pixels
FONTS = Path(os.environ.get("FACTORIO_DATA", Path.home() / "Library/Application Support/Steam/steamapps/common/"
                            "Factorio/factorio.app/Contents/data")) / "core" / "fonts"
ORANGE = (255, 166, 39)
FADE = 0.3   # seconds each overlay takes to fade in and out
XF = 0.4     # seconds of cross-fade between shots
TRIM = 0.05  # seconds dropped at each end of a shot, clear of the black
RATE = "60000/1001"

NAMES = {
    "promethium-asteroid-chunk": "Promethium chunk", "metallic-asteroid-chunk": "Metallic chunk",
    "tungsten-ore": "Tungsten ore", "stone": "Stone", "holmium-ore": "Holmium ore", "bte-flurolite": "Flurolite",
    "uranium-ore": "Uranium ore", "iron-ore": "Iron ore", "copper-ore": "Copper ore", "steam": "Steam",
    "water": "Water", "lithium-brine": "Lithium brine", "fluorine": "Fluorine", "ammonia": "Ammonia",
    "nutrients": "Nutrients", "bioflux": "Bioflux", "calcite": "Calcite", "carbon": "Carbon",
    "biter-egg": "Biter egg", "yumako-seed": "Yumako seed", "yumako": "Yumako", "jellynut-seed": "Jellynut seed",
    "jellynut": "Jellynut", "pentapod-egg": "Pentapod egg", "agricultural-science-pack": "Agricultural",
    "carbonic-asteroid-chunk": "Carbonic chunk", "oxide-asteroid-chunk": "Oxide chunk", "ice": "Ice",
}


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


PROBE = ImageDraw.Draw(Image.new("RGBA", (1, 1)))


def caption(text):
    kicker, _, line = text.rpartition("|")
    lines = [l.strip() for l in line.split("//")]
    f, fk = font("SemiBold", 36), font("Bold", 22)
    tw = max(PROBE.textlength(l, font=f) for l in lines)
    kw = spaced_len(PROBE, kicker.upper(), fk, 4 * S) if kicker else 0
    pad_x, pad_y, bar = 26 * S, 14 * S, 6 * S
    kh = 30 * S if kicker else 0
    w, h = int(max(tw, kw) + 2 * pad_x + bar), int(f.size * 1.25 * len(lines) + kh + 2 * pad_y)
    m = int(24 * S)
    img = Image.new("RGBA", (w + 2 * m, h + 2 * m), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle((m, m, m + w, m + h), radius=6 * S, fill=(18, 18, 20, 196))
    d.rectangle((m, m, m + bar, m + h), fill=ORANGE + (255,))
    x = m + bar + pad_x
    if kicker:
        spaced(d, (x, m + pad_y - 2 * S), kicker.upper(), fk, ORANGE + (255,), 4 * S)
    for n, l in enumerate(lines):
        d.text((x, m + pad_y + kh - 4 * S + n * f.size * 1.25), l, font=f, fill=(255, 255, 255, 255))
    return shadowed(img, 12, 120)


def tag(text):
    f = font("Bold", 40)
    tw = spaced_len(PROBE, text.upper(), f, 8 * S)
    m = int(30 * S)
    img = Image.new("RGBA", (int(tw + 2 * m), int(f.size * 1.6 + 2 * m)), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    spaced(d, (m, m), text.upper(), f, (255, 255, 255, 255), 8 * S)
    y = m + f.size * 1.32
    d.rectangle((m, y, m + 56 * S, y + 4 * S), fill=ORANGE + (255,))
    return shadowed(img, 14, 200)


def title(text):
    """`Name|subtitle` or `Name|subtitle|second line`; the second line is orange."""
    name, _, subs = text.partition("|")
    subs = subs.split("|")
    f, fs = font("Bold", 96), font("SemiBold", 34)
    nw = spaced_len(PROBE, name.upper(), f, 14 * S)
    sw = max(PROBE.textlength(sub, font=fs) for sub in subs)
    m = int(40 * S)
    sub_h = fs.size * (1.6 + 1.3 * (len(subs) - 1))
    img = Image.new("RGBA", (int(max(nw, sw) + 2 * m + 30 * S), int(f.size * 1.2 + sub_h + 2 * m)), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rectangle((m, m + 18 * S, m + 8 * S, m + f.size * 1.2 + sub_h - fs.size * 0.3), fill=ORANGE + (255,))
    spaced(d, (m + 30 * S, m), name.upper(), f, (255, 255, 255, 255), 14 * S)
    for n, sub in enumerate(subs):
        d.text((m + 32 * S, m + f.size * 1.2 + n * fs.size * 1.3), sub, font=fs,
               fill=ORANGE + (255,) if n else (235, 235, 235, 255))
    return shadowed(img, 18, 230)


def chapter(text):
    f = font("Bold", 72)
    tw = PROBE.textlength(text, font=f)
    m = int(40 * S)
    img = Image.new("RGBA", (int(tw + 2 * m), int(f.size * 1.6 + 2 * m)), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.text((m, m), text, font=f, fill=(255, 255, 255, 255))
    y, cx = m + f.size * 1.38, img.width / 2
    d.rectangle((cx - 60 * S, y, cx + 60 * S, y + 5 * S), fill=ORANGE + (255,))
    return shadowed(img, 16, 160)


def icon(name, size):
    im = Image.open(ICONS / f"{name}.png").convert("RGBA")
    # The icon files hold mipmaps side by side at most; keep the first, largest square.
    if im.width > im.height:
        im = im.crop((0, 0, im.height, im.height))
    return im.resize((size, size), Image.LANCZOS)


def card(text):
    """A recipe card: kicker, title, then one row per recipe: `Label: a 1, b 2 > c 3, *d 5%`.
    `*` rings a product in orange (the new mineral)."""
    kicker, name, body = text.split("|")
    rows = []
    for r in body.split(";"):
        label, _, r = r.strip().rpartition(":") if ":" in r.split(">")[0] else ("", "", r.strip())
        ins, outs = (side.strip() for side in r.split(">"))

        def parse(side):
            items = []
            for it in side.split(","):
                n, c = it.strip().split()
                items.append((n.lstrip("*"), c, n.startswith("*")))
            return items
        rows.append((label.strip(), parse(ins), parse(outs)))
    fk, ft, fl = font("Bold", 20), font("Bold", 34), font("SemiBold", 24)
    fc, fn = font("Bold", 22), font("SemiBold", 17)
    ic, cell, gap, arrow = int(56 * S), int(92 * S), int(6 * S), int(52 * S)
    pad, bar = int(24 * S), int(6 * S)
    label_h = int(32 * S)
    row_h = int(ic + 30 * S)
    widths = [len(i) * cell + arrow + len(o) * cell for _, i, o in rows]
    head_h = int(26 * S + ft.size * 1.35)
    body_h = sum(row_h + (label_h if l else 0) for l, _, _ in rows) + gap * (len(rows) - 1)
    w = int(max(max(widths), PROBE.textlength(name, font=ft), spaced_len(PROBE, kicker.upper(), fk, 4 * S))
            + 2 * pad + bar)
    h = int(head_h + body_h + 2 * pad)
    m = int(24 * S)
    img = Image.new("RGBA", (w + 2 * m, h + 2 * m), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle((m, m, m + w, m + h), radius=6 * S, fill=(18, 18, 20, 212))
    d.rectangle((m, m, m + bar, m + h), fill=ORANGE + (255,))
    x0 = m + bar + pad
    spaced(d, (x0, m + pad - 6 * S), kicker.upper(), fk, ORANGE + (255,), 4 * S)
    d.text((x0, m + pad + 16 * S), name, font=ft, fill=(255, 255, 255, 255))
    y = m + pad + head_h
    for label, ins, outs in rows:
        if label:
            d.text((x0, y - 2 * S), label, font=fl, fill=(230, 230, 230, 255))
            y += label_h
        x = x0
        for side, items in ((0, ins), (1, outs)):
            for n, c, ring in items:
                cx = x + (cell - ic) // 2
                d.rounded_rectangle((cx - 4 * S, y - 4 * S, cx + ic + 4 * S, y + ic + 4 * S), radius=4 * S,
                                    fill=(52, 52, 56, 255), outline=ORANGE + (255,) if ring else None,
                                    width=int(3 * S) if ring else 0)
                img.alpha_composite(icon(n, ic), (int(cx), int(y)))
                tw = d.textlength(c, font=fc)
                tx, ty = cx + ic + 2 * S - tw, y + ic - fc.size * 0.95
                for ox, oy in ((-2, 0), (2, 0), (0, -2), (0, 2), (-1, -1), (1, 1), (-1, 1), (1, -1)):
                    d.text((tx + ox * S * 0.8, ty + oy * S * 0.8), c, font=fc, fill=(0, 0, 0, 255))
                d.text((tx, ty), c, font=fc, fill=(255, 255, 255, 255))
                nm = NAMES.get(n, n)
                nw = d.textlength(nm, font=fn)
                d.text((x + (cell - nw) / 2, y + ic + 6 * S), nm, font=fn,
                       fill=ORANGE + (255,) if ring else (200, 200, 200, 255))
                x += cell
            if side == 0:
                ay = y + ic / 2
                ax = x + 10 * S
                d.polygon([(ax, ay - 12 * S), (ax + arrow - 20 * S, ay), (ax, ay + 12 * S)], fill=(235, 235, 235, 255))
                x += arrow
        y += row_h + gap
    return shadowed(img, 12, 140)


def label(text):
    """A side label: `TITLE//line//line`, centred. `*word*` in a line is orange."""
    head, *subs = [t.strip() for t in text.split("//")]
    f, fs = font("Bold", 44), font("SemiBold", 28)
    hw = spaced_len(PROBE, head.upper(), f, 8 * S)
    sw = max([PROBE.textlength(l.replace("*", ""), font=fs) for l in subs] or [0])
    m = int(30 * S)
    w = int(max(hw, sw) + 2 * m)
    img = Image.new("RGBA", (w, int(f.size * 1.5 + 8 * S + fs.size * 1.3 * len(subs) + 2 * m)), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    spaced(d, ((w - hw) / 2, m), head.upper(), f, (255, 255, 255, 255), 8 * S)
    y = m + f.size * 1.32
    d.rectangle((w / 2 - 28 * S, y, w / 2 + 28 * S, y + 4 * S), fill=ORANGE + (255,))
    for n, line in enumerate(subs):
        x = (w - PROBE.textlength(line.replace("*", ""), font=fs)) / 2
        for k, part in enumerate(line.split("*")):
            colour = ORANGE + (255,) if k % 2 else (225, 225, 225, 255)
            d.text((x, y + 14 * S + n * fs.size * 1.3), part, font=fs, fill=colour)
            x += PROBE.textlength(part, font=fs)
    return shadowed(img, 14, 200)


def divider(y1, y2):
    """A thin orange line, fading out at both ends."""
    h, w = int((y2 - y1) * S), int(4 * S)
    img = Image.new("RGBA", (w, h), ORANGE + (255,))
    ramp = [min(255, int(255 * min(i, h - i) / (40 * S))) for i in range(h)]
    a = Image.new("L", (1, h))
    a.putdata(ramp)
    img.putalpha(a.resize((w, h)))
    return img


# The crusher's recipe picker as filmed (UI scale 1.75): first slot centre and slot pitch, in
# 1080p pixels, ten slots per row. Vanilla recipes come first, then Space Lab's.
PICKER = (644, 285, 70, 10)


def picker(text):
    """Rings the new recipes' slots in the recipe picker in orange: `vanilla new` counts."""
    vanilla, new = (int(v) for v in text.split())
    x0, y0, pitch, cols = PICKER
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    for n in range(vanilla, vanilla + new):
        cx, cy = (x0 + n % cols * pitch) * S, (y0 + n // cols * pitch) * S
        r = 33 * S
        d.rounded_rectangle((cx - r, cy - r, cx + r, cy + r), radius=6 * S, outline=ORANGE + (255,), width=int(4 * S))
    return img


HOLD = 3.5  # seconds the end of the credits stays still


def credits(name):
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
        colour = ORANGE + (255,) if kind == "head" else (255, 255, 255, 255)
        if sp:
            spaced(d, (x, y), text, fnt, colour, sp)
        else:
            d.text((x, y), text, font=fnt, fill=colour)
        last = y + fnt.size * 0.75
        y += step
    return shadowed(img, 12, 220), last


# ---------------------------------------------------------------------------------------------
# Stage 1: shots out of the take, joined with cross-fades.

def probe(path, entry):
    return subprocess.run(["ffprobe", "-v", "error", "-show_entries", entry, "-of", "csv=p=0", str(path)],
                          capture_output=True, text=True, check=True).stdout.strip()


def shot_names():
    text = (HERE / "director" / "shots.lua").read_text()
    return re.findall(r'\{name = "([^"]+)"', text)


# Shots filmed on their own take and spliced in: shot name -> take file. They were recorded with
# HIDE_TOP (record.sh), so their frame has no platform panel and needs no crop.
INSERTS = {"safe": "safe.mov"}


def blacks(take):
    cache = OUT / f"{take.stem}.blacks.txt"
    if not cache.exists() or cache.stat().st_mtime < take.stat().st_mtime:
        r = subprocess.run([FF, "-i", str(take), "-vf", "crop=1500:900:0:180,blackdetect=d=0.3:pix_th=0.12:pic_th=0.97",
                            "-an", "-f", "null", "-"], capture_output=True, text=True)
        cache.write_text("\n".join(re.findall(r"black_start:[0-9.]+ black_end:[0-9.]+", r.stderr)))
    b = [tuple(float(v) for v in re.findall(r"[0-9.]+", l)) for l in cache.read_text().splitlines()]
    return [(b[i][1] + TRIM, b[i + 1][0] - TRIM) for i in range(len(b) - 1)]


def find_shots(take):
    """Shot (take file, start, end) for every shot: the gaps between the director's black frames.
    The platform's speed panel stays over the black, so only the rest of the frame is tested."""
    names = shot_names()
    main = [n for n in names if n not in INSERTS]
    shots = blacks(take)
    assert len(shots) == len(main), f"{len(shots)} shots found, {len(main)} in shots.lua"
    found = {n: (take, *ab) for n, ab in zip(main, shots)}
    for n, f in INSERTS.items():
        (a, b), = blacks(OUT / f)
        found[n] = (OUT / f, a, b)
    return found, names


def stage1(take):
    shots, names = find_shots(take)
    out = OUT / "stage1.mov"
    starts, at = {}, 0.0
    for i, n in enumerate(names):
        starts[n] = at
        at += shots[n][2] - shots[n][1] - XF
    total = at + XF
    if out.exists() and all(out.stat().st_mtime > p.stat().st_mtime for p in
                            [take, HERE / "director" / "shots.lua", *(OUT / f for f in INSERTS.values())]):
        return starts, total
    args, chains = [], []
    for i, n in enumerate(names):
        src, a, b = shots[n]
        args += ["-ss", f"{a:.3f}", "-t", f"{b - a:.3f}", "-i", str(src)]
        # The demo platforms' panel (top right, about 105 px tall) cannot be hidden in game: a
        # centred 90% crop cuts it away. Stargazer's shots keep their panel (route and speed).
        crop = "" if n.startswith(("ship", "outro")) or n in INSERTS else "crop=1728:972:96:108,scale=1920:1080:flags=lanczos,"
        chains.append(f"[{i}:v]{crop}fps={RATE},settb=1/60000,setpts=PTS-STARTPTS,format=yuv420p[v{i}]")
        chains.append(f"[{i}:a]aresample=48000,asetpts=PTS-STARTPTS[a{i}]")
    pv, pa = "[v0]", "[a0]"
    acc = shots[names[0]][2] - shots[names[0]][1]
    for i in range(1, len(names)):
        chains.append(f"{pv}[v{i}]xfade=transition=fade:duration={XF}:offset={acc - XF:.3f}[x{i}]")
        chains.append(f"{pa}[a{i}]acrossfade=d={XF}[y{i}]")
        pv, pa = f"[x{i}]", f"[y{i}]"
        acc += shots[names[i]][2] - shots[names[i]][1] - XF
    chains.append(f"{pv}fade=t=in:st=0:d=1.5,fade=t=out:st={total - 2:.3f}:d=2[vo]")
    chains.append(f"{pa}afade=t=in:st=0:d=2,afade=t=out:st={total - 3:.3f}:d=3[ao]")
    subprocess.run([FF, "-loglevel", "error", "-y", *args, "-filter_complex", ";".join(chains),
                    "-map", "[vo]", "-map", "[ao]", "-c:v", "h264_videotoolbox", "-b:v", "80M", "-profile:v", "high",
                    "-c:a", "pcm_s16le", str(out)], check=True)
    return starts, total


# ---------------------------------------------------------------------------------------------
# Stage 2: overlays.

def read_overlays(starts, total):
    def when(v):
        m = re.match(r"(.+?)([+-][0-9.]+)?$", v)
        base, off = m.group(1), float(m.group(2) or 0)
        if base == "end":
            return total + off
        if base in starts:
            return starts[base] + off
        return float(v)
    items = []
    for line in (HERE / "overlays.txt").read_text().splitlines():
        if not line.strip() or line.startswith("#"):
            continue
        start, end, kind, place, *text = line.split()
        items.append({"start": round(when(start), 3), "end": round(when(end), 3), "kind": kind, "place": place,
                      "text": " ".join(text)})
    return items


def layout(item, i):
    """Renders one overlay and returns its PNG and ffmpeg overlay position (x, y expressions)."""
    kind, place = item["kind"], item["place"]
    rise = f"{14 * S:.1f}*pow(max(0,1-(t-{item['start']})/{FADE * 1.6}),2)"
    if kind == "credits":
        img, anchor = credits(item["text"])
        x = f"{W * 2 / 3 + (W / 3 - img.width) / 2:.1f}"
        stop = H / 2 - anchor
        move = item["end"] - HOLD - item["start"]
        y = f"max({stop:.1f},{H:.1f}-(t-{item['start']})*{(H - stop) / move:.3f})"
    elif kind in ("label", "divider"):
        # Placed by its centre (label) or line (divider), given in 1080p pixels: `x,y` or `x,y1,y2`.
        v = [float(n) for n in place.split(",")]
        img = label(item["text"]) if kind == "label" else divider(v[1], v[2])
        cy = v[1] * S + img.height / 2 if kind == "divider" else v[1] * S
        x, y = f"{v[0] * S - img.width / 2:.1f}", f"{cy - img.height / 2:.1f}"
    elif kind == "picker":
        img = picker(item["text"])
        x, y = "0", "0"
    elif kind == "scrim":
        img = Image.new("RGBA", (int(W / 3 + 200 * S), H), (0, 0, 0, 0))
        ramp = Image.linear_gradient("L").rotate(90, expand=True).resize((img.width, H))
        img.putalpha(ramp.point(lambda v: v * 150 // 255))
        x, y = f"{W - img.width}", "0"
    else:
        img = {"caption": caption, "tag": tag, "title": title, "chapter": chapter, "card": card}[kind](item["text"])
        w, h = img.size
        if place == "bottom":
            x, y = f"{(W - w) / 2:.1f}", f"{H - 70 * S - h:.1f}+{rise}"
        elif place == "right":
            # Cards: centred in the right part of the frame, the featured machine is a third across.
            x, y = f"{min(W - 30 * S - w, W * 0.71 - w / 2):.1f}", f"{H * 0.40 - h / 2:.1f}+{rise}"
        elif place == "top":
            # Cards over the isolated scenes: centred at the top, above the scene.
            x, y = f"{(W - w) / 2:.1f}", f"{16 * S:.1f}+{rise}"
        elif place == "center":
            x, y = f"{(W - w) / 2:.1f}", f"{(H - h) / 2:.1f}+{rise}"
        elif place == "top-left":
            x, y = f"{40 * S:.1f}", f"{34 * S:.1f}"
        if kind == "title":
            x, y = f"{70 * S:.1f}", f"{H - 90 * S - h:.1f}+{rise}"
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
        out = OUT / "spacelab-demo-1440p.mp4"
        span = []
        enc = ["-c:v", "libx264", "-preset", "slow", "-crf", "15", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a",
               "320k", "-movflags", "+faststart"]
    subprocess.run([FF, "-loglevel", "error", "-y", *args, "-filter_complex", ";".join(chains), "-map", last,
                    "-map", "0:a", *span, *enc, str(out)], check=True)
    print(out)


def main():
    take = OUT / f"{sys.argv[1] if len(sys.argv) > 1 else 'take'}.mov"
    starts, total = stage1(take)
    items = read_overlays(starts, total)
    for n, t in starts.items():
        print(f"{t:7.2f}  {n}")
    print(f"total {total:.2f}")
    if len(sys.argv) > 3:
        stage2(OUT / "stage1.mov", items, float(sys.argv[2]), float(sys.argv[3]))
    else:
        stage2(OUT / "stage1.mov", items)


if __name__ == "__main__":
    main()
