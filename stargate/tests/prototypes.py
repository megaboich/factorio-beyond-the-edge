"""Resolved-prototype expectations for Stargate. Values mirror stargate/README.md."""

import math
import re
import zlib

from prototype_checks import KG, png_size

# The bulk materials delivered to the construction site, each a whole number of stacks, the kit, and
# the technology, with Space Age and in the base game alone (BTE_VANILLA=1).
SPACE_AGE = {
    "requirements": [("tungsten-plate", 250), ("holmium-plate", 300), ("superconductor", 200), ("supercapacitor", 200)],
    "slots": 11,
    "kit": [("processing-unit", 50), ("supercapacitor", 10), ("quality-module-3", 8), ("tungsten-plate", 50),
            ("refined-concrete", 100), ("superconductor", 50), ("holmium-plate", 50)],
    "packs": ["automation-science-pack", "logistic-science-pack", "chemical-science-pack",
              "production-science-pack", "utility-science-pack", "space-science-pack",
              "metallurgic-science-pack", "electromagnetic-science-pack"],
    "prerequisites": ["production-science-pack", "utility-science-pack", "metallurgic-science-pack",
                      "electromagnetic-science-pack"],
    "discovery": "scrap",
    # Upgrade tiers: the packs each tier adds, and the technologies that unlock them.
    "tiers": [
        (["automation-science-pack", "logistic-science-pack", "chemical-science-pack", "production-science-pack",
          "utility-science-pack", "space-science-pack", "metallurgic-science-pack", "electromagnetic-science-pack"],
         ["production-science-pack", "utility-science-pack", "metallurgic-science-pack",
          "electromagnetic-science-pack"]),
        (["agricultural-science-pack", "cryogenic-science-pack"],
         ["agricultural-science-pack", "cryogenic-science-pack"]),
        (["promethium-science-pack"], ["promethium-science-pack"]),
    ],
}
BASE_GAME = {
    "requirements": [("steel-plate", 500), ("low-density-structure", 200), ("processing-unit", 200), ("accumulator", 100)],
    "slots": 13,
    "kit": [("processing-unit", 50), ("accumulator", 20), ("speed-module-3", 8), ("low-density-structure", 50),
            ("refined-concrete", 100), ("steel-plate", 100)],
    "packs": ["automation-science-pack", "logistic-science-pack", "chemical-science-pack",
              "production-science-pack", "utility-science-pack", "space-science-pack"],
    "prerequisites": ["space-science-pack", "speed-module-3", "productivity-module-3", "efficiency-module-3"],
    "discovery": "stone",
    "tiers": [
        (["automation-science-pack", "logistic-science-pack", "chemical-science-pack", "space-science-pack"], []),
        (["production-science-pack", "utility-science-pack"], []),
        ([], []),
    ],
}
# Space Age with Quality switched off: speed modules replace quality modules.
NO_QUALITY = {
    "kit": [("speed-module-3", 8) if name == "quality-module-3" else (name, n) for name, n in SPACE_AGE["kit"]],
}
# tests/mods/bte-stargate-bill-test replaces the bill with 150 iron plates, rounded up to 2 stacks.
OVERRIDDEN = {"requirements": [("iron-plate", 200)], "slots": 2}
ITEM_TYPES = ["item", "module", "capsule", "tool", "ammo", "armor", "gun", "repair-tool",
              "item-with-entity-data", "rail-planner", "spidertron-remote", "space-platform-starter-pack"]
BUILDINGS = ["bte-stargate-construction-site", "bte-stargate-assembling", "bte-stargate"]


def alpha_rows(path):
    """The width and the alpha values, row by row, of an 8-bit RGBA PNG."""
    raw, data, at = path.read_bytes(), b"", 8
    while at < len(raw):
        size = int.from_bytes(raw[at:at + 4], "big")
        if raw[at + 4:at + 8] == b"IDAT":
            data += raw[at + 8:at + 8 + size]
        at += size + 12
    (width, height), data = png_size(path), zlib.decompress(data)
    stride, above, rows = 4 * width, bytes(4 * width), []
    for y in range(height):
        kind, line = data[y * (stride + 1)], bytearray(data[y * (stride + 1) + 1:(y + 1) * (stride + 1)])
        for i in range(stride):
            a, b, c = line[i - 4] if i >= 4 else 0, above[i], above[i - 4] if i >= 4 else 0
            nearest = min((a, b, c), key=lambda v: abs(a + b - c - v))
            line[i] = (line[i] + (0, a, b, (a + b) // 2, nearest)[kind]) & 255
        above = bytes(line)
        rows.append(line[3::4])
    return width, rows


def check(t):
    global PROFILE, REQUIREMENTS, SLOTS, KIT_INGREDIENTS, STARGATE_PACKS, PREREQUISITES
    profile = PROFILE = SPACE_AGE if "tungsten-plate" in t.raw.get("item", {}) else BASE_GAME
    if profile is SPACE_AGE and "quality-module-3" not in t.raw.get("module", {}):
        profile = {**profile, **NO_QUALITY}
    bill = t.raw.get("mod-data", {}).get("bte-stargate-construction-bill", {}).get("data", {})
    if [r["name"] for r in bill.get("requirements", [])] == ["iron-plate"]:
        profile = {**profile, **OVERRIDDEN}
    REQUIREMENTS, SLOTS, KIT_INGREDIENTS = profile["requirements"], profile["slots"], profile["kit"]
    STARGATE_PACKS, PREREQUISITES = profile["packs"], profile["prerequisites"]
    check_kit(t)
    check_construction_plan(t)
    check_buildings(t)
    check_sounds(t)
    check_graphics(t)
    check_gui_sprites(t)
    check_technology(t)
    t.locale("bte-")


def check_sounds(t):
    """All shipped clips belong to the gate's hum or an active playback cue."""
    singles = ("open", "close", "vehicle", "train-body", "train-body-loop")
    varied = ("person", "wagon", "traveller")
    t.check("gate sound prototypes", t.names("sound", "bte-stargate-"),
            sorted(f"bte-stargate-{name}" for name in (*singles, *varied, "charge-zap")))
    # The gate's working sound supplies the hum. The charge zap uses a base game file.
    files = ["stargate-hum.ogg"]
    for name in (*singles, *varied):
        sound = t.prototype("sound", f"bte-stargate-{name}")
        clips = [f"stargate-{name}-{i}.ogg" for i in range(1, 7)] if name in varied else [f"stargate-{name}.ogg"]
        files.extend(clips)
        if sound:
            t.check(f"{name} playback clips", [v.get("filename") for v in sound.get("variations", [sound])],
                    [f"__bte-stargate__/resources/audio/{clip}" for clip in clips])
    audio = t.mods["bte-stargate"] / "resources/audio"
    t.check("only active gate sounds are shipped", sorted(p.name for p in audio.glob("*.ogg")), sorted(files))


def check_gui_sprites(t):
    """The gate window shows a diagram for each station mode and the blast-area stripe (scripts/gui.lua)."""
    for mode in ("single", "right", "left"):
        sprite = t.prototype("sprite", f"bte-stargate-station-{mode}")
        if sprite:
            t.check(f"station {mode} diagram", sprite.get("filename"),
                    f"__bte-stargate__/graphics/gui/station-{mode}.png")
    stripe = t.prototype("sprite", "bte-stargate-hazard-stripe")
    if stripe:
        t.check("hazard stripe sprite", stripe.get("filename"),
                "__bte-stargate__/graphics/gui/hazard-stripe.png")


def stack_size(t, name):
    for type_name in ITEM_TYPES:
        prototype = t.raw.get(type_name, {}).get(name)
        if prototype:
            return prototype["stack_size"]
    raise KeyError(name)


def check_kit(t):
    t.recipe("bte-stargate-construction-kit", time=60, category="crafting",
             ingredients=KIT_INGREDIENTS, results=[("bte-stargate-construction-kit", 1)])
    item = t.prototype("item", "bte-stargate-construction-kit")
    if item:
        t.check("kit places the construction site", item.get("place_result"), "bte-stargate-construction-site")
        t.check("kit stack size", item.get("stack_size"), 1)
        t.check("kit weight", item["weight"], 1000 * KG)
        lift = t.raw["utility-constants"]["default"]["default_rocket_lift_weight"]
        t.check("kits per cargo rocket", lift // item["weight"], 1)


def check_construction_plan(t):
    """The site's slots hold one stack of filtered space per stack of each material."""
    site = t.prototype("container", "bte-stargate-construction-site")
    plan = t.prototype("mod-data", "bte-stargate-construction")
    if site is None or plan is None:
        return
    data = plan["data"]
    t.check("construction plan materials", [(r["name"], r["amount"]) for r in data["requirements"]], REQUIREMENTS)
    first_slot = 1
    for requirement in data["requirements"]:
        slots = math.ceil(requirement["amount"] / stack_size(t, requirement["name"]))
        t.check(f"{requirement['name']} slot layout", (requirement["first_slot"], requirement["slots"]), (first_slot, slots))
        first_slot += slots
    t.check("construction site slots hold the whole bill", site["inventory_size"], first_slot - 1)
    t.check("construction site slot count", site["inventory_size"], SLOTS)
    t.check("construction plan build time (ticks)", data["build_ticks"], 3600)
    t.check("construction plan stages", data["stages"], 6)
    # Whole stacks, so a delivery can never exceed the bill.
    t.check("every bulk amount is a whole number of stacks",
            [(r["name"], r["amount"] % stack_size(t, r["name"])) for r in data["requirements"]],
            [(name, 0) for name, _ in REQUIREMENTS])
    t.check("construction site inventory has filters", site.get("inventory_type"), "with_filters_and_bar")
    t.check("construction site ignores quality slot bonus", site.get("quality_affects_inventory_size"), False)
    for name, _ in REQUIREMENTS:
        t.check(f"{name} is a valid item", any(name in t.raw.get(type_name, {}) for type_name in ITEM_TYPES), True)


def check_buildings(t):
    remnants = t.prototype("corpse", "bte-stargate-remnants")
    if remnants:
        t.check("remnants lie on the remnants layer", remnants.get("final_render_layer"), "remnants")
    for name in ("locomotive", "cargo-wagon", "fluid-wagon", "artillery-wagon"):
        wreck = t.prototype("corpse", f"bte-stargate-{name}-remnants")
        if wreck:
            t.check(f"the wreck of a {name} lies on the gate's floor", wreck.get("final_render_layer"), "lower-object")
    for type_name, name in [("container", BUILDINGS[0]), ("assembling-machine", BUILDINGS[2])]:
        building = t.prototype(type_name, name)
        if building:
            t.check(f"{name} leaves the gate's remnants", building.get("corpse"), "bte-stargate-remnants")
    site = t.prototype("container", "bte-stargate-construction-site")
    assembling = t.prototype("simple-entity-with-owner", "bte-stargate-assembling")
    gate = t.prototype("assembling-machine", "bte-stargate")
    for name, entity in zip(BUILDINGS, (site, assembling, gate)):
        if entity is None:
            continue
        t.check(f"{name} footprint", t.footprint(entity), (14, 14))
        # The 2x2 grid snaps the origin to even coordinates; the building's centre is one tile south-east of it,
        # so the rails (odd coordinates) and the 4 | rail | gap | rail | 4 layout fall on whole rail cells.
        t.check(f"{name} collision box", entity["collision_box"], [[-5.9, -5.9], [7.9, 7.9]])
        t.check(f"{name} selection box", entity["selection_box"], [[-6, -6], [8, 8]])
        t.check(f"{name} builds on the rails' 2x2 grid", entity.get("build_grid_size"), 2)
        t.check(f"{name} requires planetary gravity", entity.get("surface_conditions"),
                [{"property": "gravity", "min": 0.1}] if PROFILE is SPACE_AGE else None)
    if site:
        t.check("construction site returns the kit when mined", site.get("minable", {}).get("result"),
                "bte-stargate-construction-kit")
    for name, entity in (("assembling gate", assembling), ("gate", gate)):
        if entity is None:
            continue
        t.check(f"{name} cannot be mined", "minable" in entity, False)
        t.check(f"{name} cannot be deconstructed", "not-deconstructable" in entity.get("flags", []), True)
        t.check(f"{name} is not blueprintable", "not-blueprintable" in entity.get("flags", []), True)
        t.check(f"{name} cannot be copy-pasted", entity.get("allow_copy_paste"), False)
    if assembling:
        t.check("assembling gate starts on its first picture", assembling.get("random_variation_on_create"), False)
    if gate:
        # A hidden no-op recipe lets the engine handle the hum.
        t.check("gate is powered through its capacitor", gate.get("energy_source", {}).get("type"), "void")
        t.check("gate runs the portal recipe", gate.get("fixed_recipe"), "bte-stargate-portal")
        hum = gate["working_sound"]
        t.check("gate loops the base hum at a fixed volume",
                (hum["sound"]["filename"], hum["sound"]["volume"], hum["fade_in_ticks"], hum["fade_out_ticks"]),
                ("__bte-stargate__/resources/audio/stargate-hum.ogg", 0.8, 0, 0))
        t.check("gate takes no modules", gate.get("module_slots", 0), 0)
        t.check("gate has a circuit connection", "circuit_connector" in gate and gate.get("circuit_wire_max_distance", 0) > 0, True)
        t.check("characters can walk into the gate",
                sorted(set(gate.get("collision_mask", {}).get("layers", {"player": True})) & {"player", "is_object"}), [])
    # The permanent machinery and temporary receiving barriers leave rails and trains clear.
    for name in ("bte-stargate-side-block", "bte-stargate-cabinet-block", "bte-stargate-rack-block", "bte-stargate-receive-block"):
        barrier = t.prototype("simple-entity-with-owner", name)
        if barrier:
            t.check(f"{name} is on the barrier layer only", barrier.get("collision_mask", {}).get("layers"), {"bte-stargate-barrier": True})
            if name == "bte-stargate-receive-block":
                t.check("receiving barrier fills the 6 by 2.5 tile portal", barrier["collision_box"], [[-3, -1.25], [3, 1.25]])
    for kind, name, expected in (("character", "character", True), ("spider-leg", "spidertron-leg-1", True),
                                 ("car", "car", True), ("car", "tank", True), ("unit", "small-biter", True)):
        entity = t.prototype(kind, name)
        if entity:
            t.check(f"{name} collides with the gate's barriers: {expected}",
                    "bte-stargate-barrier" in entity.get("collision_mask", {}).get("layers", {}), expected)
    capacitor = t.prototype("electric-energy-interface", "bte-stargate-capacitor")
    if capacitor:
        source = capacitor.get("energy_source", {})
        t.check("capacitor draws as an ordinary consumer, not accumulator storage", source.get("usage_priority"), "secondary-input")
        t.check("capacitor charges at up to 1.25 GW (upkeep, leak, and 200 MW) and gives nothing back",
                (source.get("input_flow_limit"), source.get("output_flow_limit")), ("1250MW", "0W"))
        t.check("capacitor covers the gate", capacitor.get("collision_box"), [[-6.9, -6.9], [6.9, 6.9]])
        t.check("capacitor collides with nothing", capacitor.get("collision_mask", {}).get("layers"), {})
    power = t.prototype("mod-data", "bte-stargate-power")
    t.check("gate discharges for one second before veil formation", power and power["data"]["discharge_ticks"], 60)
    t.check("receiving veil holds for three seconds after the last arrival", power and power["data"]["receive_hold_ticks"], 180)
    t.check("a gate stores 10 GJ, upkeep 1 GW, charges at 1 GW, refills at 200 MW",
            power and [power.get("data", {}).get(k) for k in ("capacity", "upkeep", "charge_rate", "refill")], [10e9, 1e9, 1e9, 200e6])
    for event in ("changed", "connection-changed", "traveler-crossed", "train-crossed"):
        t.prototype("custom-event", f"bte-on-stargate-{event}")
    # Copies that other mods make of the gate are recognized by its recipe (scripts/buildings.lua).
    t.check("only the gate has the gate's recipe",
            [name for name, machine in t.raw.get("assembling-machine", {}).items() if machine.get("fixed_recipe") == "bte-stargate-portal"],
            ["bte-stargate"])
    cold = t.prototype("mod-data", "bte-stargate-cold-planets")
    t.check("planets that are cold by nature", dict(cold["data"]) if cold and cold["data"] else {},
            {name: True for name, planet in t.raw.get("planet", {}).items() if planet.get("entities_require_heating")})
    cost = t.prototype("mod-data", "bte-stargate-travel-cost")
    t.check("travel cost of 100 MJ per tonne up to 15,000 km, and the weights the README lists in kg",
            cost and [cost["data"].get(k) for k in ("energy_per_tonne", "reference_distance", "character", "car", "spidertron", "locomotive", "wagon", "creature", "fluid")],
            [100e6, 15000, 500, 1000, 2000, 2000, 1000, 1000, 0.1])
    t.check("tanks weigh 2 t", cost and cost["data"].get("names"), {"tank": 2000})
    t.check("small creatures weigh 0.5 t", cost and [cost["data"].get(k) for k in ("small_creature", "small_creature_health")], [500, 100])
    light = {name for kind in ("unit", "spider-unit") for name, unit in t.raw.get(kind, {}).items()
             if unit.get("max_health", 10) <= 100 and not unit.get("hidden")}
    t.check("small creatures are those the README lists", light - {"small-wriggler-pentapod", "small-wriggler-pentapod-premature"},
            {"small-biter", "medium-biter", "small-spitter", "medium-spitter"})
    # Opening and shutdown never swap walls. Every power/frost state keeps the selected base,
    # below the back veil, with only the upper arch above travellers. The north corners' devices sort
    # with other entities, so what stands behind them is drawn behind them.
    for label, layer in (("body", "floor-mechanics"), ("top", "elevated-object"), ("devices", "object")):
        companion = t.prototype("simple-entity-with-owner", f"bte-stargate-{label}")
        if not companion:
            continue
        t.check(f"{label} collides with nothing", companion.get("collision_mask", {}).get("layers"), {})
        order = {"body": "inner walls stay under the back veil throughout shutdown", "top": "arch stays above travellers",
                 "devices": "corner devices sort by position"}[label]
        t.check(order, companion.get("render_layer"), layer)
        t.check(f"{label} keeps its variation", companion.get("random_variation_on_create"), False)
        layouts = [("main", []), ("main-single", []), ("main-double", ["chevrons-right"]),
                   ("main-double", ["chevrons-left"])] if label == "body" else [(label, [])]
        glow = {"body": "glow-lights", "top": "glow-lights-high", "devices": "glow-lights-devices"}[label]
        variations = companion.get("pictures", [])
        # A lit, a frozen, and an unlit picture (no power reaches the gate) per layout.
        t.check(f"{label} has three pictures per layout", len(variations), 3 * len(layouts))
        for n, variation in enumerate(variations):
            lit, unlit = n % 3 == 0, n % 3 == 2
            base, arrows = layouts[n // 3]
            sprites = variation["layers"]
            suffix = base.removeprefix("main") if label == "body" else ""
            # Every layout is the plain gate with the one track strip on each lane, frozen or not.
            strips = ["track"] * {"": 0, "-single": 1, "-double": 2}[suffix]
            ground = ["main"] + strips if label == "body" else [base]
            if unlit:
                parts = ground
            elif lit:
                # The lamps every layout shows, the lamp pieces its tracks leave in view, then the locks.
                pieces = {"": 3, "-single": 1, "-double": 1}[suffix] if label == "body" else 0
                lights = glow if label == "body" else glow + suffix
                parts = ground + [lights] + ["glow-lights-lanes"] * pieces + {"body": ["glow-locks"], "top": ["glow-locks-high"], "devices": []}[label]
            elif label == "body":
                parts = ["frost"] + strips
            else:
                parts = [f"{label}-frozen"]
            t.check(f"{label} variation {n + 1} sheets", [s["filename"].rsplit("stargate-", 1)[-1] for s in sprites],
                    [f"{name}.png" for name in parts + arrows])
            if lit:
                lamps = sprites[len(ground):len(ground) + 1 + pieces]
                t.check(f"{label} lamps glow", {(s.get("blend_mode"), s.get("draw_as_glow")) for s in lamps}, {("additive", True)})
                t.check(f"{label} lamps, and nothing else, take their color at runtime",
                        [s for s in sprites if s.get("apply_runtime_tint")], lamps)
            lanes = iter([-2, 2] if suffix == "-double" else [0])
            for sprite in sprites:
                name = sprite["filename"].rsplit("/", 1)[-1]
                t.sprite_sheet(f"{label} {name}", sprite)
                if name == "stargate-glow-lights-lanes.png":
                    # A piece of the lanes sheet, found by where it starts; its own shift is in that .lua.
                    piece = lane_pieces(t)[sprite.get("x", 0)]
                    t.check(f"{label} lamp piece fits its sheet", sprite["x"] + sprite["width"] <= png_size(
                        t.mods["bte-stargate"] / "graphics/entity/stargate/stargate-glow-lights-lanes.png")[0], True)
                    t.check(f"{label} lamp piece {piece['name']} size", (sprite["width"], sprite["height"]), (piece["width"], piece["height"]))
                    shift = piece["shift"]
                else:
                    shift = exported_shift(t, sprite["filename"])
                lane = next(lanes) if name == "stargate-track.png" else 0
                # Two tracks keep only the upper locks: the top rows of the sheet, centred that much higher.
                crop = (sprite["height"] - png_size(t.mods["bte-stargate"] / "graphics/entity/stargate/stargate-glow-locks.png")[1]) / 2 / 64 \
                    if name == "stargate-glow-locks.png" else 0
                t.check(f"{label} {name} shift puts the picture on the gate", [round(v, 4) for v in sprite["shift"]],
                        [round(shift[0] + lane, 4), round(shift[1] + (6.5 if label == "devices" else -2) + crop, 4)])
    # Station mode (scripts/railway.lua): vanilla rails only the script places, on the rail layer alone so
    # they fit inside the gate yet still block and join player rails, and an invisible station.
    rail = t.prototype("straight-rail", "bte-stargate-rail")
    if rail:
        t.check("station rail is on the rail layer only", rail.get("collision_mask", {}).get("layers"), {"rail": True})
        t.check("station rail cannot be mined", "minable" in rail, False)
        vanilla = dict(t.prototype("straight-rail", "straight-rail").get("pictures", {}))
        pictures = dict(rail.get("pictures", {}))
        layers = pictures.pop("render_layers", {})
        vanilla.pop("render_layers", None)
        t.check("station rail keeps the vanilla look", pictures == vanilla, True)
        # Never drawn: the gate draws its own track on a ramp in the ground picture.
        t.check("station rail is drawn under the ground", set(layers.values()), {"zero"})
    splash = t.raw.get("animation", {}).get("bte-stargate-splash")
    t.check("each train carriage's splash exists, 16 frames", splash and splash.get("frame_count"), 16)
    hidden = t.prototype("straight-rail", "bte-stargate-rail-hidden")
    if hidden:
        t.check("hidden rail is drawn under the ground", set(hidden.get("pictures", {}).get("render_layers", {}).values()), {"zero"})
        t.check("hidden rail is on the rail layer only", hidden.get("collision_mask", {}).get("layers"), {"rail": True})
    station = t.prototype("train-stop", "bte-stargate-station")
    if station:
        t.check("station collides with nothing", station.get("collision_mask", {}).get("layers"), {})
        t.check("station cannot be mined", "minable" in station, False)
        t.check("station is not blueprintable", "not-blueprintable" in station.get("flags", []), True)
    # Station interlocks and player readouts use independent, script-owned combinators.
    for name in ("bte-stargate-entry-control", "bte-stargate-circuit-output"):
        control = t.prototype("constant-combinator", name)
        if control:
            t.check(f"{name} is hidden", control.get("hidden"), True)
            t.check(f"{name} is not selectable", control.get("selectable_in_game"), False)
            t.check(f"{name} is not blueprintable", "not-blueprintable" in control.get("flags", []), True)
            t.check(f"{name} collides with nothing", control.get("collision_mask", {}).get("layers"), {})
    train_block = t.prototype("simple-entity-with-owner", "bte-stargate-train-block")
    if train_block:
        t.check("train barrier is hidden", train_block.get("hidden"), True)
        t.check("train barrier is not selectable", train_block.get("selectable_in_game"), False)
        t.check("train barrier is not blueprintable", "not-blueprintable" in train_block.get("flags", []), True)
        t.check("train barrier uses its own collision layer only",
                train_block.get("collision_mask", {}).get("layers"), {"bte-stargate-train-barrier": True})
        t.check("train barrier spans the departure lane at the ring",
                train_block.get("collision_box"), [[-0.9, -0.5], [0.9, 0.5]])
        for stock_type in ("locomotive", "cargo-wagon", "fluid-wagon", "artillery-wagon"):
            stock = t.prototype(stock_type, stock_type)
            if stock:
                t.check(f"{stock_type} collides with train barrier",
                        "bte-stargate-train-barrier" in stock.get("collision_mask", {}).get("layers", {}), True)
        for other_type, other_name in (("character", "character"), ("car", "car"), ("car", "tank"),
                                       ("spider-vehicle", "spidertron"), ("unit", "small-biter")):
            other = t.prototype(other_type, other_name)
            if other:
                t.check(f"{other_name} ignores train barrier",
                        "bte-stargate-train-barrier" in other.get("collision_mask", {}).get("layers", {}), False)
    flame = t.prototype("animation", "bte-stargate-wreck-flame")
    if flame:
        t.check("wreck flames animate without igniting a real fire", flame.get("frame_count", 0) > 1, True)

    # The tug (scripts/railway.lua): an invisible locomotive with almost no length and no fuel.
    tug = t.prototype("locomotive", "bte-stargate-tug")
    if tug:
        t.check("tug is hidden", tug.get("hidden"), True)
        t.check("tug cannot be mined", "minable" in tug, False)
        t.check("tug is not blueprintable", "not-blueprintable" in tug.get("flags", []), True)
        t.check("tug is not selectable", tug.get("selectable_in_game"), False)
        t.check("a tug never catches on a train barrier",
                "bte-stargate-train-barrier" in tug.get("collision_mask", {}).get("layers", {}), False)
        t.check("tug needs no fuel", tug.get("energy_source", {}).get("type"), "void")
        t.check("tug takes almost no rail", (tug.get("connection_distance"), tug.get("joint_distance")), (0, 0.1))
    portal = t.raw.get("recipe", {}).get("bte-stargate-portal")
    t.check("portal recipe exists", portal is not None, True)
    if portal:
        t.check("portal recipe is hidden", portal.get("hidden"), True)
        t.check("portal recipe has no ingredients or results",
                (portal.get("ingredients") or [], portal.get("results") or []), ([], []))
        t.check("portal recipe category", portal.get("categories"), ["bte-stargate-portal"])
    t.check("gate is sturdier than the site", (gate or {}).get("max_health", 0) > (site or {}).get("max_health", 0), True)


def lane_pieces(t):
    """The lamp pieces tools/sprites/stargate-lamps-bake.mjs cut out, keyed by where each starts in its sheet."""
    text = (t.mods["bte-stargate"] / "graphics/entity/stargate/stargate-glow-lights-lanes.lua").read_text()
    pattern = r"(\w+) = \{x = (\d+), y = \d+, width = (\d+), height = (\d+), shift = \{(-?[\d.e-]+), (-?[\d.e-]+)\}\}"
    return {int(m[2]): {"name": m[1], "width": int(m[3]), "height": int(m[4]), "shift": [float(m[5]), float(m[6])]}
            for m in re.finditer(pattern, text)}


def exported_shift(t, filename):
    """The shift a generated sheet's .lua file records, which util.sprite_load adds to the prototype's own."""
    match = re.fullmatch(r"__([^/]+)__/(.+)\.png", filename)
    text = (t.mods[match[1]] / f"{match[2]}.lua").read_text()
    found = re.search(r"shift = \{(-?[\d.]+), (-?[\d.]+)\}", text)
    return [float(found[1]), float(found[2])]


def check_graphics(t):
    """Original tools/sprites art: platform and ring in main and shadow, with an additive light layer on the gate.

    The assembling gate has one picture per build stage, which the runtime switches between.
    """
    arc = t.prototype("beam", "bte-stargate-charge-arc")
    if arc:
        t.check("charging arc is purely visual", (arc.get("action"), arc.get("working_sound")), (None, None))
    suffixes = ("glow-lights.png", "main.png", "frozen.png", "shadow.png")

    def layers(sprites):
        return [(next(x for x in suffixes if s["filename"].endswith(x)), bool(s.get("draw_as_shadow"))) for s in sprites]

    plain = [("main.png", False), ("shadow.png", True)]
    frozen = [("frozen.png", False), ("shadow.png", True)]
    site = t.prototype("container", "bte-stargate-construction-site")
    assembling = t.prototype("simple-entity-with-owner", "bte-stargate-assembling")
    gate = t.prototype("assembling-machine", "bte-stargate")
    pictures = {}
    if site:
        pictures["construction site"] = [site["picture"]]
    if assembling:
        pictures.update({f"assembling stage {n}": [p] for n, p in enumerate(assembling["pictures"][:6], 1)})
        pictures.update({f"frozen assembling stage {n}": [p] for n, p in enumerate(assembling["pictures"][6:], 1)})
        # Six stages, then the same six frozen (scripts/construction.lua adds six while frozen).
        t.check("assembling gate stage pictures", len(assembling["pictures"]), 12)
        if site:
            t.check("the first build stage reuses the construction site's picture",
                    [s["filename"] for s in assembling["pictures"][0]["layers"]],
                    [s["filename"] for s in site["picture"]["layers"]])
    if gate:
        pictures["gate"] = [gate["graphics_set"]["animation"]]
        t.check("gate leaves the veil to its companions", gate["graphics_set"].get("working_visualisations"), None)
        t.check("gate freezes unless heated with 1 MW", gate.get("heating_energy"), "1MW" if PROFILE is SPACE_AGE else None)
    thermometer = t.prototype("assembling-machine", "bte-stargate-thermometer")
    if thermometer:
        t.check("thermometer needs the gate's heating", thermometer.get("heating_energy"), "1MW" if PROFILE is SPACE_AGE else None)
        t.check("thermometer collides with nothing", thermometer.get("collision_mask", {}).get("layers"), {})
    frost = t.prototype("simple-entity-with-owner", "bte-stargate-site-frost")
    if frost:
        t.check("site frost draws its frozen site", frost["picture"]["layers"][0]["filename"].endswith("construction-site-frozen.png"), True)
        t.check("site frost collides with nothing", frost.get("collision_mask", {}).get("layers"), {})
    # The console's three lights, each cut from its own part of one white sheet: the gate's role, the
    # blinking arrival light, and the charge (scripts/gate_visuals.lua).
    entities = {name: t.prototype("simple-entity-with-owner", f"bte-stargate-console{name}") for name in ("", "-incoming", "-charge")}
    if all(entities.values()):
        path = t.mods["bte-stargate"] / "graphics/entity/stargate/stargate-console.png"
        (width, alpha), height = alpha_rows(path), png_size(path)[1]
        shift = exported_shift(t, "__bte-stargate__/graphics/entity/stargate/stargate-console.png")

        def lit(x, y, w, h):
            return {(column, row) for row in range(y, min(y + h, height)) for column in range(x, x + w) if alpha[row][column]}

        role, incoming = entities[""]["picture"], entities["-incoming"]["animations"][0]
        steps = entities["-charge"]["pictures"]
        for name, entity in entities.items():
            t.check(f"console{name} render layer", entity.get("render_layer", "object"), "lower-object")
            t.check(f"console{name} collides with nothing", entity.get("collision_mask", {}).get("layers"), {})
            t.check(f"console{name} keeps its variation", entity.get("random_variation_on_create"), False)
        for sprite in [role, incoming, *steps]:
            t.check("console light comes from the white sheet", (sprite["filename"].endswith("stargate-console.png"), sprite.get("draw_as_glow")), (True, True))
            t.check("console light sits on its own lens", [round(v, 4) for v in sprite["shift"]],
                    [round(shift[0] + (sprite["x"] + (sprite["width"] - width) / 2) / 64, 4),
                     round(shift[1] - 2 + (sprite["y"] + (sprite["height"] - height) / 2) / 64, 4)])
        t.check("role and charge take their color at runtime", {s.get("apply_runtime_tint") for s in [role, *steps]}, {True})
        parts = [lit(s["x"], s["y"], s["width"], s["height"]) for s in (role, incoming, steps[-1])]
        t.check("pixels of the sheet in none of the three lights", len(lit(0, 0, width, height) - set().union(*parts)), 0)
        t.check("no light shows part of another", sum(map(len, parts)), len(set().union(*parts)))
        t.check("the arrival light goes dark between blinks",
                (incoming.get("frame_count"), len(lit(incoming["x"], incoming["y"] + incoming["height"], incoming["width"], incoming["height"]))), (2, 0))
        t.check("the charge strip has 20 steps (CHARGE_STEPS in scripts/gate_visuals.lua)", len(steps), 20)
        lengths = [len(lit(s["x"], s["y"], s["width"], s["height"])) for s in steps]
        t.check("the charge strip grows with every step", lengths[0] > 0 and all(a < b for a, b in zip(lengths, lengths[1:])), True)
        # The status lamps must not light the console, or its lights could never go dark.
        lamps_width, lamps = alpha_rows(path.with_name("stargate-glow-lights.png"))
        lamps_shift = exported_shift(t, "__bte-stargate__/graphics/entity/stargate/stargate-glow-lights.png")
        left = round((shift[0] - lamps_shift[0]) * 64 + (lamps_width - width) / 2)
        top = round((shift[1] - lamps_shift[1]) * 64 + (len(lamps) - height) / 2)
        t.check("the status lamps leave the console dark", sum(lamps[top + y][left + x] > 2 for x, y in lit(0, 0, width, height)), 0)
    # The veil, whole, twice: a back part under every entity and a front part over them all, each its
    # cover (normal blending) and its light (additive), both drawn as glow.
    for name, layer, part in (("bte-stargate-veil", "lower-object-above-shadow", "back"),
                              ("bte-stargate-veil-top", "elevated-higher-object", "front")):
        companion = t.prototype("simple-entity-with-owner", name)
        if not companion:
            continue
        t.check(f"{name} render layer", companion.get("render_layer", "object"), layer)
        t.check(f"{name} collides with nothing", companion.get("collision_mask", {}).get("layers"), {})
        variations = companion.get("animations", [{}])
        # One variation per starting frame, so scripts/gate_visuals.lua can start the loop on its first frame.
        t.check(f"{name} variations", len(variations), 48)
        t.check(f"{name} variations start on every frame", sorted(v["layers"][-1]["frame_sequence"][0] for v in variations), list(range(1, 49)))
        cover, veil = variations[0]["layers"]
        for sheet, sprite, blend in ((f"cover-veil-{part}", cover, "normal"), (f"glow-veil-{part}", veil, "additive")):
            t.check(f"{name} draws {sheet}", sprite.get("filename", "").endswith(f"stargate-{sheet}.png"), True)
            t.check(f"{name} {sheet} blending", (sprite.get("blend_mode", "normal"), sprite.get("draw_as_glow")), (blend, True))
            t.check(f"{name} {sheet} keeps step", len(sprite.get("frame_sequence", [])), 48)
            t.sprite_sheet(f"{name} {sheet}.png", sprite)
            t.check(f"{name} {sheet} shift puts the veil on the gate", [round(v, 4) for v in sprite["shift"]],
                    (lambda shift: [round(shift[0], 4), round(shift[1] - 2 + 6/64, 4)])(exported_shift(t, sprite["filename"])))
        t.check(f"{name} frames", veil.get("frame_count"), 48)
        t.check(f"{name} loops every 192 ticks", round(48 / veil.get("animation_speed", 1)), 192)
    for label, [picture] in pictures.items():
        sprites = picture["layers"]
        # The gate's building is its body (above); the gate itself draws only the shadow.
        t.check(f"{label} layers", layers(sprites),
                [("shadow.png", True)] if label == "gate" else frozen if label.startswith("frozen") else plain)
        t.check(f"{label} glow layer is additive",
                [s.get("blend_mode") for s in sprites if s["filename"].endswith("glow-lights.png")],
                [])
        for sprite in sprites:
            t.sprite_sheet(f"{label} {sprite['filename'].rsplit('/', 1)[-1]}", sprite)
            # Every sprite is shifted with the boxes, one tile south-east of the origin.
            expected = [round(v + 1, 4) for v in exported_shift(t, sprite["filename"])]
            t.check(f"{label} {sprite['filename'].rsplit('/', 1)[-1]} shift follows the box",
                    [round(v, 4) for v in sprite["shift"]], expected)
    passage = t.raw.get("animation", {}).get("bte-stargate-passage")
    t.check("no ripple animation over the veil for travellers", passage, None)
    flash = t.prototype("animation", "bte-stargate-traveller-splash")
    if flash:
        t.sprite_sheet("traveller flash", flash)
        t.check("traveller flash is centred on the body", flash.get("shift", [0, 0]), [0, 0])
        t.check("traveller flash has 12 square frames", (flash["width"], flash["height"], flash["frame_count"]), (128, 128, 12))
        t.check("traveller flash adds light over the veil", (flash.get("blend_mode"), flash.get("draw_as_glow")), ("additive", True))
    for shape in ("tall", "round"):
        glow = t.raw.get("sprite", {}).get(f"bte-stargate-traveller-{shape}")
        t.check(f"traveller {shape} glow is a light sprite", glow and glow.get("flags"), ["light"])
        if glow:
            file = re.fullmatch(r"__bte-stargate__/(.+)", glow.get("filename", ""))
            t.check(f"traveller {shape} glow file exists", bool(file) and (t.mods["bte-stargate"] / file[1]).is_file(), True)
    # The two lights must stay additive through the handover. Flattening them into normal
    # pixels hides the tracks until the open veil takes over.
    t.check("the old forming animation is gone", t.raw.get("animation", {}).get("bte-stargate-opening"), None)
    for name, sheet, seq_len, modes in (
            ("kawoosh", "stargate-kawoosh.png", 49, ["normal", "additive"] * 2),
            ("kawoosh-back", "stargate-kawoosh-cover-veil-back.png", 49, ["normal", "additive"])):
        transition = t.raw.get("animation", {}).get(f"bte-stargate-{name}")
        t.check(f"{name} animation exists", transition is not None, True)
        if not transition:
            continue
        layers = transition.get("layers", [transition])
        t.check(f"{name} uses {sheet}", layers[0].get("filename", "").endswith(sheet), True)
        t.check(f"{name} blending", [layer.get("blend_mode", "normal") for layer in layers], modes)
        if name == "kawoosh":
            # The damage area follows the visible front of the burst at frame 16. Both passes
            # must have the same tile scale and the gate's origin and veil corrections.
            x, y = exported_shift(t, layers[0]["filename"])
            for layer in layers[:2]:
                t.check("opening burst pixels per tile", 32 / layer.get("scale", 1), 16)
                t.check("opening burst aligned with gate center", layer.get("shift"), [x + 1, y + 1 + 6/64])
        for i, layer in enumerate(layers):
            label = f"{name} layer {i}"
            t.check(f"{label} glow", layer.get("draw_as_glow"), True)
            sequence = layer.get("frame_sequence", [])
            t.check(f"{label} sequence length", len(sequence), seq_len)
            if name.startswith("kawoosh"):
                t.check(f"{label} leads into loop frame zero", sequence[-4:],
                        [layer["frame_count"] - n for n in (2, 1, 0, 0)])
            t.sprite_sheet(label, layer)
    # Closing fades the open veil itself: the same sheets, placement, and blending as its companions.
    t.check("the reversed forming sheet is gone", t.raw.get("animation", {}).get("bte-stargate-closing"), None)
    for part, companion in (("back", "bte-stargate-veil"), ("front", "bte-stargate-veil-top")):
        fade = t.raw.get("animation", {}).get(f"bte-stargate-veil-fade-{part}")
        t.check(f"veil fade {part} exists", fade is not None, True)
        source = t.raw.get("simple-entity-with-owner", {}).get(companion)
        if not (fade and source):
            continue
        keys = ("filename", "width", "height", "shift", "scale", "blend_mode", "draw_as_glow", "frame_count")
        t.check(f"veil fade {part} draws the companion's layers",
                [{k: layer.get(k) for k in keys} for layer in fade["layers"]],
                [{k: layer.get(k) for k in keys} for layer in source["animations"][0]["layers"]])
        t.check(f"veil fade {part} plays the loop in order", fade["layers"][1].get("frame_sequence"), None)
    for name, icon in (("bte-stargate-construction-kit", "construction-kit"), ("bte-stargate", "stargate")):
        prototype = t.raw["item" if "kit" in name else "assembling-machine"].get(name)
        if prototype:
            t.check(f"{name} icon", prototype.get("icon"), f"__bte-stargate__/graphics/icons/{icon}.png")
    signal = t.prototype("virtual-signal", "bte-stargate-active")
    if signal:
        t.check("active gate signal icon", signal.get("icon"), "__bte-stargate__/graphics/icons/stargate-active.png")
        t.check("active gate signal is offered to players", signal.get("hidden", False), False)


def check_technology(t):
    first = "bte-stargate-experimental-gates"
    artifacts = "bte-stargate-ancient-artifacts"
    tech = t.prototype("technology", artifacts)
    if tech:
        trigger = tech.get("research_trigger", {})
        t.check("artifact discovery", trigger.get("type"), "scripted")
        t.check("artifact discovery text", trigger.get("trigger_description"),
                ["bte-stargate-technology." + PROFILE["discovery"]])
        t.check("artifacts have no science cost", tech.get("unit"), None)
        t.check("artifacts unlock no recipe", tech.get("effects") or [], [])
    t.technology(first, count=1000, time=60, packs=STARGATE_PACKS, prerequisites=[artifacts] + PREREQUISITES,
                 unlocks=["bte-stargate-construction-kit"])
    # key: (tier, count, earlier upgrades)
    upgrades = {
        "operating-time-1": (1, 2000, []), "circuit-control": (1, 2000, []), "rail-transit": (1, 3000, []),
        "operating-time-2": (2, 3000, ["operating-time-1"]), "duplex": (2, 5000, []),
        "operating-time-3": (2, 4000, ["operating-time-2"]), "double-track": (3, 5000, ["rail-transit", "duplex"]),
        "unlimited": (3, 5000, ["operating-time-3"]), "multiple-gates": (3, 10000, []),
    }
    tiers = PROFILE["tiers"]
    names = [artifacts, first]
    for key, (tier, cost, requires) in upgrades.items():
        names.append("bte-stargate-" + key)
        packs = [pack for added, _ in tiers[:tier] for pack in added]
        if requires:
            prerequisites = ["bte-stargate-" + name for name in requires] + tiers[tier - 1][1]
        else:
            prerequisites = [first] + [tech for _, techs in tiers[:tier] for tech in techs]
        t.technology(names[-1], count=cost, time=60, packs=packs, prerequisites=prerequisites)
        # The easy research twin: tier 1 packs, 1000 units (2000 in the final tier), hidden until the map setting shows it.
        easy = "bte-stargate-easy-" + key
        names.append(easy)
        tech = t.technology(easy, count=2000 if tier == len(tiers) else 1000, time=60, packs=tiers[0][0],
                            prerequisites=["bte-stargate-easy-" + name for name in requires] or [first] + tiers[0][1])
        if tech:
            t.check(f"{easy} starts hidden", tech.get("enabled"), False)
            t.check(f"{easy} shows the upgrade's name in easy mode", tech.get("localised_name"),
                    ["bte-stargate-technology.easy-name", ["technology-name.bte-stargate-" + key]])
    t.check("all stargate technologies", t.names("technology", "bte-stargate-"), sorted(names))
