# Stargate: Architecture and grid geometry

Technical reference for the **Beyond the Edge: Stargate** entity lifecycle, `2×2` rail-grid alignment, ground and elevated render layers, collision barriers, Aquilo frost, and 3D sprite geometry. Gameplay, recipes, and power figures are in the [Stargate manual](../README.md).

## Appearance in game

What players see, kept out of the manual because the game shows it. The sections below explain how each part is drawn.

- **Building:** A recessed concrete basin. A steel and tungsten ring stands two tiles south of the center, between two support towers. Capacitor racks line the east and west walls.
- **Assembly:** Six visible stages over 60 s. The ring, support towers, machinery housings, and side capacitor banks rise inside hazard tape.
- **Finished ring:** Nine amber chevrons. Four steel cables run from the side pylons to sockets between the chevrons. The capacitor banks and console show cyan or red power lights.
- **Charging:** Harmless electric arcs jump between chevrons. Each bolt makes a short crack at its source chevron.
- **Activation (8 GJ over 1 s):** At once, the top chevron and two lower chevrons light up as a triangle. Two more triangles join at one-third-second intervals. On a double-track gate, a later triangle uses the nearest visible chevron in place of a hidden corner.
- **Veil forming:** The triangles turn into a full star with one zap. A standard gate shows nine bolts. A double-track gate shows ten: seven form the star, one joins the two bottom chevrons across the tracks, and two run from the far-left and far-right chevrons to the opposite bottom chevrons. The star holds for the first 1 s, the bolts keep changing shape, then all cut out at once.
- **Night:** Each bolt casts a soft blue glow around its midpoint, and the triangles and star light the whole ring. The forming veil casts cyan light. It brightens as the ring fills, then dims slightly to the steady glow of an open gate.
- **Open gate:** A blue veil grows inward from the rim. Once it fills the ring, aqua ripples cross it for as long as the gate stays open.
- **Jump on foot:** A vortex flash at the origin gate for about 2 s. The camera then moves to the destination and plays a 1 s shimmer (see [portal-transit.md](portal-transit.md)).
- **Frozen gate:** Ice covers the platform and the status lights go dark.
- **Unpowered gate:** A closed gate that no power reaches shows grey lamps and unlit chevrons.
- **Status lamps:** Cyan when ready or open, red while charging or short of power, and yellow from the start of activation until the veil settles.

## Rail-grid alignment and `(1, 1)` center offset

All three Stargate buildings (`bte-stargate-construction-site`, `bte-stargate-assembling`, and `bte-stargate`) have a `14×14` footprint with `build_grid_size = 2`, the same `2×2` grid that rails use.

On a `2×2` grid, an even-width entity snaps its origin (`entity.position`) to **even** tile coordinates. Straight rails snap their centerlines to **odd** coordinates. A `14`-tile building centered on `(0, 0)` would sit half a rail cell out of alignment.

The cross-section is `4` tiles side apron, `2`-tile rail, `2`-tile center median, `2`-tile rail, and `4` tiles side apron. To put the outer edges on rail cell boundaries and both rail beds on odd coordinates, all boxes and sprite shifts are offset **one tile southeast** of `entity.position`:

- **Collision box:** `{{-5.9, -5.9}, {7.9, 7.9}}`
- **Selection box:** `{{-6.0, -6.0}, {8.0, 8.0}}`
- **True geometric center (`CENTER`):** `entity.position + (1, 1)`
- **Sprite shift:** Every exported layer shift adds `{1, 1}` (checked in `stargate/tests/prototypes.py`).

## Three-stage construction lifecycle

Each stage replaces the previous entity at the same position. Force, quality, and health fraction carry over (`scripts/construction.lua`, `prototypes/construction.lua`, `data-final-fixes.lua`).

1. **Construction Site (`bte-stargate-construction-site`):** A `container`. `data-final-fixes.lua` computes its slot count and item filters from resolved stack sizes and publishes them in the `bte-stargate-construction` `mod-data` prototype.
   - `11` slots: `5` Tungsten Plate, `3` Holmium Plate, `1` Superconductor, and `2` Supercapacitor.
   - `quality_affects_inventory_size = false`.
   - Containers have no partial-stack insertion limit. Exact stack multiples prevent inserter or robot overfill without slot-swapping scripts.
   - If another mod changes stack sizes unevenly, completion consumes the bill and spills any surplus beside the pad.
2. **Assembling Stargate (`bte-stargate-assembling`):** A `30`-tick check detects a complete bill and replaces the site with a non-minable `simple-entity-with-owner`.
   - It cycles `graphics_variation` `1` through `6` across `build_ticks` (`3,600` ticks, `60 s`).
   - Stage `1` reuses the Construction Site sprite, so the swap is invisible.
   - Two `LuaRendering` rectangles draw a progress bar on `entity-info-icon-above`, clear of the tall ring.
3. **Finished Stargate (`bte-stargate`):** A permanent `assembling-machine` (`20,000` health, `gravity >= 0.1`, non-minable, non-deconstructable).
   - It is locked to a hidden zero-ingredient `bte-stargate-portal` recipe on a `void` energy source.
   - The machine type gives native circuit `Engage when` control (`LuaGenericOnOffControlBehavior`) and native Aquilo freezing (`heating_energy = "1MW"`).

## Ground artwork and elevated arch

The six-tile passage between the side barriers keeps ground travellers in the middle of the ring. The deck, machinery, inner walls, and ramp form one ground picture, and travellers always draw over it. Only the upper arch and the front veil draw above travellers. Every layout keeps this order during opening and shutdown.

| Companion or layer | Render layer | Anchor position | Visual role |
| --- | --- | --- | --- |
| `bte-stargate` (`shadow.png`) | Ground shadow | Gate origin | External cast shadow only. The base already contains self-shadow. |
| `bte-stargate-body` | `floor-mechanics` | Ring plane (`CENTER + (0, 2)`) | One base per layout (plain, single, double). Double layouts share a base and add direction arrows. Three variations each: cyan, red, or frozen. Variations 13 to 16 are the unlit base of each layout, with no light layers. Variations 17 to 20 are yellow lamps while starting up. |
| `bte-stargate-top` | `elevated-object` | Ring plane (`CENTER + (0, 2)`) | Upper arc and high lamps (`glow-lights-high`), drawn above `under-elevated` Spidertron bodies, as Space Age elevated rails are. |
| `bte-stargate-veil` and `-veil-top` | `lower-object-above-shadow` and `elevated-higher-object` | Ring plane (`CENTER + (0, 2)`) | Back part of the veil under every entity, front part over all of them, each whole. Each holds its cover and its `48`-frame (`192`-tick) light, plus a steady `rendering.draw_light` while open. `15`-frame opening (plus a `1`-frame hold) and closing animations (the same frames reversed), split the same way, bridge transitions (see [The veil](#the-veil)). |
| `render_mode = "chart"` sprite | Map chart | `CENTER` | Shows `bte-stargate-map` (closed) or `bte-stargate-map-open` (active) in map view, where hidden companions are not drawn. |

- The base sheets show dark, matte lenses.
- Neutral status masks take the cyan or red power tint.
- The nine amber chevrons have separate `glow-locks` sheets and keep their colour during an alarm.
- Each lower mask stays clear of its layout's ramp.
- Clipping planes stop lights from appearing in both `body` and `top`.
- Frozen gates omit both sets of lights.
- Starting gates (variations 17 to 20, and `top` variation 5) tint the same lamp sheets yellow from the first discharge tick until the veil settles (`Gate.starting`).
- Unlit gates (variations 13 to 16, and `top` variation 4) reuse the base sheets without any light layer, so no extra sprites are rendered. `scripts/gate.lua` shows them while a closed, unstarted gate's capacitor is on no electric network, or while a charging gate received nothing on its last bank tick (`received == 0`; `nil` before its first tick is not judged).

## Collision barriers and portal trigger zone

Characters walk freely across the concrete basin but cannot pass through the side hardware:

- `bte-stargate` omits `player` and `is_object` from its `collision_mask`. It keeps `object`, so external buildings and player rails still collide with the footprint.
- `scripts/gate.lua` places hidden, indestructible barriers that collide only on a custom `bte-stargate-barrier` layer:
  - `bte-stargate-side-block` along the east and west capacitor and tower strips beyond `|x| = 3`.
  - `bte-stargate-cabinet-block` and `bte-stargate-rack-block` on the front corners.
- `data-final-fixes.lua` adds `bte-stargate-barrier` to every ground `character`, `car`, `spider-leg`, and `unit` that already collides with `player`. Flying modded entities are not blocked.
- The **portal zone** spans `|dx| <= 3.0`, wall to wall between the side barriers, so a vehicle hugging a tower cannot slip past.
- It reaches from `1.0` tile north to `1.5` tiles south of the ring plane. The `2.5`-tile depth exceeds the distance a fast car on refined concrete covers between `3`-tick checks.
- Arrivals appear `1.9` tiles south of the ring: `dx = 0` on foot and double-track gates, and `dx = -2.5` beside the center rail on single-track gates.

## Power bank and Aquilo frost

- **Capacitor companion (`bte-stargate-capacitor`):** A footprint-wide, zero-collision `electric-energy-interface` (`secondary-input`, up to `1.25 GW` input, `0 W` output).
  - `scripts/power_bank.lua` drives it with parameters from `bte-stargate-power`: `10 GJ` capacity, `1 GW` upkeep, `1 GW` charge rate, and `200 MW` running refill. See [Power bank mechanics](../../docs/power.md).
  - A full, settled gate enters C++ direct-draw mode after `5 s` and leaves `storage.active_gates`.
  - A disengaged gate without `keep_charged` zeroes its interface and computes exponential decay analytically from `decay_from`.
- **Aquilo freezing (`heating_energy = "1MW"`):** An unheated finished gate on Aquilo freezes natively (`entity.frozen`).
  - Charging stops and the portal stays closed.
  - The gate shows one shared frosted base and a frosted upper arch, both without status lamps.
  - Station layouts add only their cropped ramp over this base. Neither the whole frozen building nor a floor-frost companion is duplicated for tracks.
  - Factorio never freezes `container` or `simple-entity-with-owner` prototypes. Construction Sites and Assembling Stargates therefore spawn a hidden, zero-collision `assembling-machine` (`bte-stargate-thermometer`, `1 MW` heating) over their footprint (`storage.cold`).
  - The thermometer drives the frost overlays (`bte-stargate-site-frost` and assembling variations `7–12`). Sites still accept deliveries and finish assembly.

## 3D model notes

All Stargate sprites (`construction-site`, `assembling-1..5`, `stargate`, `remnants`, icons, and map markers) come from `tools/sprites/lib/stargate-parts.js` and `models/stargate*.js`. Commands are in [`docs/dev/generated-assets.md`](../../docs/dev/generated-assets.md). The Stargate emulator, [`tools/html-emulator/stargate/`](../../tools/html-emulator/stargate/index.html), previews layers and audio.

- Vertical structures lean slightly inward (`lean()`) above `y = 0`, so side faces stay readable in orthographic projection.
- Concrete basin tiles sample vanilla `refined-concrete.png` via `FACTORIO_DATA`.

### Blender final renders

- The rear concrete apron descends from the north rim to the low bed under the ring over 7.75 tiles. The grade eases to level at both ends and blends into the side decks outside the rail lanes.
- It replaced a vertical rear wall, which read as a dark stripe through the portal.
- The rail tops follow their own ramp profile. Only the supports reach down to the sloping concrete.

Blender Cycles renders the building, floor, upper arc, track, station bodies, frozen pictures, and shadows (`node render.mjs ... --blender`, `tools/sprites/blender.js` and `blender.py`). The glow layers (lamps, veil, opening, closing, passage, splash) stay WebGL.

- Both renderers use the same models, camera, and canvas, so every sheet keeps its WebGL size, crop, and shift. WebGL remains the quick draft view.
- The page records each lit pass as a scene snapshot. Blender renders the snapshots, cached in `out/<model>.blender/` until the scene or `blender.py` changes. The page then renders the model again with Blender's images in place.

The port must keep these fixes. Each one was found as an artifact in the sheets:

- Parts wholly cut by the `top` and `low` clipping planes are left out. Drawn transparent, their stacks at the capacitors exhausted Cycles' transparent bounces, which renders opaque black.
- Each part is lifted by a different fraction of a pixel, so overlapping coplanar faces (the floor curbs at its corners) do not shadow each other black.
- Transparent parts (decals, the veil) cast no shadow and emit no light, as in WebGL. Otherwise the remnants' scorch marks darken the floor twice.
- The west capacitor bank casts a short shadow from its plinth, feet, and lower ribs. Parts more than 0.9 tile above the rim, including the terminal busbars and overhead leads, stay visible but carry `noCastShadow` in both renderers. This keeps the cable silhouette off the rear slope.
- The shadow catcher leaves faint noise over the whole ground plane. Anything under 2% opacity is cleared so the shadow sheet crops.
- `lib/frost.js` is rebuilt node for node, with the same value-noise construction on Blender's white noise. Output passes through three.js's ACES curve so Blender pictures match the WebGL glow layers.

Blender's sky dome, camera fill, and their strengths are set at the top of `blender.py`. The inside of the ring's lower arc renders darker than in WebGL, because Blender shadows the ambient light that WebGL's environment adds everywhere.

## The veil

The original portal sheets sit six sprite pixels (6/64 tile) too far south against the remodeled emitter. The rim masks and original cover show the offset at the lower center of the double-track opening. Both veil halves, the transition, and the transit effects share the correction. The physical portal plane and rails do not move.

The open portal is a cover (a deep teal disc with normal blending) under its additive light. Both sit at the front of the ring's core, just behind the lamp circle on its front face (`VEIL_Z`, `veil()`, and `veilDepth()` in `tools/sprites/lib/stargate-parts.js`). In the ring's middle plane, the 50° camera showed the veil a third of a tile above the lamps.

The game draws the veil twice, each time whole:

- **Back part** (`cover-veil-back`, `glow-veil-back`): a companion under every entity but over the track and floor. Its cover is at 50 %.
- **Front part** (`-front`): a companion over every entity. Its cover is clear over the bottom 10 % of the disc and opaque from 90 % of the way up (`veilFront()`).
- The light is split between the parts in the same proportion. Where nothing stands between them, they add up to one veil.

The camera makes this work without sorting:

- From 50°, a point at height `h` above the deck on the veil lies on the line of sight to the ground `h / tan 50°` tiles behind it.
- Anything behind the ring, track included, shows higher up the veil and fades into the portal under the front part.
- Anything in front of the ring overlaps only the thin bottom of the gradient. A carriage roof at the ring is veiled a little, a Spidertron body there more.
- An earlier design split the veil at the ring's centre into a lower half sorted with entities and an upper half over Spidertrons. That was harmless for light only. With a cover, it cut trains in front of the veil in two, swallowed a wagon once its centre passed the ring, and left a seam where the halves met.
- The splash and passage draw on `explosion`, over the front part, which would otherwise dim them.
- The base is always below the back veil, so its inner walls show through without a separate inner-wall sprite.
- Closing fades the veil over the same base. Restoring a whole wall above the collapse on its first tick used to cause a flash.

**The light** (`glow-veil`) is additive: fine ripples from every direction, lit from a core in the middle.

- 28 wave trains with directions spread by the golden angle, so none dominates. A few broad trains always read as a grid.
- A slow drifting warp, and six surges. Each surge is a slightly bigger swell that rises in a new place and fades before revealing where it began.
- Every term repeats a whole number of times per loop.
- The glints face the core, so they form loose rings around it, brightest and densest in the middle. No extra glow is added.

The opening (`bte-stargate-opening`) has 15 half-resolution baked cover and glow frames over 120 ticks, plus a 1-frame hold. It gathers the veil in from the rim behind one soft, uneven wave front that sweeps round as the surface turns, closes over the middle with a pulse, and settles. The closing (`bte-stargate-closing`, 72 ticks) plays the same 15 frames in reverse via `frame_sequence`.

`scripts/gate.lua` runs startup from two saved deadlines:

1. A full capacitor discharges for 60 ticks. A switch, circuit, or freeze can cancel startup.
2. The last debit tick prevents a GUI refresh or save reload from spending the same energy twice.
3. The veil forms for 120 ticks.
4. Only the handoff to the stable veil sets `record.open`, releases the departure signal when the exit is clear, and starts scanning for travellers.

`scripts/charge_arcs.lua` draws the pattern from the time remaining:

- The triangles fill the whole 60-tick discharge: one lights every 20 ticks, the first at its first tick. Earlier triangles stay lit. Single strikes grow more frequent while the bank charges.
- Each triangle connects every third tip, starting with the top tip. Double-track layouts use tip 3 for hidden tip 4 and tip 6 for hidden tip 5.
- For the first 60 ticks of veil formation, every exposed chevron connects to its two opposite neighbors. The double-track star adds the rail gap and both diagonals from the outer tips to the opposite feet.
- Each chord is drawn once and picks new bends every nine ticks.
- Each pattern shares one soft light and plays its zap only on entry. Bolts and their lights disappear together.

The veil owns a separate cyan light. Its intensity rises smoothly to 0.70 at tick 96 of formation and returns to the steady 0.55 at tick 120. The settled gate keeps that light.

Two rules keep the handoff to the open veil smooth:

- The opening's surface runs at the loop's pace and ends one frame before the loop's first frame.
- Entity animations run on the game tick, so each veil companion has one variation per frame, each starting the loop at a different frame. `show_veil` picks the variation for its first frame on the tick it places the companion and stops the opening there, so the two never draw together.

The Stargate emulator (`tools/html-emulator/stargate/`, `?out=blender` for the Blender renders) plays the open veil, opening, and closing as the game does.
