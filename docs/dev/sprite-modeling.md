# Sprite modeling

How to model, color, and finish a building so it looks at home beside vanilla Factorio. These rules apply to every mod in the repository. The finished Stargate (`tools/sprites/models/stargate.js` with `lib/stargate-parts.js` and `lib/stargate-machines.js`) is the reference example.

Render commands, layers, and tool problems are in [`generated-assets.md`](generated-assets.md). The renderer's own options are described at the top of [`render.js`](../../tools/sprites/render.js).

## Working order

1. **Look at vanilla first.** Open two or three vanilla buildings of similar size and purpose from `FACTORIO_DATA`, at the same scale as the model. Compare again after every larger change.
2. **Block out the large shapes** in WebGL (without `--blender`), which takes seconds. It shows shapes and colors, but no wear.
3. **Render one picture in Blender** and get it approved before rendering the rest: `caffeinate -i node render.mjs <model> --blender --samples=64 --only=main --out=out/sketch`. The gate takes one to two minutes this way, and about an hour with all its stages.
4. **Judge it at game size and enlarged.** At game size, check that the parts are easy to tell apart. Enlarged, check the round parts and the contrast. Put the old and the new version side by side.
5. **Measure it** with [`measure.py`](#measuring-a-sprite).
6. **Render everything, export, and take an in-game screenshot** by day and by night ([`testing-and-probes.md`](testing-and-probes.md)).

## Scale and projection

- Model units are tiles: x points east, y up, and z south. Sprites have 64 pixels per tile and are drawn at `scale = 0.5`, so one pixel is 1/64 tile (0.0156).
- The camera is orthographic and looks north and down at `elevation: 50` degrees. All buildings use 50. Icons use their own angles.
- The renderer stretches the picture so that a ground tile stays square and the footprint matches the game's grid.
- A point at `(x, height, z)` is drawn at `(x, z - height × cot 50°)`, and `cot 50°` is 0.84. Use this for wire connection points, lamps, and anything a script draws on the building.
- The sun stands in the west and slightly north. Shadows fall to the east.
- Tall parts can lean inward slightly, because vanilla art has a little perspective and this camera has none. `lean()` in `stargate-parts.js` moves each point toward the center line by 0.55% per tile of height.

## Round parts

The square ground tiles have a side effect. A flat circle is drawn as a circle, as if seen from straight above, while its walls are seen from the side. The two do not fit together. Vanilla draws ovals: the lid of the storage tank is about 0.75 times as tall as it is wide. A ball has the opposite problem: it is drawn 1.3 times as tall as it is wide, like an egg, while the nuclear reactor's sphere has a round outline.

Every round part therefore needs a correction that depends on how it lies:

| Part | Correction at 50° | Drawn as |
| --- | --- | --- |
| Upright: tank, cap, coil, flange, handwheel, dial lying flat, ring on the floor | Scale z by `ROUND_DEPTH` = 0.78 | An oval, 0.78 as tall as wide |
| Ball, or dome on an upright tank | Scale y by `BALL_HEIGHT` = 0.745 and z by 0.78 | A round outline |
| Rounded end of a tank that lies north to south | Scale the end along the tank by `END_DEPTH` = 0.6 | A round end instead of a pointed one |
| Round face on a south wall: fan, gauge, the Stargate's ring | None | An oval, 0.84 as tall as wide |
| Bolts, wires, and thin pipes | None | The error is under a pixel or two |

- **Use one set of values for the whole building.** The gate once had round parts scaled by 0.84, by 0.82, and not at all. Each looked acceptable alone, but not next to the others.
- **For another camera angle `e`:** `BALL_HEIGHT = tan(e) × sqrt(1 - ROUND_DEPTH²)`. An end is exactly round at `sqrt(1 - cot(e)²)`, which is 0.54 at 50°. The gate uses 0.6, so its ends extend about 3% further.
- **A tank that lies east to west** is drawn 1.3 times as thick as the same tank lying north to south. Give its cross-section the correction of a ball. The Warp Drive's front pump does this.
- **Turn first, then scale.** The correction is always along the world's z axis. `Rig.round(x, y, z, turn)` in `lib/machines.js` returns a frame with the right order. In `stargate-parts.js`, use `round()` and `ball()` on the geometry.
- **Correct a part once.** Children of a scaled group are already ovals. The Warp Drive's pumps stand inside such a group, and its spikes stand outside it.
- **Move what touches the part.** Wires, pipes, and brackets that end on a round part must follow its new edge.
- **Use at least 32 segments** for a round part wider than half a tile. Corners show at 20.
- **Scripts draw ovals too.** `warp-drive/scripts/shockwaves.lua` moves asteroids along the ring's oval. `ROUND_DEPTH` is defined in `lib/machines.js` and repeated there, in `warp-drive/scripts/arcs.lua`, and in `warp-field.js`. Change all of them together.

## Drawing order

- **Keep a ground-layer building's parts below its north edge, or sort them.** The gate's base lies under every entity so that travelers can walk on it. When its corner devices grew above the platform, tanks and characters standing north of the gate covered them. Parts that rise above the edge need their own entity on the `object` layer, at the position where they stand. `stargate-devices-bake.mjs` shows how to cut them out of a finished picture.
- **Check with entities behind the building.** Place a character, a tank, and a power pole directly north of it in game. A picture of the building alone does not show the problem.

## Shapes and detail

- **Large shapes first.** A player sees the building at zoom 1, where only the outline, the large color areas, and the lamps are visible. Leave calm surfaces between the detailed parts. A version of the gate with fine machinery everywhere was rejected as too busy.
- **Vary the machinery.** A row of identical tanks looks copied. Replace a few with something else, such as a coil or a pressure tank, and keep the rest.
- **Give corners a device with a clear outline.** The gate's north corners first had flat cabinets with a white cylinder on each, which looked plain. A transformer with three insulators and a glowing arc chamber replaced the cylinders. A device can rise about a tile above the north edge of the building, as tall vanilla machines do.
- **Show how it works.** Pipes, hoses, and wires start at one machine and end at another. Use two or three leads of different color and thickness for each large device, and let long ones sag.
- **Reuse the parts in `lib/machines.js`:** `insulator`, `solenoid`, `toroid`, `fieldCoil`, `cryostat`, `transformer`, `arcChamber`, `tray`, `loom`, `hose`, `wire`, and `pipe`.
- **Size fittings to the part they sit on.** A small valve on the gate's tank looked like a red dot. With a handwheel at 80% of the tank's width, it is recognizable.
- **Paint the base of a fitting like the surface under it.** A dark base under the red wheel looked like a hole in the white tank.

**Lamps** use the glow material (`m.glow`). It renders dark in the lit sheets, and its light goes to a `glow-*` layer. Check that a lamp also looks right when it is off. A thin arc modeled this way looks like a black wire without power.

Sizes that are visible in game:

| Detail | Size on the sprite | In tiles |
| --- | --- | --- |
| Wire | 1.5 to 3 px thick | 0.023 to 0.047 |
| Modeled bolt | 2 px | 0.03 |
| Rib of a hose | 3 px | 0.047 |
| Rivet painted in a texture (`studs`) | At least 3 px | 0.047 |
| Seam between plates (`seam`) | About 1 px | 0.012 to 0.02 |

Merge small parts into one mesh per material (`Rig.flush()`), so thousands of them stay fast to render.

## Colors

Vanilla buildings are dark, slightly warm, and only moderately colorful. Most of the area is metal. Color comes from painted panels and small accents.

- **No pure black, white, or gray paint.** Keep base colors between about `0x1b` and `0xa0` per channel. Light and wear do the rest. Only ceramic insulators and hazard paint are brighter, and only openings are darker.
- **One main metal, one or two paints, and a few accents.** The gate uses gunmetal for the ring, blue-gray paint for the towers, and olive for the desk.
- **Accents are small and mean something:** copper for windings, brown for hoses, red for valves, and yellow, red, and blue for wires.
- **Paint is dull.** Pick a color that looks a little too gray and dark in the color picker. The sun lightens it.
- **Bright saturated color belongs to light.** Use it for lamps and energy in `glow-*` layers, not for paint.

Base colors that work under this renderer's light:

| Material | Color | Metalness | Roughness |
| --- | --- | --- | --- |
| Gunmetal plates | `0x727375` | 0.72 | 0.38 |
| Plain steel | `0x70706e` | 0.70 | 0.40 |
| Polished steel, silver | `0x908e89` | 0.70 | 0.35 |
| Dark casting | `0x373737` | 0.60 | 0.48 |
| Blue-gray paint | `0x545f66` | 0.15 | 0.38 |
| Olive paint | `0x4d4f3c` | 0.15 | 0.40 |
| Off-white tank paint | `0x9c9787` | 0.10 | 0.36 |
| Ceramic insulator | `0xcfc4a6` | 0.05 | 0.35 |
| Copper winding | `0x774529` | 0.80 | 0.30 |
| Brass | `0x7a6236` | 0.75 | 0.35 |
| Brown hose | `0x543c2f` | 0.25 | 0.38 |
| Rubber, black cable | `0x272420`, `0x1b1a1a` | 0.10 to 0.20 | 0.45 to 0.80 |
| Yellow, red, and blue wire | `0x94712a`, `0x742a22`, `0x33506f` | 0.10 | 0.45 |

**Floors** use the game's own concrete texture (`factorioTexture()` in `lib/textures.js`), so they match the tiles players place around the building. The tint `0xb4b4b4` offsets the renderer's brighter light.

**Tinted layers** are the exception. Anything the game colors at runtime must be neutral gray or white, because the tint multiplies the color.

## Wear

Wear makes a surface look used and separates its edges from its faces. `weather()` in `blender.py` adds it from the shape itself, without changing the geometry. A material asks for it with `userData.wear`:

| Setting | Effect | Machinery in daily use |
| --- | --- | --- |
| `edge` | Edges rubbed to bare metal | 0.45 to 0.6 |
| `grime` | Dirt in corners and runs down the walls | 0.4 to 0.55 |
| `dust` | Dust on surfaces that face up | 0.05 to 0.12, floors' edges 0.25 |
| `chips` | Paint flaked down to metal | 0.12 on paint, otherwise 0 |
| `rust` | Rust patches and streaks | 0 to 0.1 |
| `bevel` | Width of the softened edge, in tiles | 0.035, small parts 0.012, wires 0.004 |

- **Match the wear to the story.** New, high-tech buildings get rubbed edges and light grime but almost no rust. Heavy rust and chipped paint looked salvaged on the gate and were rejected. Keep them for ruins.
- **Give small parts a small `bevel`.** The default rounds a bolt away.
- **Wear only shows in Blender renders.** WebGL drafts show the plain colors.
- `segments` gives each casting of a ring its own shade, so a large ring does not look like one piece.

## Contrast

Blender's cleaned-up pictures are softer than vanilla sprites and their shadows are lighter. Without a correction, a building looks hazy beside vanilla machines. The model's `grade` setting fixes this after rendering:

```js
grade: { layers: ["main", "top", "frost", "top-frozen", "frozen"], fine: 0.5, mid: 0.35, shadows: 0.65, toe: 22, floorShare: 0.2 },
```

| Setting | Effect |
| --- | --- |
| `layers` | The lit sheets to finish. List every sheet that shows the building, or they will not match each other. Leave out glow and shadow sheets. |
| `fine`, `mid` | Strengthen detail finer than about 1 pixel and 4 pixels |
| `shadows`, `toe` | Darken what is already darker than about `toe` (of 255) |
| `floorShare` | The part of the effect that meshes with `userData.floor` get, so a concrete floor still matches vanilla tiles |

- **Start with these values.** They are the gate's, tuned against vanilla by measurement and in-game screenshots.
- **Deepen the shadows, not the whole picture.** Lowering the brightness or adding contrast everywhere makes the light areas dull. The finish leaves middle and light tones as they are, apart from the sharper detail.
- **Do not add contrast with darker paint.** Dark paint loses its shape. Dark gaps between lighter parts keep it.
- **Set `shadows: 0` for a ruin.** Its scorched parts are dark already.
- **Changing `grade` is cheap.** Run the same render command again. It uses the cached Blender pictures and takes under a minute.

### Measuring a sprite

```sh
python3 tools/sprites/measure.py <sprite.png> <sprite.png>@x0,y0,x1,y1
```

It prints vanilla's reference buildings and then each sprite, or only the given box. Set `FACTORIO_DATA` for the Steam version of the game. Measure the machinery in boxes, because a large floor hides the result.

| Column | Meaning | Vanilla | Gate machinery |
| --- | --- | --- | --- |
| `p5` | Brightness of the darkest 5% (0 to 255) | 2 to 11, storage tank 19 | 1 to 7 |
| `p50` | Middle brightness | 40 to 83 | 41 to 53 |
| `p95` | Brightness of the lightest 5% | 141 to 210 | 168 to 190, dark desk 95 |
| `fine` | Strength of detail around 1 pixel | 9 to 15 | 11 to 17 |
| `mid` | Strength of detail from 1 to 4 pixels | 16 to 25 | 21 to 25, desk 12 |
| `satur.` | Middle color saturation | 0.18 to 0.41 | 0.09 to 0.13 |
| `warmth` | Average red minus blue | -7 to +35 | +3 to +8 |

- `p5` matters most. **Aim for less than 10 on machinery.** The gate's was 11 to 18 before the finish, and it looked hazy.
- The gate is grayer than vanilla on purpose: it is gunmetal and concrete with small accents. Other buildings can use more color.
- The numbers find a problem but do not prove a good picture. Decide by eye, in game.

The Warp Drive and the Growth Facility got the wear and the finish later. Their `p5` went from 19 and 20 to 5 and 10, and `fine` is now 14 and 13.

**Grade a patch together with the hull around it.** The Growth Facility's fans are small animated crops of the hull (`mainPatches`). The finish compares each pixel with its surroundings, so a crop finished alone differed from the hull by up to 11 of 255 along its edge. `render.js` now adds 12 pixels of hull around each patch before the finish, and the first frame matches exactly.

## Icons

- Icons are separate models with a simpler shape, because fine detail disappears at 32 pixels. The Warp Drive's icon and the technology pictures of the Warp Drive and the Growth Facility are made from the finished sprites instead (`tools/sprites/building-icons.mjs`), because their outlines stay clear when small.
- `render.js` lights them with a sun 1.4 times as strong as the one for buildings, for the higher contrast of vanilla icons.
- Compare them in the generated `<name>-preview.png`, which shows them in slots beside vanilla icons.

## Checklist

- [ ] All upright round parts are ovals with the same proportions, and balls look round.
- [ ] Wires and pipes still touch the parts they lead to.
- [ ] Fittings are large enough to recognize at zoom 1.
- [ ] The colors come from the table or fit beside it, and bright colors are only on lights and small accents.
- [ ] The wear matches the building's age.
- [ ] `grade` lists every lit sheet, and `p5` is below 10 on the machinery.
- [ ] The floor matches vanilla concrete placed next to it.
- [ ] All states (normal, frozen, construction stages, remnants, and icons) show the same changes.
- [ ] In-game screenshots by day and by night look right beside vanilla buildings.
