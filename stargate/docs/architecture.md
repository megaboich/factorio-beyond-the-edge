# Stargate: Architecture and grid geometry

Technical reference for the **Beyond the Edge: Stargate** entity lifecycle, `2×2` rail-grid alignment, ground and elevated rendering layers, collision barriers, Aquilo frost mechanics, and 3D sprite geometry. Gameplay mechanics, recipes, and power figures are documented in the [Stargate manual](../README.md).

## Rail-grid alignment and `(1, 1)` center offset

All three Stargate buildings (`bte-stargate-construction-site`, `bte-stargate-assembling`, and `bte-stargate`) share a `14×14` footprint configured with `build_grid_size = 2`, the same `2×2` placement grid used by Factorio rails.

In Factorio's placement engine, an even-width entity on a `2×2` grid always snaps its origin (`entity.position`) to **even** tile coordinates, whereas straight rails snap their centerlines to **odd** tile coordinates. Centering a `14`-tile-wide building symmetrically on `(0, 0)` would place its edges and internal lanes half a rail cell out of alignment.

To place the gate's outer edges on whole rail cell boundaries and align both internal rail beds onto odd coordinates (`4` tiles side apron | `2`-tile rail | `2`-tile center median | `2`-tile rail | `4` tiles side apron), all bounding boxes and sprite shifts are offset **one tile southeast** from `entity.position`:

- **Collision box:** `{{-5.9, -5.9}, {7.9, 7.9}}`
- **Selection box:** `{{-6.0, -6.0}, {8.0, 8.0}}`
- **True geometric center (`CENTER`):** `entity.position + (1, 1)`
- **Sprite shift:** Every exported layer shift adds `{1, 1}` (verified automatically in `stargate/tests/prototypes.py`).

## Three-stage construction lifecycle

Construction replaces three entities in place at identical coordinates while preserving force, quality, and health fraction (`scripts/construction.lua`, `prototypes/construction.lua`, `data-final-fixes.lua`):

1. **Construction Site (`bte-stargate-construction-site`):** A `container` whose slot count and item filters are computed in `data-final-fixes.lua` from resolved stack sizes and published via the `bte-stargate-construction` `mod-data` prototype (`11` slots total: `5` Tungsten Plate, `3` Holmium Plate, `1` Superconductor, `2` Supercapacitor; `quality_affects_inventory_size = false`). Because Factorio containers have no partial-stack insertion limit, requiring exact stack multiples prevents inserter or robot overfill without fragile slot-swapping scripts. (If another mod alters stack sizes unevenly, runtime completion consumes the bill and spills any surplus beside the pad.)
2. **Assembling Stargate (`bte-stargate-assembling`):** Once a `30`-tick check detects a complete bill, the site is replaced by a non-minable `simple-entity-with-owner` cycling `graphics_variation` (`1` through `6`) across `build_ticks` (`3,600` ticks / `60 s`). Stage `1` reuses the Construction Site sprite so the transition is visually seamless, while two `LuaRendering` rectangles draw a progress bar on `entity-info-icon-above` (clearing the tall ring).
3. **Finished Stargate (`bte-stargate`):** A permanent `assembling-machine` (`20,000` health, `gravity >= 0.1`, non-minable, non-deconstructable) locked to a hidden zero-ingredient `bte-stargate-portal` recipe on a `void` energy source. Using an `assembling-machine` provides native circuit-network `Engage when` control (`LuaGenericOnOffControlBehavior`) and native Aquilo freezing (`heating_energy = "1MW"`).

## Ground artwork and elevated arch

The six-tile passage between the side barriers keeps ground travellers in the middle of the ring. The deck, machinery, inner walls and ramp are one ground picture: a traveller draws over that picture wherever they stand. Only the upper arch and the front veil draw above travellers. Every layout uses the same ordering throughout opening and shutdown.

| Companion / layer | Render layer | Anchor position | Visual role |
| --- | --- | --- | --- |
| `bte-stargate` (`shadow.png`) | Ground shadow | Gate origin | External cast shadow only; self-shadow is already in the base. |
| `bte-stargate-body` | `floor-mechanics` | Ring plane (`CENTER + (0, 2)`) | One base per layout (plain, single, double). Double layouts share a base and add their direction arrows. Each has three variations: cyan, red or frozen. |
| `bte-stargate-top` | `elevated-object` | Ring plane (`CENTER + (0, 2)`) | Upper arc of the ring and high lamps (`glow-lights-high`), drawn above `under-elevated` Spidertron bodies just like Space Age elevated rails. |
| `bte-stargate-veil` / `-veil-top` | `lower-object-above-shadow` / `elevated-higher-object` | Ring plane (`CENTER + (0, 2)`) | The veil's back part, under every entity, and its front part over them all, each whole: its cover and its `48`-frame (`192`-tick) light, plus a steady `rendering.draw_light` while open; `30`-frame opening and `18`-frame closing animations in the same two parts bridge transitions (see [The veil](#the-veil)). |
| `render_mode = "chart"` sprite | Map chart | `CENTER` | Displays `bte-stargate-map` (closed) or `bte-stargate-map-open` (active) in map view, where hidden companions are omitted. |

The base sheets show dark, matte lenses. Neutral status masks take the cyan or red power tint. The nine amber chevrons have separate `glow-locks` sheets and retain their colour during an alarm. Each lower mask keeps clear of its layout's ramp. Clipping planes keep lights from appearing in both `body` and `top`. Frozen gates omit both sets of lights.

## Collision barriers and portal trigger zone

To let characters walk freely across the concrete basin while blocking movement through heavy side hardware:

- `bte-stargate` omits `player` and `is_object` from its `collision_mask` (retaining `object` so external buildings and player rails still collide with the footprint).
- `scripts/gate.lua` places hidden indestructible barrier entities (`bte-stargate-side-block` along the east and west capacitor/tower strips beyond `|x| = 3`, plus `bte-stargate-cabinet-block` and `bte-stargate-rack-block` on the front corners) colliding exclusively on a custom `bte-stargate-barrier` layer.
- `data-final-fixes.lua` adds `bte-stargate-barrier` to every ground `character`, `car`, `spider-leg`, and `unit` that already collides with `player`, leaving flying modded entities unobstructed.
- The active **portal zone** spans `|dx| <= 3.0` (wall-to-wall between the side barriers so vehicles hugging a tower cannot slip past) and from `1.0` tile north to `1.5` tiles south of the ring plane (`2.5` tiles deep, exceeding the distance a high-speed car on refined concrete covers between `3`-tick checks). Arrivals emerge `1.9` tiles south of the ring (`dx = 0` on foot/double-track gates, `dx = -2.5` beside the center rail on single-track gates).

## Power bank and Aquilo frost

- **Capacitor companion (`bte-stargate-capacitor`):** A footprint-wide, zero-collision `electric-energy-interface` (`secondary-input`, up to `1.25 GW` input, `0 W` output) driven by `scripts/power_bank.lua` using parameters from `bte-stargate-power` (`10 GJ` capacity, `1 GW` upkeep, `1 GW` charge rate, `200 MW` running refill; see [Power bank mechanics](../../docs/power.md)). Settled full gates enter C++ direct-draw mode after `5 s` and leave `storage.active_gates`, while disengaged gates without `keep_charged` zero their interface and compute exponential decay analytically from `decay_from`.
- **Aquilo freezing (`heating_energy = "1MW"`):** Finished gates freeze natively when unheated on Aquilo (`entity.frozen`), halting charging, keeping the portal closed, selecting one shared frosted base and a frosted upper arch, both without status lamps. Station layouts layer only their cropped ramp over this base; neither the whole frozen building nor a floor-frost companion is duplicated for tracks. Because Factorio never freezes `container` or `simple-entity-with-owner` prototypes, Construction Sites and Assembling Stargates spawn a hidden zero-collision `assembling-machine` (`bte-stargate-thermometer`, `1 MW` heating) over their footprint (`storage.cold`) to drive visual frost overlays (`bte-stargate-site-frost` and assembling variations `7–12`) while still accepting deliveries and completing assembly.

## 3D model notes

All Stargate sprites (`construction-site`, `assembling-1..5`, `stargate`, `remnants`, icons, and map markers) are rendered from `tools/sprites/lib/stargate-parts.js` and `models/stargate*.js` (commands in [`docs/dev/generated-assets.md`](../../docs/dev/generated-assets.md); interactive layer/audio preview in `tools/sprites/stargate-showcase.html`). Vertical structures apply a subtle inward `lean()` above `y = 0` so side faces remain readable under orthographic projection, and concrete basin tiles sample vanilla `refined-concrete.png` via `FACTORIO_DATA`.

### Blender final renders

The rear concrete apron descends from the north rim to the low bed beneath the ring over 7.75 tiles. The grade eases to level at both ends and blends into the side decks outside the rail lanes. The former vertical rear wall read as a dark stripe through the portal. The rail tops follow their own ramp profile; only the supports extend down to the sloping concrete.

The building, floor, upper arc, track, station bodies, frozen pictures, and shadows are rendered by Blender Cycles (`node render.mjs ... --blender`, `tools/sprites/blender.js` and `blender.py`); the glow layers (lamps, veil, opening, closing, passage, splash) stay WebGL. Both use the same models, camera, and canvas, so every sheet keeps its WebGL size, crop, and shift, and the WebGL renderer stays the quick draft view. The page records each lit pass as a scene snapshot, Blender renders the snapshots (cached in `out/<model>.blender/` until the scene or `blender.py` changes), and the page renders the model again with Blender's images in their place.

What the port must keep, each found as an artifact in these sheets:

- Parts cut by the `top`/`low` clipping planes are left out when wholly clipped: drawn transparent, the stacks of them at the capacitors ran out of Cycles' transparent bounces, which renders opaque black.
- Each part is lifted by a different fraction of a pixel, so overlapping coplanar faces (the floor curbs at its corners) do not shadow each other black.
- Transparent parts (decals, the veil) cast no shadow and light nothing, as in WebGL; otherwise the remnants' scorch marks darken the floor twice.
- The west capacitor bank casts a short shadow from its plinth, feet and lower ribs. Parts reaching more than 0.9 tile above the rim, including the terminal busbars and overhead leads, remain visible but carry `noCastShadow` in both renderers. This keeps the cable silhouette off the rear slope.
- The shadow catcher leaves faint noise over the whole ground plane; under 2% opacity is cleared so the shadow sheet crops.
- `lib/frost.js` is rebuilt node for node, with the same value-noise construction on Blender's white noise, and the output goes through three.js's ACES curve so Blender pictures sit with the WebGL glow layers.

Blender's sky dome, camera fill, and their strengths are at the top of `blender.py`. The inside of the ring's lower arc renders darker than in WebGL, since Blender shadows the light WebGL's environment adds everywhere.

## The veil

The original portal sheets sit six sprite pixels (6/64 tile) farther south against the remodeled emitter. The rim masks and the original cover show the offset at the lower center of the double-track opening. Both veil halves, the transition, and the transit effects share the correction. The physical portal plane and rails do not move.

The open portal is a cover, a deep teal disc drawn with normal blending, under its additive light, both at the front of the ring's core, just behind the lamp circle on its front face (`VEIL_Z`, `veil()` and `veilDepth()` in `tools/sprites/lib/stargate-parts.js`): in the ring's middle plane, the 50° camera showed it a third of a tile above the lamps. The game draws it twice, each time whole: a back part (`cover-veil-back`, `glow-veil-back`) by a companion under every entity but over the track and the floor, and a front part (`-front`) by one over every entity. The back cover is at 50 %; the front cover is clear over the bottom 10 % of the disc and opaque from 90 % of the way up (`veilFront()`), and the light is split between the parts in the same proportion, so where nothing stands between them they add up to one veil.

This works without sorting because of the camera. Seen from 50°, a point at height `h` above the deck on the veil lies on the line of sight to the ground `h / tan 50°` tiles behind it, so whatever is behind the ring shows higher up the veil and fades into the portal under the front part, the track included, while something in front of the ring overlaps only the thin bottom of the gradient: a carriage's roof right at the ring is veiled a little, a spidertron's body there more. Earlier the veil was split at the ring's centre into a lower half sorted with entities and an upper half over spidertrons: harmless while it was only light, but a cover in those halves cut trains in front of the veil in two, swallowed a wagon whole the moment its centre passed the ring, and left a line where the halves met. The splash and the passage are drawn on `explosion`, over the front part, which would dim them. The base is always below the back veil, so its inner walls show through the veil without a separate inner-wall sprite. Closing fades the veil over exactly the same base: restoring a whole wall above the collapse on its first tick used to make it flash.

- **The light** (`glow-veil`), additive: fine ripples from every direction at once lit from a core in the middle. 28 wave trains with directions spread by the golden angle, so none dominates (a few broad trains always read as a grid), through a slow drifting warp, and six surges, each a slightly bigger swell rising somewhere else and fading before it shows where it began. Every term repeats a whole number of times per loop. The glints face the core, so they lie in loose rings round it, brightest and densest in the middle; no glow is added on top.

The opening (`bte-stargate-opening`, 15 half-resolution baked cover+glow frames over 120 ticks plus a 1-frame hold) gathers the veil in from the rim behind one soft, uneven wave front that sweeps round as the surface turns, closes over the middle with a pulse, and settles; the closing (`bte-stargate-closing`, 72 ticks) plays the exact same 15 frames in reverse via `frame_sequence`.

`scripts/gate.lua` advances startup from two saved deadlines. A full capacitor discharges for 120 ticks. A switch, circuit, or freeze can cancel startup. The last debit tick prevents a GUI refresh or save reload from spending the same energy twice. The veil then forms for 120 ticks. Only the handoff to the stable veil sets `record.open`, releases the departure signal when the exit is clear, and starts scanning for travellers.

`scripts/charge_arcs.lua` draws the pattern from the time remaining. Single strikes grow more frequent, then one triangle lights every 15 ticks for the last 45 ticks of discharge. Earlier triangles stay lit. Each connects every third tip, starting with the top tip. Double-track layouts substitute tip 3 for hidden tip 4 and tip 6 for hidden tip 5. For the first 60 ticks of veil formation, every exposed chevron connects to its two opposite neighbors. The double-track star adds the rail gap and both diagonals from the outer tips to the opposite feet. Each chord is drawn once and picks new bends every nine ticks. Each pattern shares one soft light and plays its zap only on entry. Bolts and their lights disappear together.

The veil owns a separate cyan light. Its intensity rises smoothly to 0.70 at tick 96 of formation, then returns to the steady value of 0.55 at tick 120. The settled gate reuses that light.

Two things keep the hand-over to the open veil smooth. The opening's surface runs at the loop's pace and ends one frame before its first. An entity's animation runs on the game's tick, so each veil companion has one variation per frame, each starting the loop at a different frame; `show_veil` picks the one on its first frame at the tick it places the companion and stops the opening there, so the two never draw together.

`tools/sprites/stargate-showcase.html` (`?out=blender` for the Blender renders) plays the open veil, the opening, and the closing as the game does.
