#!/usr/bin/env python3
"""Draw the technology tree in stargate/README.md: stargate/docs/technology-tree.svg.

The layout follows the in-game technology tree. Names come from the locale, and tiers, costs, and
science packs from stargate/prototypes/technologies.lua. Icons are embedded from docs/icons/, because an
SVG shown as an image cannot load other files; run tools/readme-icons.py first if an icon changed. That
script calls this one with --icons, which only lists the icons the image needs.
Standard library only; a rerun over unchanged files writes an identical image.
Run from the repository root: python3 tools/stargate-tech-tree.py
"""

from __future__ import annotations

import base64
import re
import sys
import textwrap
from pathlib import Path
from xml.sax.saxutils import escape

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "stargate" / "docs" / "technology-tree.svg"
ICONS = ROOT / "docs" / "icons"

# Neutral grays: the game colors technologies by research state, such as green for researched.
# The background is transparent, so the lines must be visible on light and dark pages.
LINE = "#858a8f"
BRIGHT = "#75797d"
BAND = "#45484b"
DARK = "#313335"
BADGE = "#ffe6c0"

MARGIN, GAP = 14, 14
CARD_W, ICON_H, NAME_H, TEXT_H, COST_H = 184, 96, 48, 66, 28
CARD_H = ICON_H + NAME_H + TEXT_H + COST_H
WIDE_W, WIDE_H = 610, 118
ROW_GAP = 34
WIDTH = 2 * MARGIN + 5 * CARD_W + 4 * GAP

# The two wide cards on top: key, what it does, and tier (with Space Age).
ROOTS = [
    ("ancient-artifacts", "Completed by mining. Needs no science packs. Scrap or stone mined before the mod was installed also counts.", None),
    ("experimental-gates", "Unlocks the Stargate Construction Kit, pairing, and one-way travel.", 1),
]
# key: (column, row, what it does, researched after)
UPGRADES = {
    "circuit-control": (0, 0, "Select destinations, activate gates, and read their status by circuit.", []),
    "duplex": (1, 0, "Two-way travel. Both gates need power.", []),
    "multiple-gates": (2, 0, "More than one gate on a surface.", []),
    "rail-transit": (3, 0, "Gates become train stations with a single track.", []),
    "operating-time-1": (4, 0, "Connections stay open for up to 10 minutes.", []),
    "double-track": (2, 1, "Separate arrival and departure tracks in two-way mode.", ["duplex", "rail-transit"]),
    "operating-time-2": (4, 1, "Connections stay open for up to 20 minutes.", ["operating-time-1"]),
    "operating-time-3": (4, 2, "Connections stay open for up to 38 minutes.", ["operating-time-2"]),
    "unlimited": (4, 3, "Connections have no time limit.", ["operating-time-3"]),
}
NOTES = [
    "Each technology also requires the technologies that unlock its science packs.",
    "Without Space Age, Stargate artifact decryption is tier 2 and also requires Speed, Productivity, and Efficiency Module 3.",
    "The ingredients of the Stargate Construction Kit need their own research.",
]
SOURCE = (ROOT / "stargate/prototypes/technologies.lua").read_text()


def names():
    locale = (ROOT / "stargate/locale/en/strings.cfg").read_text()
    section = locale.split("[technology-name]", 1)[1].split("\n[", 1)[0]
    return dict(re.findall(r"^bte-stargate-([a-z0-9-]+)=(.+)$", section, re.M))


def upgrades():
    """Tier and cost of each upgrade."""
    calls = re.findall(r'\bupgrade\("([a-z0-9-]+)", (\d), (\d+),', SOURCE)
    return {key: (int(tier), int(cost)) for key, tier, cost in calls}


def packs():
    """The packs each tier adds: three tiers with Space Age, then three without."""
    block = SOURCE.split("local tiers = ", 1)[1].split("local unlocks", 1)[0]
    rows = [re.findall(r'"([a-z]+-science-pack)"', row) for row in re.findall(r"\{([^{}]*)\}", block)]
    if len(rows) != 6:
        raise SystemExit("cannot read the science pack tiers from technologies.lua")
    return rows[:3], rows[3:]


def icons():
    keys = [key for key, _, _ in ROOTS] + list(UPGRADES)
    names = {pack for rows in packs() for row in rows for pack in row}
    return sorted(names | {"scrap", "stone"} | {f"technology/bte-stargate-{key}" for key in keys})


def cost_text(count):
    return f"Cost: {count:,} × 60 s"


class Tree:
    def __init__(self):
        self.images, self.parts = {}, []

    def add(self, text):
        self.parts.append("  " + text)

    def image(self, name, x, y, size):
        """Draws an icon. Identical files, such as the operating time icons, are embedded once."""
        data = base64.b64encode((ICONS / f"{name}.png").read_bytes()).decode()
        key = self.images.setdefault(data, f"i{len(self.images)}")
        self.add(f'<use href="#{key}" transform="translate({x:g} {y:g}) scale({size / 100:g})"/>')

    def rect(self, x, y, w, h, fill):
        self.add(f'<rect x="{x:g}" y="{y:g}" width="{w:g}" height="{h:g}" fill="{fill}"/>')

    def text(self, x, y, text, cls, anchor="start"):
        self.add(f'<text class="{cls}" x="{x:g}" y="{y:g}" text-anchor="{anchor}">{escape(text)}</text>')

    def path(self, *points):
        d = "M" + " L".join(f"{x:g} {y:g}" for x, y in points)
        self.add(f'<path d="{d}" fill="none" stroke="{LINE}" stroke-width="2"/>')

    def paragraph(self, x, y, h, text, cls, width, step, anchor="start"):
        """Wraps the text and centers it vertically in a box of height h."""
        rows = textwrap.wrap(text, width)
        top = y + (h - step * len(rows)) / 2 + step * 0.76
        for i, row in enumerate(rows):
            self.text(x, top + i * step, row, cls, anchor)

    def badge(self, x, y, tier):
        self.rect(x, y, 46, 20, BADGE)
        self.text(x + 23, y + 14.5, f"Tier {tier}", "badge", "middle")

    def wide_card(self, y, key, name, text, tier, cost):
        x = (WIDTH - WIDE_W) / 2
        self.rect(x, y, WIDE_H, WIDE_H, BRIGHT)
        self.rect(x + WIDE_H, y, WIDE_W - WIDE_H, 38, BAND)
        self.rect(x + WIDE_H, y + 38, WIDE_W - WIDE_H, WIDE_H - 38, DARK)
        self.image(f"technology/bte-stargate-{key}", x + 6, y + 6, WIDE_H - 12)
        if tier:
            self.badge(x, y, tier)
        self.paragraph(x + WIDE_H + 12, y, 38, name, "name", 40, 18)
        left, middle = x + WIDE_H + 12, WIDE_H - 38 - COST_H
        self.paragraph(left, y + 38, middle, text, "text", 72, 17)
        self.rect(x + WIDE_H, y + WIDE_H - COST_H, WIDE_W - WIDE_H, COST_H, BAND)
        baseline = y + WIDE_H - COST_H / 2 + 4.5
        if cost:
            self.text(left, baseline, cost_text(cost), "cost")
        else:
            self.image("scrap", left, baseline - 16, 22)
            self.text(left + 28, baseline, "10,000 scrap on Fulgora", "cost")
            self.image("stone", left + 212, baseline - 16, 22)
            self.text(left + 240, baseline, "10,000 stone without Space Age", "cost")

    def card(self, x, y, key, name, text, tier, cost):
        self.rect(x, y, CARD_W, ICON_H, BRIGHT)
        self.rect(x, y + ICON_H, CARD_W, NAME_H, BAND)
        self.rect(x, y + ICON_H + NAME_H, CARD_W, TEXT_H, DARK)
        self.image(f"technology/bte-stargate-{key}", x + (CARD_W - 88) / 2, y + 4, 88)
        self.badge(x, y, tier)
        middle = x + CARD_W / 2
        self.paragraph(middle, y + ICON_H, NAME_H, name, "name", 21, 18, "middle")
        self.paragraph(middle, y + ICON_H + NAME_H, TEXT_H, text, "text", 27, 17, "middle")

        self.rect(x, y + CARD_H - COST_H, CARD_W, COST_H, BAND)
        self.text(middle, y + CARD_H - COST_H / 2 + 4.5, cost_text(cost), "cost", "middle")

    def legend(self, x, bottom, w):
        """Science packs of each tier, with and without Space Age, and what else the research requires."""
        h = 38 + 3 * 38 + 12 + 22 * len(NOTES) + 12
        y = bottom - h
        self.rect(x, y, w, 38, BAND)
        self.rect(x, y + 38, w, h - 38, DARK)
        for left, title, rows in zip((x + 74, x + 430), ("Science packs with Space Age", "Without Space Age"), packs()):
            self.text(left, y + 24, title, "name")
            for i, row in enumerate(rows):
                top, at = y + 48 + i * 38, left
                if i:
                    self.text(at, top + 19, f"Tier {i}, plus" if row else f"Same as tier {i}", "text")
                    at += 84
                for pack in row:
                    self.image(pack, at, top, 28)
                    at += 32
        for i in range(3):
            self.badge(x + 14, y + 52 + i * 38, i + 1)
        for i, note in enumerate(NOTES):
            self.text(x + 14, y + 38 + 3 * 38 + 32 + i * 22, note, "text")

    def save(self, height, description):
        head = [
            f'<svg xmlns="http://www.w3.org/2000/svg" width="{WIDTH}" height="{height:g}" '
            f'viewBox="0 0 {WIDTH} {height:g}" role="img" aria-labelledby="t d">',
            '  <title id="t">Stargate technology tree</title>',
            f'  <desc id="d">{escape(description)}</desc>',
            "  <style>",
            '    text { font-family: "Titillium Web", "Segoe UI", "Helvetica Neue", Helvetica, Arial, sans-serif; }',
            "    .name { font-size: 15px; font-weight: 700; fill: #ffffff; }",
            "    .text { font-size: 13px; fill: #e4e5e6; }",
            "    .cost { font-size: 13px; font-weight: 700; fill: #ffe6c0; }",
            "    .badge { font-size: 12px; font-weight: 700; fill: #2b2416; }",
            "  </style>",
            "  <defs>",
            *(f'    <image id="{key}" width="100" height="100" href="data:image/png;base64,{data}"/>'
              for data, key in self.images.items()),
            "  </defs>",
        ]
        OUT.write_text("\n".join(head + self.parts + ["</svg>"]) + "\n")
        print(OUT)


def main():
    if "--icons" in sys.argv:
        print("\n".join(icons()))
        return
    name, data = names(), upgrades()
    if set(data) != set(UPGRADES):
        raise SystemExit(f"upgrades differ from technologies.lua: {sorted(set(data) ^ set(UPGRADES))}")
    decryption = int(re.search(r"unit = \{count = (\d+), time = 60", SOURCE)[1])
    tree = Tree()
    center = WIDTH / 2
    first_row = MARGIN + 2 * (WIDE_H + ROW_GAP)

    def place(key):
        column, row = UPGRADES[key][:2]
        return MARGIN + column * (CARD_W + GAP), first_row + row * (CARD_H + ROW_GAP)

    # Lines first, so that the cards cover their ends.
    tree.path((center, MARGIN + WIDE_H), (center, first_row - ROW_GAP))
    for key, (_, _, _, after) in UPGRADES.items():
        x, y = place(key)
        x += CARD_W / 2
        sources = [(place(k)[0] + CARD_W / 2, place(k)[1] + CARD_H) for k in after] or [(center, first_row - ROW_GAP)]
        for sx, sy in sources:
            tree.path((sx, sy), (sx, y - ROW_GAP / 2), (x, y - ROW_GAP / 2), (x, y))
    for i, (key, text, level) in enumerate(ROOTS):
        tree.wide_card(MARGIN + i * (WIDE_H + ROW_GAP), key, name[key], text, level, decryption if level else None)
    for key, (_, _, text, _) in UPGRADES.items():
        tree.card(*place(key), key, name[key], text, *data[key])
    bottom = max(place(key)[1] for key in UPGRADES) + CARD_H
    tree.legend(MARGIN, bottom, 4 * CARD_W + 3 * GAP)

    steps = [f"{name[key]}{f' (tier {level})' if level else ''}: {text}" for key, text, level in ROOTS]
    for key, (_, _, text, after) in UPGRADES.items():
        parents = " and ".join(name[k] for k in after or [ROOTS[-1][0]])
        steps.append(f"{name[key]} (tier {data[key][0]}, {data[key][1]:,} × 60 s, after {parents}): {text}")
    tree.save(bottom + MARGIN, " ".join(steps))


if __name__ == "__main__":
    main()
