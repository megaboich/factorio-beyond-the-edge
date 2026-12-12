"""Resolved-prototype expectations for Stargate. Values mirror stargate/README.md."""

import math
import re

from prototype_checks import KG

# The bulk materials delivered to the construction site, each a whole number of stacks, the kit, and
# the technology, with Space Age and in the base game alone (BTE_VANILLA=1).
SPACE_AGE = {
    "requirements": [("tungsten-plate", 250), ("holmium-plate", 300), ("superconductor", 200), ("supercapacitor", 200)],
    "slots": 11,
    "kit": [("quantum-processor", 16), ("supercapacitor", 10), ("quality-module-3", 8), ("tungsten-plate", 50),
            ("refined-concrete", 100), ("superconductor", 50), ("holmium-plate", 50)],
    "packs": ["automation-science-pack", "logistic-science-pack", "chemical-science-pack",
              "production-science-pack", "utility-science-pack", "space-science-pack",
              "metallurgic-science-pack", "agricultural-science-pack", "electromagnetic-science-pack",
              "cryogenic-science-pack"],
    "prerequisites": ["quantum-processor", "fusion-reactor", "speed-module-3", "productivity-module-3",
                      "efficiency-module-3", "quality-module-3"],
}
BASE_GAME = {
    "requirements": [("steel-plate", 500), ("low-density-structure", 200), ("processing-unit", 200), ("accumulator", 100)],
    "slots": 13,
    "kit": [("processing-unit", 50), ("accumulator", 20), ("speed-module-3", 8), ("low-density-structure", 50),
            ("refined-concrete", 100), ("steel-plate", 100)],
    "packs": ["automation-science-pack", "logistic-science-pack", "chemical-science-pack",
              "production-science-pack", "utility-science-pack", "space-science-pack"],
    "prerequisites": ["space-science-pack", "speed-module-3", "productivity-module-3", "efficiency-module-3"],
}
# Space Age with Quality switched off: efficiency modules replace quality modules.
NO_QUALITY = {
    "kit": [("efficiency-module-3", 8) if name == "quality-module-3" else (name, n) for name, n in SPACE_AGE["kit"]],
    "prerequisites": [p for p in SPACE_AGE["prerequisites"] if p != "quality-module-3"],
}
# tests/mods/bte-stargate-bill-test replaces the bill with 150 iron plates, rounded up to 2 stacks.
OVERRIDDEN = {"requirements": [("iron-plate", 200)], "slots": 2}
ITEM_TYPES = ["item", "module", "capsule", "tool", "ammo", "armor", "gun", "repair-tool",
              "item-with-entity-data", "rail-planner", "spidertron-remote", "space-platform-starter-pack"]
BUILDINGS = ["bte-stargate-construction-site", "bte-stargate-assembling", "bte-stargate"]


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
    check_graphics(t)
    check_gui_sprites(t)
    check_technology(t)
    t.locale("bte-")


def check_gui_sprites(t):
    """The gate window shows a diagram for each station mode (scripts/gui.lua)."""
    for mode in ("single", "right", "left"):
        sprite = t.prototype("sprite", f"bte-stargate-station-{mode}")
        if sprite:
            t.check(f"station {mode} diagram", sprite.get("filename"),
                    f"__bte-stargate__/graphics/gui/station-{mode}.png")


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
        # The gate is an assembling machine on a hidden no-op recipe, for its power, circuit condition, and veil.
        t.check("gate is powered through its capacitor", gate.get("energy_source", {}).get("type"), "void")
        t.check("gate runs the portal recipe", gate.get("fixed_recipe"), "bte-stargate-portal")
        t.check("gate takes no modules", gate.get("module_slots", 0), 0)
        t.check("gate has a circuit connection", "circuit_connector" in gate and gate.get("circuit_wire_max_distance", 0) > 0, True)
        t.check("characters can walk into the gate",
                sorted(set(gate.get("collision_mask", {}).get("layers", {"player": True})) & {"player", "is_object"}), [])
    # The barriers over the machinery stop characters, spidertron legs, and vehicles.
    for name in ("bte-stargate-side-block", "bte-stargate-cabinet-block", "bte-stargate-rack-block"):
        barrier = t.prototype("simple-entity-with-owner", name)
        if barrier:
            t.check(f"{name} is on the barrier layer only", barrier.get("collision_mask", {}).get("layers"), {"bte-stargate-barrier": True})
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
    t.check("a gate stores 10 GJ, upkeep 1 GW, charges at 1 GW, refills at 200 MW",
            power and [power.get("data", {}).get(k) for k in ("capacity", "upkeep", "charge_rate", "refill")], [10e9, 1e9, 1e9, 200e6])
    for name in ("bte-stargate-open", "bte-stargate-close", "bte-stargate-depart", "bte-stargate-arrive",
                 "bte-stargate-car-in", "bte-stargate-car-out"):
        sound = t.raw.get("sound", {}).get(name)
        t.check(f"{name} sound exists", sound is not None, True)
        if sound:
            file = re.fullmatch(r"__bte-stargate__/(.+)", sound.get("filename", ""))
            t.check(f"{name} file exists", bool(file) and (t.mods["bte-stargate"] / file[1]).is_file(), True)
    # Opening and shutdown never swap walls. Every power/frost state keeps the selected base,
    # below the back veil, with only the upper arch above travellers.
    for label, layer in (("body", "floor-mechanics"), ("top", "elevated-object")):
        companion = t.prototype("simple-entity-with-owner", f"bte-stargate-{label}")
        if not companion:
            continue
        t.check(f"{label} collides with nothing", companion.get("collision_mask", {}).get("layers"), {})
        order = "inner walls stay under the back veil throughout shutdown" if label == "body" else "arch stays above travellers"
        t.check(order, companion.get("render_layer"), layer)
        t.check(f"{label} keeps its variation", companion.get("random_variation_on_create"), False)
        layouts = [("main", []), ("main-single", []), ("main-double", ["chevrons-right"]),
                   ("main-double", ["chevrons-left"])] if label == "body" else [("top", [])]
        glow = "glow-lights" if label == "body" else "glow-lights-high"
        variations = companion.get("pictures", [])
        # Three lit states per layout, then one unlit variation per layout (no power reaches the gate),
        # then one yellow starting-up variation per layout.
        t.check(f"{label} has three states, an unlit and a starting picture per layout", len(variations), 5 * len(layouts))
        lit = 3 * len(layouts)
        for n, variation in enumerate(variations):
            starting = n >= lit + len(layouts)
            unlit = lit <= n < lit + len(layouts)
            base, arrows = layouts[n - lit - len(layouts)] if starting else layouts[n - lit] if unlit else layouts[n // 3]
            sprites = variation["layers"]
            suffix = base.removeprefix("main") if label == "body" else ""
            if unlit:
                parts = [base]
            elif starting or n % 3 < 2:
                parts = [base, glow + suffix, "glow-locks" + (suffix if label == "body" else "-high")]
            elif label == "body":
                parts = ["frost"] + (["frozen-ramp" + suffix] if suffix else [])
            else:
                parts = ["top-frozen"]
            t.check(f"{label} variation {n + 1} sheets", [s["filename"].rsplit("stargate-", 1)[-1] for s in sprites],
                    [f"{name}.png" for name in parts + arrows])
            if starting or (not unlit and n % 3 < 2):
                lamp = sprites[1]
                t.check(f"{label} lamps glow", (lamp.get("blend_mode"), lamp.get("draw_as_glow")), ("additive", True))
                ready = variations[0 if starting else (n // 3) * 3]["layers"][1].get("tint")
                t.check(f"{label} alarm and start-up change tint", lamp.get("tint") != ready, starting or n % 3 == 1)
            for sprite in sprites:
                name = sprite["filename"].rsplit("/", 1)[-1]
                t.sprite_sheet(f"{label} {name}", sprite)
                shift = exported_shift(t, sprite["filename"])
                t.check(f"{label} {name} shift puts the picture on the gate", [round(v, 4) for v in sprite["shift"]],
                        [round(shift[0], 4), round(shift[1] - 2, 4)])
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
    # The tug (scripts/railway.lua): an invisible locomotive with almost no length and no fuel.
    tug = t.prototype("locomotive", "bte-stargate-tug")
    if tug:
        t.check("tug is hidden", tug.get("hidden"), True)
        t.check("tug cannot be mined", "minable" in tug, False)
        t.check("tug is not blueprintable", "not-blueprintable" in tug.get("flags", []), True)
        t.check("tug is not selectable", tug.get("selectable_in_game"), False)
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
        # One variation per starting frame, so scripts/gate.lua can start the loop on its first frame.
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
    t.check("passage animation exists", passage is not None, True)
    if passage:
        t.check("passage is an additive glow of 32 frames",
                (passage.get("blend_mode"), passage.get("draw_as_glow"), passage.get("frame_count")), ("additive", True, 32))
        t.sprite_sheet("passage glow-passage.png", passage)
    # Opening and closing share one baked half-res sheet (closing plays opening in reverse).
    for name, seq_len in (("opening", 16), ("closing", 15)):
        transition = t.raw.get("animation", {}).get(f"bte-stargate-{name}")
        t.check(f"{name} animation exists", transition is not None, True)
        if transition:
            t.check(f"{name} uses stargate-opening.png", transition.get("filename", "").endswith("stargate-opening.png"), True)
            t.check(f"{name} blending and glow", (transition.get("blend_mode", "normal"), transition.get("draw_as_glow")), ("normal", True))
            t.check(f"{name} sequence length", len(transition.get("frame_sequence", [])), seq_len)
            t.sprite_sheet(f"{name} stargate-opening.png", transition)
    for name, icon in (("bte-stargate-construction-kit", "construction-kit"), ("bte-stargate", "stargate")):
        prototype = t.raw["item" if "kit" in name else "assembling-machine"].get(name)
        if prototype:
            t.check(f"{name} icon", prototype.get("icon"), f"__bte-stargate__/graphics/icons/{icon}.png")


def check_technology(t):
    t.technology("bte-stargate-experimental-gates", count=1000, time=60, packs=STARGATE_PACKS,
                 prerequisites=PREREQUISITES,
                 unlocks=["bte-stargate-construction-kit"])
    t.technology("bte-stargate-controlled-jumps", count=2000, time=60, packs=STARGATE_PACKS,
                 prerequisites=["bte-stargate-experimental-gates"])
    controlled = t.prototype("technology", "bte-stargate-controlled-jumps")
    if controlled:
        # Closed until the first jump (scripts/gate.lua, Gate.record_jump), but shown in the tree.
        t.check("controlled jumps starts disabled", controlled.get("enabled"), False)
        t.check("controlled jumps is shown while disabled", controlled.get("visible_when_disabled"), True)
    t.technology("bte-stargate-rail-transit", count=5000, time=60, packs=STARGATE_PACKS,
                 prerequisites=["bte-stargate-controlled-jumps"])
    t.check("all stargate technologies", t.names("technology", "bte-stargate-"), [
        "bte-stargate-controlled-jumps",
        "bte-stargate-experimental-gates",
        "bte-stargate-rail-transit",
    ])
