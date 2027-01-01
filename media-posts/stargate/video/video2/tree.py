"""The research trees between the stories, drawn with the graphics of the game's technology screen.

draft.py asks for a tree's layers and draws them over the picture. The heading and the descriptions are in overlays.txt,
separated by "|". The names come from the mod's locale. All positions are in 1080p pixels, and are converted
to the size of the picture, which draft.py sets in stage2.py before it imports this file.
"""
import os
import re
from dataclasses import dataclass
from functools import lru_cache
from pathlib import Path

from PIL import Image, ImageDraw

import stage2

ROOT = Path(__file__).resolve().parents[4]
DATA = Path(os.environ.get("FACTORIO_DATA", stage2.FONTS.parents[1]))
CHIME = DATA / "core/sound/research-completed.ogg"
LOCALE = ROOT / "stargate/locale/en/strings.cfg"
ART = ROOT / "stargate/graphics/technology"
GATE = ART / "stargate.png"
# The packs of each tier in stargate/prototypes/technologies.lua. A technology also uses the packs of the tiers before its own.
PACKS = (("automation", "logistic", "chemical", "production", "utility", "space", "metallurgic", "electromagnetic"),
         ("agricultural", "cryogenic"), ("promethium",))
TREE = 0.8  # seconds into the transition, when the window appears
LATER = {"upgrades": 1.2}  # seconds that a tree waits for the picture behind it to get dark
RESEARCH = 1.6  # seconds a technology takes

S = stage2.S
K = 2.75 * S  # the size of a slot, compared with the game at 100%
W, H = round(72 * K), round(100 * K)
WINDOW, GRAPH = (tuple(round(v * S) for v in box) for box in ((130, 175, 1790, 1045), (150, 243, 1770, 1025)))
AVAILABLE, UNAVAILABLE, RESEARCHED = 136, 170, 187  # the rows of the slots' colors in gui-new.png


@dataclass
class Tech:
    name: str
    at: tuple  # the left top corner of its slot
    icons: tuple  # as in technologies.lua: file, size, and shift in a frame of 128 pixels
    done: float = None  # the second its research ends, or None if it is researched before
    tier: int = 1
    needs: tuple = ()  # numbers of technologies in the same tree. Others are above the window: "up"
    width: int = 540  # room for its texts

    def __post_init__(self):
        self.at, self.width = tuple(round(v * S) for v in self.at), self.width * S


def corner(file):
    """The gate with a small icon in its left bottom corner."""
    return (GATE, 128, (0, 0)), (DATA / f"base/graphics/icons/{file}.png", 41.6, (-42, 42))


TREES = {
    "railway": (Tech("experimental-gates", (591, 312), ((GATE, 128, (0, 0)),)),
                Tech("rail-transit", (191, 682), corner("train-stop"), 3.8, needs=(0,)),
                Tech("circuit-control", (991, 682), corner("decider-combinator"), 6.0, needs=(0,))),
    "upgrades": (Tech("rail-transit", (1252, 312), corner("train-stop"), needs=("up",), width=290),
                 Tech("multiple-gates", (188, 312), tuple((GATE, 76.8, shift) for shift in ((0, -26), (-34, 22), (34, 22))),
                      3.6, tier=3, needs=("up",), width=290),
                 Tech("duplex", (720, 312), corner("arrows/signal-rightwards-leftwards-arrow"), 5.6, tier=2, needs=("up",), width=290),
                 Tech("double-track", (986, 682), ((GATE, 128, (0, 0)), (ART / "double-track.png", 64, (0, 32))),
                      7.6, tier=3, needs=(2, 0))),
}
FILES = [Path(__file__), LOCALE, GATE, ART / "double-track.png"]
CREAM = (255, 230, 192)


@lru_cache
def gui():
    return Image.open(DATA / "core/graphics/gui-new.png").convert("RGBA")


def panel(img, box, at, corner=8, k=S, center=None):
    """Draws a frame of the game: corners of `corner` pixels at `at` in gui-new.png, and stretched edges between them."""
    x0, y0, x1, y1 = map(round, box)
    c, n = round(corner * k), corner
    xs, ys = (x0, x0 + c, x1 - c, x1), (y0, y0 + c, y1 - c, y1)
    source = (0, n, n + 1, 2 * n + 1)
    for i in range(3):
        for j in range(3):
            part = (at[0] + source[i], at[1] + source[j], at[0] + source[i + 1], at[1] + source[j + 1])
            if center and i == j == 1:
                part = (*center, center[0] + 1, center[1] + 1)
            size = (xs[i + 1] - xs[i], ys[j + 1] - ys[j])
            img.alpha_composite(gui().crop(part).resize(size, Image.BICUBIC), (xs[i], ys[j]))


def icon(path, size):
    """The largest size of an icon file, which can hold smaller ones to its right."""
    img = Image.open(path).convert("RGBA")
    return img.crop((0, 0, img.height, img.height)).resize((round(size),) * 2, Image.LANCZOS)


def slot(tech, row):
    """A technology's slot, as in the game's tree: the icon, a band, and the science packs."""
    img = Image.new("RGBA", (W, H))
    panel(img, (0, 0, W, H), (296, row), k=K / 2)
    glow = gui().crop((392, 328, 480, 416)).resize((W, W), Image.BICUBIC)
    img.alpha_composite(glow, (0, 0))
    panel(img, (0, 68 * K, W, 80 * K), (397, row), k=K / 2)
    panel(img, (0, 80 * K, W, H), (347, row), k=K / 2)
    unit = 64 * K / 128
    for file, size, (dx, dy) in tech.icons:
        img.alpha_composite(icon(file, size * unit), (round(W / 2 + (dx - size / 2) * unit), round(34 * K + (dy - size / 2) * unit)))
    packs, size = sum(PACKS[:tech.tier], ()), 15 * K
    step = (W - size - 2 * K) / (len(packs) - 1)
    for n, name in enumerate(packs):
        img.alpha_composite(icon(ROOT / f"docs/icons/{name}-science-pack.png", size), (round(K + n * step), round(90 * K - size / 2)))
    return img


def title(tech):
    names = LOCALE.read_text().split("[technology-name]", 1)[1].split("\n[", 1)[0]
    return re.search(rf"^bte-stargate-{tech.name}=(.+)$", names, re.M)[1]


def lines(text, font, width):
    """Breaks a text where it gets wider than `width`."""
    found = [""]
    for word in text.split():
        longer = f"{found[-1]} {word}".strip()
        if found[-1] and font.getlength(longer) > width:
            found.append(word)
        else:
            found[-1] = longer
    return found


def window(techs, texts):
    """The window with the lines and the texts, without the slots. Technologies researched before have a text only if there are enough."""
    x0, y0, x1, y1 = WINDOW
    img = Image.new("RGBA", (stage2.W, stage2.H))
    panel(img, WINDOW, (0, 0))
    d = ImageDraw.Draw(img)
    d.text((x0 + 22 * S, (y0 + GRAPH[1]) / 2 + S), "Technology tree", font=stage2.font("SemiBold", 36), fill=CREAM, anchor="lm")
    panel(img, GRAPH, (17, 0), center=(42, 8))
    # Lines that share a slot are side by side, as in the game.
    leaving = [(n, m) for m, tech in enumerate(techs) for n in tech.needs if n != "up"]
    for n, m in leaving:
        above, below = techs[n], techs[m]
        outs, ins = [b for a, b in leaving if a == n], [a for a, b in leaving if b == m]
        a = above.at[0] + W // 2 + round(20 * S * (outs.index(m) - (len(outs) - 1) / 2))
        b = below.at[0] + W // 2 + round(20 * S * (ins.index(n) - (len(ins) - 1) / 2))
        y, end = above.at[1] + H, below.at[1]
        d.line([(a, y), (a, (y + end) // 2), (b, (y + end) // 2), (b, end)], fill=(150, 150, 150), width=round(3 * S))
    texts = [""] * (len(techs) - len(texts)) + texts
    for tech, text in zip(techs, texts):
        x, y = tech.at
        if "up" in tech.needs:
            d.line([(x + W // 2, GRAPH[1] + 10 * S), (x + W // 2, y)], fill=(150, 150, 150), width=round(3 * S))
        big, small = stage2.font("SemiBold", 40), stage2.font("Regular", 32)
        x, y = x + W + 28 * S, y + 96 * S
        for n, line in enumerate(lines(title(tech), big, tech.width)):
            y += 46 * S if n else 0
            d.text((x, y), line, font=big, fill=CREAM, anchor="ls")
        y += 50 * S
        for line in lines(text, small, tech.width):
            d.text((x, y), line, font=small, fill="white", anchor="ls")
            y += 40 * S
    return img


def layers(item):
    """The tree from back to front: the window, then each technology before, during, and after its research."""
    techs, end, later = TREES[item["place"]], item["end"], LATER.get(item["place"], 0)

    def layer(what, start, end=end, **more):
        if end != item["end"]:
            end += later
        return {**item, "place": f"{item['place']} {what}", "start": start + later, "end": end, **more}

    yield layer("heading", item["start"])
    yield layer("window", TREE)
    for n, tech in enumerate(techs):
        ready = max([TREE] + [techs[m].done or TREE for m in tech.needs if m != "up"])
        if tech.done:
            if ready > TREE:
                yield layer(f"unavailable {n}", TREE, ready + 0.4)
            yield layer(f"available {n}", ready, tech.done + 0.4)
            yield layer(f"bar {n}", tech.done - RESEARCH, tech.done + 0.4, grow=RESEARCH)
        yield layer(f"researched {n}", tech.done or TREE)


def image(place, text):
    """One layer and its left top corner."""
    heading, *texts = text.split("|")
    tree, kind, *n = place.split()
    if kind == "heading":
        img = Image.new("RGBA", (round(1800 * S), round(150 * S)))
        ImageDraw.Draw(img).text((900 * S, 75 * S), heading, font=stage2.font("Bold", 64), anchor="mm", fill="white")
        return stage2.shadowed(img), round(60 * S), round(20 * S)
    if kind == "window":
        return window(TREES[tree], texts), 0, 0
    tech = TREES[tree][int(n[0])]
    x, y = tech.at
    if kind == "bar":
        bar = Image.new("RGBA", (W - round(12 * S), round(12 * S)), (40, 225, 60, 255))
        ImageDraw.Draw(bar).rectangle((0, 0, W, 4 * S - 1), fill=(150, 255, 160, 255))
        return bar, x + round(6 * S), round(y + 74 * K - 6 * S)
    return slot(tech, {"available": AVAILABLE, "unavailable": UNAVAILABLE, "researched": RESEARCHED}[kind]), x, y


def done(name):
    """The seconds at which the research sound plays."""
    return [tech.done + LATER.get(name, 0) for tech in TREES[name] if tech.done]
