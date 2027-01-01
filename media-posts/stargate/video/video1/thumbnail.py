#!/usr/bin/env python3
"""Builds the YouTube thumbnail (thumbnail.jpg, 1280x720) from a frame of the stage 1 edit.

The frame at 1:44.6 shows the train and the Spidertron waiting at the Nauvis gate. The portal gets an
extra glow, the left side is darkened, and the title goes there in the video's own caption style.
Needs Pillow (see stage2.py) and ffmpeg. ../video2/thumbnail.py uses `finish` too.

    ./thumbnail.py
"""
import subprocess
from pathlib import Path

from PIL import Image, ImageDraw, ImageChops, ImageEnhance, ImageFilter, ImageFont

HERE = Path(__file__).resolve().parent
OUT = HERE.parents[2] / "video-demo-output" / "stargate"
FRAME = OUT / "thumb" / "frame.png"
AT = 104.6
FONTS = Path.home() / "Library/Application Support/Steam/steamapps/common/Factorio/factorio.app/Contents/data/core/fonts"
ORANGE = (255, 166, 39)  # the video's caption accent


def spaced(draw, xy, text, f, fill, spacing):
    x, y = xy
    for c in text:
        draw.text((x, y), c, font=f, fill=fill)
        x += draw.textlength(c, font=f) + spacing
    return x - spacing


def title_layer(size, lines):
    """The video's title style: Titillium Web, letter-spaced white capitals beside an orange bar,
    with a soft dark glow underneath (stage2.py's `title`)."""
    layer = Image.new("RGBA", size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    big, sub = ImageFont.truetype(str(FONTS / "TitilliumWeb-Bold.ttf"), 104), \
        ImageFont.truetype(str(FONTS / "TitilliumWeb-Bold.ttf"), 60)
    # The tagline first and the title under it, centred vertically with equal gaps above the
    # tagline's capitals and below the title's: YouTube covers the top of a thumbnail with the video
    # title in end-screen cards, and embedded players cover the bottom with their controls.
    cap_top, gap = sub.getbbox("E")[1], len(lines) * 74 + 20
    height = gap + big.getbbox("E")[3] - cap_top
    x, y = 70, (size[1] - height) / 2 - cap_top
    for n, line in enumerate(lines):
        spaced(d, (x + 42, y + n * 74), line, sub, (255, 255, 255, 255) if n else ORANGE + (255,), 5)
    spaced(d, (x + 38, y + gap), "STARGATE", big, (255, 255, 255, 255), 9)
    d.rectangle((x, y + cap_top, x + 12, y + cap_top + height), fill=ORANGE + (255,))
    a = layer.getchannel("A").filter(ImageFilter.GaussianBlur(16))
    shadow = Image.new("RGBA", size, (0, 0, 0, 0))
    shadow.putalpha(a.point(lambda v: min(255, v * 2)))
    shadow.alpha_composite(layer)
    return shadow


def finish(img, lines, path, dark=150, reach=1.33, light=1.0):
    """Adds the portal's glow (`light` is its strength), the dark left side (`dark` of 255 at the edge, and none at `reach` widths),
    and the title to a 1280x720 picture."""
    img = ImageEnhance.Contrast(ImageEnhance.Color(img).enhance(1.25)).enhance(1.1)

    # Portal glow: the bright blue of the veil, blurred wide and added back.
    px = img.load()
    mask = Image.new("L", img.size, 0)
    mp = mask.load()
    for y in range(img.height):
        for x in range(img.width):
            r, g, b = px[x, y]
            if b > 170 and b > r + 80:
                mp[x, y] = 255
    glow = Image.new("RGB", img.size, (40, 150, 255))
    for radius, strength in ((80, 0.9), (22, 0.6)):
        a = mask.filter(ImageFilter.GaussianBlur(radius)).point(lambda v: int(v * strength * light))
        img = ImageChops.add(img, Image.composite(glow, Image.new("RGB", img.size), a))

    # Darken the left side, where the text goes, and the corners.
    shade = Image.linear_gradient("L").rotate(90, expand=True).resize(img.size)  # dark on the left
    shade = shade.point(lambda v: 255 - min(255, int(v / reach)))
    img = Image.composite(Image.new("RGB", img.size, (0, 0, 0)), img, shade.point(lambda v: v * dark // 255))
    vig = Image.new("L", img.size, 0)
    ImageDraw.Draw(vig).ellipse((-150, -200, img.width + 150, img.height + 200), fill=255)
    vig = vig.filter(ImageFilter.GaussianBlur(110))
    img = Image.composite(img, Image.new("RGB", img.size, (0, 0, 0)), vig.point(lambda v: 90 + v * 165 // 255))

    img = img.convert("RGBA")
    img.alpha_composite(title_layer(img.size, lines))
    img = img.convert("RGB")
    img.save(path, quality=92)
    print(path)


def main():
    FRAME.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-ss", str(AT), "-i", str(OUT / "stage1" / "journey.mov"),
                    "-frames:v", "1", str(FRAME)], check=True)
    img = Image.open(FRAME).convert("RGB").crop((60, 20, 1180, 650)).resize((1280, 720), Image.LANCZOS)
    finish(img, ["YES, EVEN", "TRAINS AND", "SPIDERTRONS"], HERE / "thumbnail.jpg")


if __name__ == "__main__":
    main()
