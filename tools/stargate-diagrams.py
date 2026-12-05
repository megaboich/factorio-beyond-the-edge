#!/usr/bin/env python3
"""Draw the blueprint-style technical diagrams in stargate/docs/ as SVG.

  stargate/docs/station-layout.svg      a right-hand double-track station gate from above, with its
                                        hidden companions (railway.md)
  stargate/docs/train-transit.svg       one train through a gate pair, step by step (railway.md)
  stargate/docs/portal-transit.svg      a character's jump as a timeline (portal-transit.md)
  stargate/docs/multi-hop-routing.svg   a dispatcher route through two gate pairs (logistic-trains.md)

Geometry comes from stargate/scripts/railway.lua and gate.lua (tile offsets from the gate's centre,
south positive). Standard library only; a rerun over unchanged code writes identical files.
Run from the repository root: python3 tools/stargate-diagrams.py
"""

from __future__ import annotations

from pathlib import Path
from xml.sax.saxutils import escape

OUT = Path(__file__).resolve().parent.parent / "stargate" / "docs"

BG = "#0d2847"
GRID = "#16385f"
GRID_MAJOR = "#1d4673"
INK = "#d6ecff"
DIM = "#8fb4d8"
CYAN = "#5fd3ff"
DEPART = "#60dc60"
ARRIVE = "#ffb030"
RED = "#ff6a5a"
HIDDEN = "#b48cff"

STYLE = f"""
  <style>
    .t {{ font-family: "SF Mono", "JetBrains Mono", Menlo, Consolas, monospace; fill: {INK}; }}
    .title {{ font-size: 20px; font-weight: 700; }}
    .sub {{ font-size: 12.5px; fill: {DIM}; }}
    .lbl {{ font-size: 12.5px; font-weight: 700; }}
    .note {{ font-size: 11.5px; fill: {DIM}; }}
    .sm {{ font-size: 10.5px; fill: {DIM}; }}
  </style>"""


class Svg:
    def __init__(self, width, height, title, desc):
        self.width, self.height = width, height
        self.parts = [
            f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}" '
            f'viewBox="0 0 {width} {height}" role="img" aria-labelledby="t d">',
            f'  <title id="t">{escape(title)}</title>',
            f'  <desc id="d">{escape(desc)}</desc>',
            "  <defs>" + STYLE,
        ]
        for name, color in (("ink", INK), ("cyan", CYAN), ("dep", DEPART), ("arr", ARRIVE), ("dim", DIM),
                            ("hid", HIDDEN), ("red", RED)):
            self.parts.append(
                f'    <marker id="a-{name}" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" '
                f'orient="auto-start-reverse"><path d="M0,0 L10,5 L0,10 z" fill="{color}"/></marker>')
        self.parts.append("  </defs>")
        self.parts.append(f'  <rect width="{width}" height="{height}" fill="{BG}"/>')
        for x in range(0, width + 1, 20):
            self.line(x, 0, x, height, GRID_MAJOR if x % 100 == 0 else GRID, 1)
        for y in range(0, height + 1, 20):
            self.line(0, y, width, y, GRID_MAJOR if y % 100 == 0 else GRID, 1)

    def add(self, text):
        self.parts.append("  " + text)

    def line(self, x1, y1, x2, y2, color=INK, width=1.5, dash=None, arrow=None):
        extra = f' stroke-dasharray="{dash}"' if dash else ""
        if arrow:
            extra += f' marker-end="url(#a-{arrow})"'
        self.add(f'<line x1="{x1:.1f}" y1="{y1:.1f}" x2="{x2:.1f}" y2="{y2:.1f}" stroke="{color}" '
                 f'stroke-width="{width}"{extra}/>')

    def poly(self, points, color=INK, width=1.5, dash=None, arrow=None):
        extra = f' stroke-dasharray="{dash}"' if dash else ""
        if arrow:
            extra += f' marker-end="url(#a-{arrow})"'
        d = " ".join(f"{x:.1f},{y:.1f}" for x, y in points)
        self.add(f'<polyline points="{d}" fill="none" stroke="{color}" stroke-width="{width}"{extra}/>')

    def rect(self, x, y, w, h, stroke=INK, fill="none", width=1.5, dash=None, rx=0, opacity=None):
        extra = f' stroke-dasharray="{dash}"' if dash else ""
        if opacity is not None:
            extra += f' fill-opacity="{opacity}"'
        self.add(f'<rect x="{x:.1f}" y="{y:.1f}" width="{w:.1f}" height="{h:.1f}" rx="{rx}" fill="{fill}" '
                 f'stroke="{stroke}" stroke-width="{width}"{extra}/>')

    def circle(self, x, y, r, stroke=INK, fill="none", width=1.5):
        self.add(f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{r}" fill="{fill}" stroke="{stroke}" stroke-width="{width}"/>')

    def text(self, x, y, s, cls="lbl", anchor="start", color=None):
        fill = f' style="fill:{color}"' if color else ""
        self.add(f'<text class="t {cls}" x="{x:.1f}" y="{y:.1f}" text-anchor="{anchor}"{fill}>{escape(s)}</text>')

    def lines(self, x, y, rows, cls="note", anchor="start", step=15, color=None):
        for i, row in enumerate(rows):
            self.text(x, y + i * step, row, cls, anchor, color)

    def save(self, name):
        self.parts.append("</svg>")
        (OUT / name).write_text("\n".join(self.parts) + "\n")
        print(OUT / name)


def station_layout():
    """A `right` station gate: departures on the east lane (x +2), arrivals on the west (x -2)."""
    T = 34  # pixels a tile
    W, H = 1180, 860
    ox, oy = W / 2, 360  # the gate's centre (CENTER), in pixels

    def px(x, y):
        return ox + x * T, oy + y * T

    svg = Svg(W, H, "Stargate station gate layout with hidden companions",
              "Top-down blueprint of a right-hand double-track station gate: footprint, ring plane, "
              "visible and hidden rails, the hidden train stop, entry and exit signals, the entry "
              "control combinator, the portal zone, barriers, and the capture edge.")
    svg.text(30, 40, "Station gate, right-hand double track (top-down, north up)", "title")
    svg.text(30, 62, "Tile offsets from the gate's centre (entity.position + (1, 1)); one grid cell is "
                     "half a tile. Source: scripts/railway.lua, scripts/gate.lua.", "sub")

    # Footprint, 14x14.
    x0, y0 = px(-7, -7)
    svg.rect(x0, y0, 14 * T, 14 * T, INK, width=2.5)
    # Side machinery strips beyond |x| = 3 (barrier blocks) and front corner blocks.
    for sx in (-7, 3):
        a, b = px(sx, -7)
        svg.rect(a, b, 4 * T, 14 * T, DIM, fill=DIM, width=1, dash="5 4", opacity=0.08)
    # Ring plane (y +2) and the ring between the towers.
    a, ry = px(-7, 2)
    svg.line(a, ry, a + 14 * T, ry, CYAN, 3)
    # Portal zone: |dx| <= 3, from 1 tile north to 1.5 tiles south of the ring plane.
    a, b = px(-3, 1)
    svg.rect(a, b, 6 * T, 2.5 * T, CYAN, fill=CYAN, width=1.2, dash="6 4", opacity=0.12)
    # Capture edge (EDGE = 7, the south edge).
    a, ey = px(-7, 7)
    svg.line(a - 30, ey, a + 14 * T + 30, ey, RED, 2, dash="8 5")

    # Rails: visible pieces y 1..7 (centres 2, 4, 6), hidden pieces y -7..1 (centres -6..0).
    for lane, color in ((2, DEPART), (-2, ARRIVE)):
        for side in (-0.75, 0.75):
            a, b = px(lane + side, 1)
            c, d = px(lane + side, 7)
            svg.line(a, b, c, d, INK, 2)
            a, b = px(lane + side, -7)
            svg.line(a, b, a, px(0, 1)[1], HIDDEN, 2, dash="6 4")
        # Player track continuing south of the edge.
        for side in (-0.75, 0.75):
            a, b = px(lane + side, 7)
            svg.line(a, b, a, px(0, 10.5)[1], DIM, 1.5)
    # Direction arrows.
    a, b = px(2, 10.3)
    svg.line(a, b, a, px(0, -5)[1], DEPART, 3, arrow="dep")
    a, b = px(-2, -5)
    svg.line(a, b, a, px(0, 10.3)[1], ARRIVE, 3, arrow="arr")

    # Hidden train stop at (depart + 2, -6).
    sx, sy = px(4, -6)
    svg.rect(sx - 9, sy - 9, 18, 18, HIDDEN, fill=BG, width=2)
    svg.text(sx, sy + 4, "S", "lbl", "middle", HIDDEN)
    # Arrival pocket end (-5) on the arrival lane.
    a, b = px(-2, -5)
    svg.line(a - 18, b, a + 18, b, ARRIVE, 2)
    # Entry signal (depart + 1.5, 6.5) and its control combinator; exit signal (arrive - 1.5, 6.5).
    ex, ey2 = px(3.5, 6.5)
    svg.circle(ex, ey2, 8, DEPART, BG, 2.2)
    svg.rect(ex + 12, ey2 - 6, 12, 12, HIDDEN, BG, 1.6)
    xx, xy = px(-3.5, 6.5)
    svg.circle(xx, xy, 8, HIDDEN, BG, 2.2)
    # Arrival spot: 1.9 tiles south of the ring on foot (centre median on a double-track gate).
    a, b = px(0, 3.9)
    svg.circle(a, b, 5, CYAN, CYAN, 1)

    # Callouts: (anchor point, label x, label y, side, title, note lines, colour).
    right = W - 330
    left = 30
    callouts = [
        (px(4, -6), right, 120, "Hidden train stop (bte-stargate-station)",
         ["Named after the gate. Trains drive towards it", "but never stop: they are captured at the edge.",
          "Its window is never shown."], HIDDEN),
        (px(2, -3), right, 200, "Hidden rails (bte-stargate-rail-hidden)",
         ["Four pieces behind the ring to the north edge.", "Room for a carriage to pass behind the veil",
          "and braking distance for the stop."], HIDDEN),
        (px(7, 2), right, 285, "Ring plane (y +2)",
         ["A carriage is taken once its rear passes it."], CYAN),
        (px(3, 2.2), right, 340, "Portal zone (|dx| <= 3, y +1 to +3.5)",
         ["Characters, vehicles, and units jump here."], CYAN),
        (px(2, 4), right, 395, "Departure lane (x +2, northbound)",
         ["Visible rails from the south edge to the ring."], DEPART),
        (px(4.2, 6.5), right, 450, "Entry signal + control combinator",
         ["Red until Railway.check finds the gate open,", "the partner free, and the partner's exit",
          "block clear. Linked by a script wire."], DEPART),
        (px(7.6, 7), right, 535, "Capture edge (EDGE = y +7)",
         ["A train is taken when its front crosses it."], RED),
        (px(-5, -2), left, 120, "Side machinery (barrier blocks)",
         ["Capacitors, towers, and cabinets beyond", "|x| = 3. Only these block travellers."], DIM),
        (px(-2, -5), left, 200, "Arrival pocket end (y -5)",
         ["Arriving carriages are created behind", "the veil and roll out southbound."], ARRIVE),
        (px(0, 3.9), left, 285, "Arrival spot (y +3.9)",
         ["Travellers on foot appear here", "and walk 5 tiles south."], CYAN),
        (px(-2, 9), left, 360, "Arrival lane (x -2, southbound)", [], ARRIVE),
        (px(-3.5, 6.5), left, 410, "Exit signal (hidden, faces north)",
         ["Reports whether the block beyond", "this gate's exit is clear. The partner's",
          "entry signal reads it."], HIDDEN),
        (px(-5, 6), left, 495, "Capacitor bank (bte-stargate-capacitor)",
         ["Footprint-wide hidden electric interface;", "draws up to 1.25 GW."], DIM),
    ]
    for (ax, ay), lx, ly, title, note, color in callouts:
        if lx > ox:
            svg.poly([(ax, ay), (lx - 14, ly - 4)], color, 1.2)
            svg.circle(ax, ay, 3, color, color, 1)
            svg.text(lx, ly, title, "lbl", color=color)
            svg.lines(lx, ly + 16, note)
        else:
            end = lx + 290
            svg.poly([(ax, ay), (end + 8, ly - 4)], color, 1.2)
            svg.circle(ax, ay, 3, color, color, 1)
            svg.text(end, ly, title, "lbl", "end", color)
            svg.lines(end, ly + 16, note, anchor="end")

    # Footprint dimension and legend.
    a, b = px(-7, 11.8)
    c, _ = px(7, 11.8)
    svg.line(a, b, c, b, DIM, 1, arrow="dim")
    svg.line(c, b, a, b, DIM, 1, arrow="dim")
    svg.text((a + c) / 2, b - 6, "14 tiles: 4 side, 2 rail, 2 median, 2 rail, 4 side", "sm", "middle")
    ly = H - 70
    items = [(INK, "visible rail"), (HIDDEN, "hidden entity"), (DEPART, "departure"), (ARRIVE, "arrival"),
             (CYAN, "portal"), (RED, "capture edge")]
    x = 30
    for color, label in items:
        svg.rect(x, ly - 10, 14, 14, color, color, 1)
        svg.text(x + 20, ly + 1, label, "note")
        x += 160
    svg.text(30, H - 30, "The single-track layout uses one central lane (x 0) for both directions: the "
                         "station at x +2, the entry signal at x +1.5, the exit signal at x -1.5.", "note")
    svg.save("station-layout.svg")


def box(svg, x, y, w, h, title, rows, color=INK):
    svg.rect(x, y, w, h, color, BG, 1.8, rx=6)
    svg.text(x + 12, y + 22, title, "lbl", color=color)
    svg.lines(x + 12, y + 42, rows)


def train_transit():
    W, H = 1100, 620
    svg = Svg(W, H, "A train through a Stargate pair, step by step",
              "Flow of one train through a departure gate and its partner: waiting at the entry "
              "signal, capture at the edge, carriage-by-carriage cloning at the ring plane, and "
              "emergence at the partner with the schedule restored.")
    svg.text(30, 40, "A train through a gate pair", "title")
    svg.text(30, 62, "Source: scripts/railway.lua. Railway.check runs every 3 ticks.", "sub")
    svg.text(275, 100, "Departure gate (surface A)", "lbl", "middle", DEPART)
    svg.text(825, 100, "Partner gate (surface B)", "lbl", "middle", ARRIVE)
    svg.line(550, 85, 550, H - 40, DIM, 1, dash="4 6")
    w = 470
    steps_a = [
        ("1. Approach", ["Automatic train targets the hidden stop", "behind the ring. Normal block signalling."], INK),
        ("2. Entry signal", ["Green only when: gate open, partner in", "station mode with no train emerging,",
                             "partner's exit block clear. Otherwise the", "train waits, without a \"No path\" alert."], DEPART),
        ("3. Capture at the edge", ["Front crosses y +7 (EDGE): the whole", "train is accepted, even if power is lost",
                                    "after. Schedule and group are saved."], RED),
        ("4. Carriage enters the veil", ["Each carriage is taken once its rear", "passes the ring plane (y +2)."], CYAN),
    ]
    steps_b = [
        ("5. Clone at the partner", ["The carriage is created behind the veil,", "southbound, coupled to the one ahead.",
                                     "Cargo, fuel, quality, and health kept."], ARRIVE),
        ("6. Driven out", ["Script drives the arriving part until the", "first forward-facing locomotive is out."], ARRIVE),
        ("7. Automatic again", ["Schedule restored past the gate stop.", "The train picks its own branch while",
                                "the rest keeps emerging."], INK),
        ("8. Blocked exit", ["If the front hits something that cannot", "move, carriages still in the ring",
                             "are wrecked with their cargo."], RED),
    ]
    y = 120
    tops = []
    for title, rows, color in steps_a:
        h = 34 + 15 * len(rows) + 8
        box(svg, 40, y, w, h, title, rows, color)
        tops.append((40 + w / 2, y, y + h))
        y += h + 26
    for (cx, _, bottom), (_, top, _) in zip(tops, tops[1:]):
        svg.line(cx, bottom, cx, top - 2, INK, 1.5, arrow="ink")
    a_last = tops[-1]
    y = 120
    tops_b = []
    for title, rows, color in steps_b:
        h = 34 + 15 * len(rows) + 8
        box(svg, 590, y, w, h, title, rows, color)
        tops_b.append((590 + w / 2, y, y + h))
        y += h + 26
    for (cx, _, bottom), (_, top, _) in zip(tops_b[:2], tops_b[1:3]):
        svg.line(cx, bottom, cx, top - 2, INK, 1.5, arrow="ink")
    svg.poly([(590 + w, (tops_b[1][1] + tops_b[1][2]) / 2), (590 + w + 22, (tops_b[1][1] + tops_b[1][2]) / 2),
              (590 + w + 22, (tops_b[3][1] + tops_b[3][2]) / 2), (590 + w + 2, (tops_b[3][1] + tops_b[3][2]) / 2)],
             RED, 1.5, dash="5 4", arrow="red")
    # Step 4 hands each carriage over to step 5.
    svg.poly([(510, (a_last[1] + a_last[2]) / 2), (550, (a_last[1] + a_last[2]) / 2), (550, 150), (588, 150)],
             CYAN, 2, arrow="cyan")
    svg.text(530, (a_last[1] + a_last[2]) / 2 + 20, "each carriage", "sm", "middle")
    svg.lines(40, H - 60, ["Chained gates: a train longer than the track between two station gates can enter the next",
                           "gate while its rear still emerges from this one, as long as each next gate accepts it."])
    svg.save("train-transit.svg")


def portal_transit():
    W, H = 1100, 420
    tick = 3.2  # pixels a tick
    x0 = 120
    svg = Svg(W, H, "A character's jump through a Stargate as a timeline",
              "Timeline of a character's jump: portal scan, 128-tick departure cutscene in limbo, "
              "64-tick arrival cutscene, then a 5-tile walk south out of the partner gate.")
    svg.text(30, 40, "A character's jump (timeline in ticks)", "title")
    svg.text(30, 62, "Source: scripts/transfer.lua and scripts/gate.lua. 60 ticks = 1 s.", "sub")
    lanes = [("Origin", 120), ("Limbo", 190), ("Partner", 260)]
    for name, y in lanes:
        svg.text(x0 - 14, y + 5, name, "lbl", "end")
        svg.line(x0, y, x0 + 300 * tick, y, GRID_MAJOR, 1)
    for t in range(0, 301, 30):
        x = x0 + t * tick
        svg.line(x, 95, x, 300, DIM, 0.6, dash="2 5")
        svg.text(x, 320, str(t), "sm", "middle")

    def span(t1, t2, y, color, label, rows=()):
        a, b = x0 + t1 * tick, x0 + t2 * tick
        svg.rect(a, y - 14, b - a, 28, color, color, 1.5, rx=4, opacity=0.18)
        svg.text(a + 8, y + 5, label, "lbl", color=color)
        for i, row in enumerate(rows):
            svg.text(a + 8, y + 30 + i * 14, row, "sm")

    svg.line(x0, 120, x0, 120, CYAN)
    svg.text(x0, 150, "scan every 3 ticks", "sm")
    span(0, 128, 190, CYAN, "Departure: 128 ticks", ["camera held on the origin gate; passage ripple plays"])
    span(128, 192, 260, ARRIVE, "Arrival: 64", ["camera on partner; shimmer"])
    span(192, 292, 260, DEPART, "Walk 5 tiles south", ["under a tracking cutscene (gives up after 150)"])
    svg.circle(x0 + 131 * tick, 240, 4, INK, INK)
    svg.text(x0 + 135 * tick, 236, "arrival sound +3 ticks", "sm")
    svg.lines(30, H - 52, ["Vehicles take the same path with their crew. Units are cloned into limbo instead of",
                           "teleported. Cancelling the cutscene finishes the transit at once."])
    svg.save("portal-transit.svg")


def multi_hop():
    W, H = 1100, 520
    svg = Svg(W, H, "Dispatcher route through two Stargate pairs",
              "Three planets linked by two station gate pairs form one rail network. A dispatcher "
              "routes a train from a Nauvis depot through Fulgora to an Aquilo requester and back.")
    svg.text(30, 40, "Multi-hop dispatcher route (LTN and Cybersyn 2)", "title")
    svg.text(30, 62, "Source: scripts/routes.lua. Paired station gates join planets into one network.", "sub")
    planets = [("Nauvis", 40), ("Fulgora", 400), ("Aquilo", 760)]
    for name, x in planets:
        svg.rect(x, 100, 300, 260, DIM, BG, 1.5, rx=10, dash="6 4")
        svg.text(x + 150, 125, name, "lbl", "middle")
    gates = {
        "N1": (300, 230), "F1": (440, 230), "F2": (660, 230), "A1": (800, 230),
    }
    for name, (x, y) in gates.items():
        svg.circle(x, y, 18, CYAN, BG, 2.5)
        svg.text(x, y + 4, name, "sm", "middle", CYAN)
    svg.line(318, 230, 422, 230, CYAN, 2, dash="3 4")
    svg.line(678, 230, 782, 230, CYAN, 2, dash="3 4")
    svg.text(370, 220, "pair", "sm", "middle")
    svg.text(730, 220, "pair", "sm", "middle")
    stations = [("Depot", 100, 190, INK), ("Provider", 100, 290, DEPART), ("Track loop", 550, 300, DIM),
                ("Requester", 920, 230, ARRIVE)]
    for name, x, y, color in stations:
        svg.rect(x - 50, y - 16, 100, 32, color, BG, 1.6, rx=4)
        svg.text(x, y + 4, name, "sm", "middle", color)
    svg.line(100, 206, 100, 272, DEPART, 2, arrow="dep")
    svg.poly([(150, 290), (240, 290), (284, 240)], DEPART, 2, arrow="dep")
    svg.text(108, 244, "to load", "sm")
    svg.poly([(458, 236), (500, 300)], DEPART, 2)
    svg.poly([(600, 300), (642, 236)], DEPART, 2, arrow="dep")
    svg.poly([(818, 230), (868, 230)], DEPART, 2, arrow="dep")
    svg.text(370, 270, "hop 1", "lbl", "middle", DEPART)
    svg.text(730, 270, "hop 2", "lbl", "middle", DEPART)
    svg.lines(40, 400, [
        "Route choice: fewest gate hops first. Among equal hops, the train pathfinder picks the lowest track cost.",
        "Links ignore gate power and frost: a dispatched train waits at a closed gate's red entry signal.",
        "Each station gate needs a name no other train stop on its planet uses, or it is left out of routing.",
        "LTN: gate hops are injected into the delivery schedule. Cybersyn 2: the train leaves its group while",
        "it crosses gates and rejoins it after the last one. The train returns to its depot the same way.",
    ], step=17)
    svg.save("multi-hop-routing.svg")


def main():
    station_layout()
    train_transit()
    portal_transit()
    multi_hop()


if __name__ == "__main__":
    main()
