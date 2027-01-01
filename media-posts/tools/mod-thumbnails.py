#!/usr/bin/env python3
"""Thumbnails in the style of the Stargate video thumbnail: Titillium Web Bold, letter-spaced white
capitals, an orange accent bar, and a soft dark glow under the text.

- Space Lab YouTube thumbnail (1280x720): spacelab/video/thumbnail.jpg
- Warp Drive YouTube thumbnail (1280x720): warp-drive/video/thumbnail.jpg (the shockwave rings of the first jump)
- Mod Portal thumbnails (144x144, packaged as <mod>/thumbnail.png): Space Lab, Warp Drive, and Stargate
- Small video thumbnails for forum and Reddit posts (416x234, thumbnail-small.jpg beside each thumbnail): each
  YouTube thumbnail reduced, with a play button over it, so it reads as a link to the video

Frames come from the git-ignored video-demo-output/: the Space Lab v3 edit, and for the Space Lab and
Stargate Mod Portal thumbnails screenshots (../warp-drive/mod-portal/screenshots/screenshots.sh and
../stargate/mod-portal/screenshots/screenshots.sh). The Warp Drive's is recorded from its emulator page (portal_warp).
The recordings and screenshots were deleted in December 2026, so only `small` works without making them
again. The finished thumbnails are in git.
Needs ffmpeg and Pillow (python3 -m venv ../video-demo-output/venv && ../video-demo-output/venv/bin/pip install pillow):

    ../video-demo-output/venv/bin/python mod-thumbnails.py          all of them
    ../video-demo-output/venv/bin/python mod-thumbnails.py small    only the small video thumbnails
    ../video-demo-output/venv/bin/python mod-thumbnails.py warp     the Warp Drive thumbnails
    ../video-demo-output/venv/bin/python mod-thumbnails.py portal   only the Warp Drive and Space Lab Mod Portal thumbnails
    ../video-demo-output/venv/bin/python mod-thumbnails.py stargate only the Stargate Mod Portal thumbnail
"""
import sys
import subprocess
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageEnhance, ImageFilter, ImageFont

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
OUT = HERE.parent / "video-demo-output"
(OUT / "thumbs").mkdir(parents=True, exist_ok=True)
FF = "/opt/homebrew/opt/ffmpeg-full/bin/ffmpeg"
FONTS = Path.home() / "Library/Application Support/Steam/steamapps/common/Factorio/factorio.app/Contents/data/core/fonts"
ORANGE = (255, 166, 39)
AQUA = (64, 224, 255)


def font(size):
    return ImageFont.truetype(str(FONTS / "TitilliumWeb-Bold.ttf"), size)


def spaced(draw, xy, text, f, fill, spacing):
    x, y = xy
    for c in text:
        draw.text((x, y), c, font=f, fill=fill)
        x += draw.textlength(c, font=f) + spacing
    return x - spacing


def spaced_len(text, f, spacing):
    d = ImageDraw.Draw(Image.new("RGBA", (1, 1)))
    return sum(d.textlength(c, font=f) for c in text) + spacing * (len(text) - 1)


def glowed(layer, radius, gain=2):
    a = layer.getchannel("A").filter(ImageFilter.GaussianBlur(radius))
    shadow = Image.new("RGBA", layer.size, (0, 0, 0, 0))
    shadow.putalpha(a.point(lambda v: min(255, v * gain)))
    shadow.alpha_composite(layer)
    return shadow


def frame(video, at, name):
    path = OUT / "thumbs" / name
    subprocess.run([FF, "-loglevel", "error", "-y", "-ss", str(at), "-i", str(video), "-frames:v", "1",
                    "-update", "1", str(path)], check=True)
    return Image.open(path).convert("RGB")


def glow(img, test, colour, passes=((70, 0.8), (20, 0.5))):
    """Adds a wide soft glow of `colour` around pixels where test(r, g, b) holds."""
    px = img.load()
    mask = Image.new("L", img.size, 0)
    mp = mask.load()
    for y in range(img.height):
        for x in range(img.width):
            if test(*px[x, y]):
                mp[x, y] = 255
    tint = Image.new("RGB", img.size, colour)
    for radius, strength in passes:
        a = mask.filter(ImageFilter.GaussianBlur(radius)).point(lambda v: int(v * strength))
        img = ImageChops.add(img, Image.composite(tint, Image.new("RGB", img.size), a))
    return img


def vignette(img, inner=90):
    vig = Image.new("L", img.size, 0)
    w, h = img.size
    ImageDraw.Draw(vig).ellipse((-w * 0.12, -h * 0.28, w * 1.12, h * 1.28), fill=255)
    vig = vig.filter(ImageFilter.GaussianBlur(w / 12))
    return Image.composite(img, Image.new("RGB", img.size), vig.point(lambda v: inner + v * (255 - inner) // 255))


def warm_vats(r, g, b):
    return r > 200 and g > 150 and b < 140


def title_block(d, title, lines, big, sub, step, sp, x=70):
    """The YouTube text block: the three tagline lines (the first in orange), then the big title
    under them, beside an orange bar. The block is centred vertically, with equal gaps above the
    tagline's capitals and below the title's: YouTube covers the top of a thumbnail with the video
    title in end-screen cards, and embedded players cover the bottom with their controls."""
    cap_top = font(sub).getbbox("E")[1]
    gap = len(lines) * step + 20
    height = gap + font(big).getbbox("E")[3] - cap_top
    y = (720 - height) / 2 - cap_top
    for n, line in enumerate(lines):
        spaced(d, (x + 42, y + n * step), line, font(sub), (ORANGE if n == 0 else (255, 255, 255)) + (255,), 5)
    spaced(d, (x + 38, y + gap), title, font(big), (255, 255, 255, 255), sp)
    d.rectangle((x, y + cap_top, x + 12, y + cap_top + height), fill=ORANGE + (255,))


def youtube_spacelab():
    img = frame(OUT / "spacelab" / "v3" / "stage1.mov", 4, "spacelab-hero.png")
    img = img.crop((212, 110, 1312, 729)).resize((1280, 720), Image.LANCZOS)
    img = ImageEnhance.Contrast(ImageEnhance.Color(img).enhance(1.25)).enhance(1.1)
    img = glow(img, warm_vats, (255, 170, 60))
    shade = Image.linear_gradient("L").rotate(90, expand=True).resize(img.size)
    shade = shade.point(lambda v: 255 - min(255, int(v * 0.75)))
    img = Image.composite(Image.new("RGB", img.size), img, shade.point(lambda v: v * 170 // 255))
    img = vignette(img).convert("RGBA")

    layer = Image.new("RGBA", img.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    title_block(d, "SPACE LAB", ["EVERY SCIENCE", "PACK FROM", "ASTEROIDS"], 104, 60, 74, 9)
    img.alpha_composite(glowed(layer, 16))
    out = ROOT / "media-posts" / "spacelab" / "video" / "thumbnail.jpg"
    img.convert("RGB").save(out, quality=92)
    print(out)


def arcs(r, g, b):
    return b > 200 and g > 170 and r > 140


def youtube_warp():
    """The shockwave rings sweeping the asteroids aside as warp engages for the first jump (take 12), text on the right."""
    img = frame(OUT / "warp-drive" / "v2" / "stage1.mov", 74.206, "warp-drive-hero.png")
    # Clear of the surface list (left) and the platform panel (top right).
    img = img.crop((330, 186, 1920, 1080)).resize((1280, 720), Image.LANCZOS)
    img = ImageEnhance.Contrast(ImageEnhance.Color(img).enhance(1.3)).enhance(1.12)
    # The layout of the Space Lab and Stargate thumbnails: the text block on the left over a
    # darkened side, the drive and its rings to the right of it.
    shade = Image.linear_gradient("L").rotate(90, expand=True).resize(img.size)
    shade = shade.point(lambda v: 255 - min(255, int(v * 1.6)))
    img = Image.composite(Image.new("RGB", img.size), img, shade.point(lambda v: v * 200 // 255))
    img = vignette(img).convert("RGBA")

    layer = Image.new("RGBA", img.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    title_block(d, "WARP DRIVE", ["12,500 KM/S", "THROUGH", "SUBSPACE"], 104, 60, 74, 9)
    img.alpha_composite(glowed(layer, 16))
    out = ROOT / "media-posts" / "warp-drive" / "video" / "thumbnail.jpg"
    img.convert("RGB").save(out, quality=92)
    print(out)


def portal(img, box, title, out, test=None, colour=None, size=120):
    """A 144x144 Mod Portal thumbnail, drawn at 576 px and reduced so the title stays sharp."""
    s = 576
    img = img.crop(box).resize((s, s), Image.LANCZOS)
    img = ImageEnhance.Contrast(ImageEnhance.Color(img).enhance(1.3)).enhance(1.12)
    if test:
        img = glow(img, test, colour, ((40, 0.8), (12, 0.5)))
    # Darken the bottom, where the title goes.
    top = 110 - 60 * title.count("\n")
    ramp = Image.linear_gradient("L").resize((s, s)).point(lambda v: max(0, (v - top) * 255 // (255 - top)))
    img = Image.composite(Image.new("RGB", img.size), img, ramp.point(lambda v: v * 215 // 255))
    img = vignette(img, 120).convert("RGBA")

    layer = Image.new("RGBA", img.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    # One line, or several stacked lines at the size the longest one allows (capped by size).
    lines = title.split("\n")
    sp = 10
    while max(spaced_len(t, font(size), sp) for t in lines) > s - 56:
        size -= 2
    f = font(size)
    for n, t in enumerate(lines):
        tw = spaced_len(t, f, sp)
        y = s - 58 - size * 1.38 - (len(lines) - 1 - n) * size * 1.05
        spaced(d, ((s - tw) / 2, y), t, f, (255, 255, 255, 255), sp)
    d.rectangle((s / 2 - 70, s - 44, s / 2 + 70, s - 30), fill=ORANGE + (255,))
    img.alpha_composite(glowed(layer, 10, 3))
    img.convert("RGB").resize((144, 144), Image.LANCZOS).save(out)
    img.convert("RGB").save(OUT / "thumbs" / (out.parent.name + "-576.png"))
    print(out)


def portal_warp(box=(90, 10, 550, 470), out=None):
    """The drive as warp starts, with an arc from every spike and the blue ring, recorded from the emulator
    at full resolution (the README GIF is half that, with few colors). To record it again, serve the repository root and run in tools/sprites:
    node gif.mjs warp-drive --showcase=mod --variants=warp --step=1 --area=-5,-6.2,5,3.8 --scale=1 --still=20
      --server=http://127.0.0.1:8765 --out=../../media-posts/video-demo-output/buildings The title is left-aligned in two lines at the Stargate title's size, with
    a vertical orange bar beside it as in the YouTube thumbnails, over a light shade in the
    lower-left corner only."""
    s = 576
    img = Image.open(OUT / "buildings" / "warp-drive-warp.png").convert("RGB").crop(box).resize((s, s), Image.LANCZOS)
    img = ImageEnhance.Contrast(ImageEnhance.Color(img).enhance(1.3)).enhance(1.12)
    corner = Image.new("L", (s, s), 0)
    ImageDraw.Draw(corner).ellipse((-260, 250, 380, 820), fill=150)
    img = Image.composite(Image.new("RGB", img.size), img, corner.filter(ImageFilter.GaussianBlur(70)))
    img = vignette(img, 120).convert("RGBA")

    layer = Image.new("RGBA", img.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    f, x, y = font(98), 62, 318
    spaced(d, (x, y), "WARP", f, (255, 255, 255, 255), 10)
    spaced(d, (x, y + 103), "DRIVE", f, (255, 255, 255, 255), 10)
    d.rectangle((30, y + 34, 44, y + 103 + 122), fill=ORANGE + (255,))
    img.alpha_composite(glowed(layer, 10, 3))
    out = out or ROOT / "warp-drive" / "thumbnail.png"
    img.convert("RGB").resize((144, 144), Image.LANCZOS).filter(ImageFilter.UnsharpMask(0.6, 60, 0)).save(out)
    img.convert("RGB").save(OUT / "thumbs" / (out.parent.name + "-576.png"))
    print(out)


# Each video's folder, and where the play button sits (fraction of width and height): over the picture, clear of the title.
PLAY_AT = {"warp-drive/video": (0.72, 0.5), "spacelab/video": (0.73, 0.5), "stargate/video/video1": (0.8, 0.5),
           "stargate/video/video2": (0.75, 0.5)}


def small(folder):
    """The YouTube thumbnail at 416x234 with a YouTube-style play button, drawn at 4x and reduced."""
    k, w, h = 4, 416, 234
    src = HERE.parent / folder / "thumbnail.jpg"
    img = Image.open(src).convert("RGB").resize((w * k, h * k), Image.LANCZOS)
    img = img.convert("RGBA")
    bw, bh = 68 * k, 48 * k
    fx, fy = PLAY_AT[folder]
    x0, y0 = int(w * k * fx - bw / 2), int(h * k * fy - bh / 2)
    button = Image.new("RGBA", img.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(button)
    d.rounded_rectangle((x0, y0, x0 + bw, y0 + bh), radius=12 * k, fill=(230, 33, 23, 235))
    cx, cy, t = x0 + bw / 2 + 2 * k, y0 + bh / 2, 11 * k
    d.polygon([(cx - t, cy - t * 1.15), (cx - t, cy + t * 1.15), (cx + t * 1.25, cy)], fill=(255, 255, 255, 255))
    img.alpha_composite(glowed(button, 6 * k, 1))
    out = src.parent / "thumbnail-small.jpg"
    img.convert("RGB").resize((w, h), Image.LANCZOS).save(out, quality=90)
    print(out)


def portal_stargate():
    gate = Image.open(OUT / "stargate" / "screenshots" / "thumbnail.png").convert("RGB")
    portal(gate, (0, 0, gate.width, gate.height), "STARGATE", ROOT / "stargate" / "thumbnail.png",
           lambda r, g, b: b > 170 and b > r + 80, (40, 150, 255))


def portal_spacelab():
    """A working hall of the ship in the Space Lab video (../warp-drive/mod-portal/screenshots/screenshots.sh)."""
    halls = Image.open(OUT / "buildings" / "halls-close.png").convert("RGB")
    portal(halls, (293, 0, 913, 620), "SPACE LAB", ROOT / "spacelab" / "thumbnail.png", warm_vats, (255, 170, 60))


def main():
    if sys.argv[1:] == ["portal"]:
        portal_warp()
        portal_spacelab()
        return
    if sys.argv[1:] == ["stargate"]:
        portal_stargate()
        return
    if sys.argv[1:] == ["warp"]:
        youtube_warp()
        small("warp-drive/video")
        portal_warp()
        return
    for folder in PLAY_AT:
        small(folder)
    if sys.argv[1:] == ["small"]:
        return
    youtube_spacelab()
    portal_spacelab()
    portal_stargate()
    portal_warp()


if __name__ == "__main__":
    main()
