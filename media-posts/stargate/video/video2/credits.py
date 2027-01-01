"""The closing titles: draws credits.md, which uses a small part of Markdown.

    # Large title        ## Heading        ### Small heading        - List item
    **highlighted**      [name](https://github.com/name), with the icon of the site before the name

A line stays a line, as in a comment on GitHub, and a long one wraps. ICONS lists the sites. Links to others have no icon.
"""
import re

from PIL import Image, ImageDraw

import stage2

TOKEN = re.compile(r"\*\*(?P<bold>.+?)\*\*|\[(?P<name>[^\]]+)\]\((?P<url>[^)\s]+)\)")
WHITE = (255, 255, 255, 255)
ICONS = {  # drawn in white; the last one is the game's own icon
    "https://github.com/": "github-mark-white.png",
    "https://www.reddit.com/": "reddit-white.png",
    "https://www.youtube.com/": "youtube-white.png",
    "https://mods.factorio.com/": stage2.FONTS.parent / "graphics" / "factorio.png",
}
LEVELS = {"# ": "title", "## ": "head", "### ": "small", "- ": "item"}


def white(path, size):
    """An icon as a white shape, without the half transparent shadow of the game's icon."""
    shape = Image.open(path).convert("RGBA").getchannel("A").point(lambda a: max(0, a - 160) * 255 // 95)
    shape = shape.crop(shape.getbbox())
    scale = size / max(shape.size)
    shape = shape.resize((round(shape.width * scale), round(shape.height * scale)), Image.LANCZOS)
    icon = Image.new("RGBA", (size, size), WHITE[:3] + (0,))
    icon.paste(WHITE, ((size - shape.width) // 2, (size - shape.height) // 2), shape)
    return icon


def words(text, size):
    """The words of a line as (text, font, color, icon). A word keeps the space after it."""
    plain, bold = stage2.font("SemiBold", size), stage2.font("Bold", size)
    found, at = [], 0
    for m in [*TOKEN.finditer(text), None]:
        found += [(w, plain, WHITE, None) for w in re.findall(r"\S+\s*|\s+", text[at:m.start() if m else None])]
        if m and m["bold"]:
            found += [(w, bold, stage2.ORANGE + (255,), None) for w in re.findall(r"\S+\s*", m["bold"])]
        elif m:
            found.append((m["name"], plain, WHITE, next((i for site, i in ICONS.items() if m["url"].startswith(site)), None)))
        at = m.end() if m else at
    for w, *_ in found:
        if re.search(r"\*\*|\]\(|\[/?[\w-]+\]", w):
            raise SystemExit(f"credits.md: unknown markup in: {text}")
    return found


def wide(word):
    text, font, _, icon = word
    return font.getlength(text) + (font.size * 1.2 if icon else 0)


def wrapped(text, size, width):
    lines = [[]]
    for word in words(text, size):
        # Punctuation after a highlight or a link stays on its line.
        if lines[-1] and word[0][0].isalnum() and sum(map(wide, lines[-1])) + word[1].getlength(word[0].rstrip()) > width:
            lines.append([])
        lines[-1].append(word)
    return lines


def image(name):
    """Returns the picture and the height of its last line, where the scrolling stops."""
    width, m, s = int(stage2.W / 3 - 60 * stage2.S), int(30 * stage2.S), stage2.S
    rows, block = [], []  # a row: kind, its words, the height it takes, and for a list its left edge

    def close():
        # A list is centered as a whole, and its items are aligned at the left.
        dots = 26 * s if any(r[0] == "item" and not r[1][0][3] for r in block) else 0
        left = (width - max((sum(map(wide, r[1])) for r in block), default=0) + dots) / 2
        rows.extend((*r, left) for r in block)
        block.clear()

    for line in (stage2.HERE / name).read_text().splitlines():
        mark = re.match(r"#{1,3} |- ", line)
        kind = LEVELS[mark[0]] if mark else "line" if line.strip() else "gap"
        text = line[mark.end():] if mark else line
        if kind != "item":
            close()
        if kind == "item":
            for n, l in enumerate(wrapped(text, 30, width - 26 * s)):
                block.append(("item" if n == 0 else "more", l, 42 * s))
        elif kind == "line":
            rows += [("line", l, 42 * s, None) for l in wrapped(text, 30, width)]
        elif kind == "gap":
            rows.append(("gap", [], 27 * s, None))
        else:
            size = {"title": 64, "head": 24, "small": 22}[kind]
            rows.append((kind, text.upper(), {"title": 90, "head": 41, "small": 36}[kind] * s, size))
    close()
    img = Image.new("RGBA", (width + 2 * m, int(sum(r[2] for r in rows) + 2 * m)), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    y, last = m, m
    for kind, content, step, extra in rows:
        if kind in ("title", "head", "small"):
            size, gap = extra, {"title": 12, "head": 5, "small": 4}[kind] * s
            while stage2.text_size(d, content, font := stage2.font("Bold", size), gap)[0] > width:
                size, gap = size - 2, gap * 0.95
            x = m + (width - stage2.text_size(d, content, font, gap)[0]) / 2
            stage2.spaced(d, (x, y), content, font, WHITE if kind == "title" else stage2.ORANGE + (255,), gap)
            last = y + font.size * 0.75
        elif kind != "gap":
            x = m + (extra if extra is not None else (width - sum(map(wide, content))) / 2)
            base = y + content[0][1].getmetrics()[0]
            if kind == "item" and not content[0][3]:  # an icon replaces the dot
                r = 4 * s
                d.ellipse((x - 20 * s - r, base - 10 * s - r, x - 20 * s + r, base - 10 * s + r), fill=stage2.ORANGE + (255,))
            for word in content:
                text, font, color, icon = word
                if icon:
                    size = round(font.size * 0.95)
                    img.alpha_composite(white(stage2.HERE / icon, size), (round(x), round(base - font.size * 0.34 - size / 2)))
                d.text((x + wide(word) - font.getlength(text), base), text, font=font, fill=color, anchor="ls")
                x += wide(word)
            last = y + 30 * s * 0.75
        y += step
    return stage2.shadowed(img, 12, 220), last
