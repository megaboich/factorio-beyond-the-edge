# Kawoosh: Stargate activation

**Accepted for Stargate 0.2.0: X, December 24, 2026.** A white crest runs from the rim to the center of the opening. The veil stretches into a foamy head on a narrow neck. The sides draw inward first. The outer spray lingers and drifts across the returning surface. The center passes behind the ring, rebounds once, and settles into the active veil.

The effect is procedural. Three.js builds a surface of revolution, shades it in WebGL, and places 840 seeded patches of spray on it. A browser renders the sequence offline. Factorio plays the resulting images. Neither the game nor the browser emulator runs a fluid simulation. The [motion equations](#timeline-kawooshstatep-t) control the surface, while [the current and shear](#how-the-foam-returns) move the texture across it.

[Install and check](#install-and-check) · [Timeline](#timeline-in-the-preview-model) · [Opening sound](#opening-sound) · [Closing sound](#closing-sound) · [Layer order and opacity](#how-the-five-layers-fit-together) · [Game assets](#game-asset-how-the-kawoosh-sheet-is-made) · [Reproduce and compare](#reproduce-and-compare) · [Experiment history](#experiment-history)

## Install and check

The game artwork is already in `stargate/graphics/entity/stargate/`. From the repository root, `./make.sh stargate` packages the mod and installs it in `~/Library/Application Support/factorio/mods` on macOS. `FACTORIO_MODS_DIR` overrides the destination. Packaging needs no render or bake. When replacing artwork under the same version, move `crop-cache.dat` out of Factorio's write directory with the game closed. Factorio rebuilds it on the next launch. See [sprite caching](../../docs/dev/testing-and-probes.md#screenshots-and-steam-build-behavior).

1. In Factorio, enable **Beyond the Edge: Stargate**. A powered station with two tracks gives the clearest view of the transparency gradient.
2. Pair the gates, select **Keep buffer charged**, and wait for full banks. Clear both platforms and select **Activate**. The lamps turn yellow. The 1 s discharge, with arcs, precedes the 3.2 s animation.
3. Watch the mist behind the crest. During the hold, the top of each track should disappear and the middle should be faint through the billows. The tracks become clearer as the column draws back. The waves should continue across the change to cyan lamps. Repeat at night to check the light around the gate.

For a quicker replay, run `npm --prefix tools/html-emulator run serve` from the repository root. Open [the activation demo](http://127.0.0.1:8791/tools/html-emulator/stargate/?activate). Choose **Two tracks** and press **Activate**. The emulator first charges the bank with arcs (shortened to 4 s) and discharges for 1 s with arcs at their fastest. The arcs then stop and the opening starts. Use `?kawoosh` instead of `?activate` to start at the first ripple. Use **Night** and the **Speed** slider to inspect the return.

| Ignition, frame 3 | Start of the return, frame 20 | Settled veil at night, loop frame 12 |
| --- | --- | --- |
| ![White crest closing over blue mist](../../tools/html-emulator/tests/reference/stargate-activate-activating-3.jpg) | ![Mist column extending from the ring](../../tools/html-emulator/tests/reference/stargate-activate-activating-20.jpg) | ![Two tracks visible through the lower half of the active veil](../../tools/html-emulator/tests/reference/stargate-active-double-night-12.jpg) |

### Which files to change

| Change | Source | Next step |
| --- | --- | --- |
| Column shape, ignition mask, churning mist, steam, or recoil | `vortex` preset, `kawooshState`, and shaders in [lib/kawoosh.js](../../tools/sprites/lib/kawoosh.js) | [Render the burst](#render-a-candidate), inspect it with `?kawoosh=local`, then [bake and check](#rebaking-and-checking). |
| Rail visibility, projected brightness, or timing of the handover | `gateDepth` and `VEIL_ALPHA` in [models/stargate-kawoosh.js](../../tools/sprites/models/stargate-kawoosh.js) | Render and bake. Changes to `VEIL_ALPHA` need a full model render. |
| Active veil colors, waves, or cover gradient | `veilValue`, `veilFront`, and `VEIL_BACK` in [lib/stargate-parts.js](../../tools/sprites/lib/stargate-parts.js) | [Refresh the gate effects](../../docs/dev/generated-assets.md#sprite-renderer-and-tooling-notes), then render and bake the burst. |
| Draw order or playback | [prototypes/entities.lua](../prototypes/entities.lua), [scripts/gate_visuals.lua](../scripts/gate_visuals.lua), and the [emulator](../../tools/html-emulator/stargate/) | Regenerate `game-data.json` and check both render paths against the same wave frames. |
| [Opening sound](#opening-sound) | `OPEN_RUSH` and `opening_resonances` in [generate.py](../resources/audio/generate.py) | Run `python3 stargate/resources/audio/generate.py --only stargate-open` from the repository root. |
| [Closing sound](#closing-sound) | `CLOSE_RUSH` and `generate_close` in [generate.py](../resources/audio/generate.py) | Run `python3 stargate/resources/audio/generate.py --only stargate-close`. |
| [Playback gains](architecture.md#gate-sounds) | [prototypes/entities.lua](../prototypes/entities.lua) | Run `npm --prefix tools/html-emulator run game-data` and [check the mix](testing.md#checking-the-sound-mix). |

The game and emulator use the same five [opening sheets](../graphics/entity/stargate/). The raw `stargate-kawoosh.png` contains the moving mist and crest at half brightness. View the composite to judge color. The `series` preset and numbered snapshots in `tools/sprites/out/` are local experiments.

### What to preserve

| Decision | Reason |
| --- | --- |
| One 3.2 s formation, with the center already brightening as the ring converges | Playing a 2 s opening first made the gate appear ready before the burst began. The light now grows into the burst at 0.4 s. |
| The column itself forms behind the white band | The same billows, moving crests, and steam lift off the ring at launch. Starting with a calm veil made the first burst frame change material. |
| A wide white focusing band, but no white border on the extended column | These are different effects. The moving band focuses attention on the center. A fixed bright rim made the base look solid. |
| A full circular attachment with a dense upper rim | Pinning the mesh fixes holes. The veil's cover gradient hides the top of the rails. The billows retain their own density and the middle transmits a fifth less background light while extended. |
| Moving crests, a pale core, and denser, shaded mist | The fixed outline and static specks looked frozen during the hold. Dense white steam hid the motion. Keep visible depth and moving light between the billows. |
| A restrained return with one inward dip and one smaller rebound | Outward spray left a smoke ring. The center should carry its momentum through the gate plane while the rim stays put. |
| A luminous, partially transparent handover | A baked blue disc hid the track. A dark rebound and two sets of ripples also made the switch to the active veil visible. |

## Goal

The event horizon pushes out of the ring as a misty column of water. It holds for a moment, pulls back into the ring, and settles into the shimmering veil. The film supplied the shape and rhythm. The gate's own ripples, lighting, and transparency make the effect readable from Factorio's camera. The burst and the pool should look like one continuous surface.

## Reference material (local only, not in git)

- **Source video:** "Kawoosh to Season 2" (YouTube `_7qxYtTZZA8`), 2:35, 1920×1080, 24 fps.
- **Local copy:** `~/Movies/kawoosh-reference/kawoosh.mp4`. It was recorded in the browser through the dev Chrome on port 9333, because yt-dlp failed with HTTP 403 without a PO token provider (`bgutil-ytdlp-pot-provider`).
- **Contact sheets** (one tile every 2 frames): `~/Movies/kawoosh-reference/sheets/` (`movie-open.png`, `movie-collapse.png`, `front.png`, `side.png`, `vertical.png`).
- **Full frames:** `~/Movies/kawoosh-reference/frames/` contains `open.jpg`, `close.jpg`, and `f-<seconds>.jpg` at 4.9, 5.1, 5.3, 5.6, 12.2, 12.5, 12.8, and 13.1 s. Extract more with:
  ```sh
  ffmpeg -ss 5.3 -i kawoosh.mp4 -frames:v 1 -vf "crop=1440:620:240:230,scale=720:-2" f.jpg
  ```
  Contact sheets are too small to judge texture. Always look at full frames.
- **Reference stills for the sandbox overlay:** `tools/sprites/out/kawoosh-ref/*.jpg` (git-ignored).
- **Key timestamps:**
  - 0:05–0:06: film burst
  - 0:11–0:13: film pull-back
  - 0:31–0:33: series, front view
  - 0:42–0:44: series, gate lying flat
  - 0:53–0:55: series, side view

### Measuring the four short clips

The December 23 and 24 study used four additional local files: `original-kawoosh-extract.mp4` (24000/1001 fps), `side_kawoosh.mp4`, `kawoosh_visual_from_top.mp4`, and `front_kawhoosh.mp4` (24 fps). Each has its own time origin. Frame numbers below start at zero. The clips supplied measurements and visual references only. The renderer does not read them.

1. **Reach.** In the first clip, crop to `1440:618:240:230` with ffmpeg. The lower part of the opening is outside the shot. Fit an ellipse to the bright inner boundary before the burst obscures it (frames 17 and 22). The fitted center is near `(914, 405)`, with axes about 782 and 318 px. Use the long axis as one opening diameter. Scan the leading edge between rows 250 and 462, requiring at least 12 bright blue samples in a column to reject isolated spray. At frame 46 (1.92 s) the edge is near x = 109. Varying the blue threshold from 116 to 205 moves it from 108 to 111. The projected reach is `(914 − 109) / 782 ≈ 1.03` diameters.
2. **Viewpoint.** The axis ratio of about 0.406 sets the approximate angle of an orthographic view. In the sandbox, aim from `(9.14, 0, 5.36)` at `(0, 0, 1.3)`. Scale each view by its opening diameter and measure from the center to the visible tip, including the rounded front. D, E, and F measured 1.34, 1.19, and 1.07 diameters at frame 20. The lens and perspective of the film are unknown. These are screen measurements, not axial lengths.
3. **Width.** The overhead shot loses the tip at full reach. In the 1300 × 1040 study crop, measure across the neck at x = 320 and the body at x = 780. The ratio changes from `511 / 556 ≈ 92%` at 1.00 s to `440 / 604 ≈ 73%` at 1.38 s. The camera moves, so use the ratio within each frame. The narrowest point moves as well. Use this as a guide to the change in shape.
4. **Light and return.** The front view shows an uneven crescent on the upper left. The side view separates the shaded neck from the rolling shoulder. In the original extract, compare frames 46, 53, 57, and 61. The front breaks up and thins while it is still extended. The outside starts returning before the tip disappears.

## Observations from the footage

- **Forming:** about 0.3–0.5 s. A bright ring moves from the rim to the center. A dark funnel shows in the middle of the pool (4.9 s). Then a white flash fills the gate for 1–2 frames.
- **Burst:** about 0.4–0.7 s, easing out.
  - **Shape:** a column with a flat, rounded front, a slightly wider head with a rolled rim, and a bumpy top edge. The series version is a rounded cylinder.
  - **Texture:** see-through, misty, and gray-blue, full of fine bright droplet specks. Layers inside it show through. It is neither solid foam nor billowing cloud.
- **Hold:** about 0.3–0.6 s. The surface keeps churning.
- **Pull-back:** about 0.8–1.2 s, with a different shape from the burst. The front loses its smooth outline and frays into ragged spray that flies apart. What is left collapses into a sparkling, speckled dome on the ring, which calms into the pool.
- **Overall:** about 2.5–3 s from the first ripple to the flat surface.
- **Practical effect in the film:** an air cannon fired into water.

## Decisions

- **The burst is the veil:** the event horizon itself stretches out, and it settles back into the active veil.
- **No rotation** (`spin` 0). A fixed, slight spiral remains (`twist` 0.15).
- **Shape:** the base fills the opening. The neck narrows as the head rolls forward. The rim stays fixed throughout the return.
- **Length:** 2.10 opening radii, about 9.77 tiles along the centerline. The camera projects the lower part of the rounded head farther south. At frame 16 the baked sprite reaches 11.39 tiles south of the gate center at 50% opacity.
- **Look:** pale mist with fine white foam. The base stays light. The shadows under the crest give the moving front depth.
- **Drawing:** the moving burst and each half of the veil use normal blending for coverage and additive blending for light. The sandbox approximates the flat pool. Judge the final color in the emulator.
- **Motion:** every part keeps moving, like the veil. A pattern that looks fine paused looks wrong in motion if its structure stands still.

## Sequence

1. **Opening:** a white crest runs inward from the rim. Mist forms behind it. The center flares before the two sides meet.
2. **Burst:** the central light travels out on the leading face and disperses into the mist. The column holds at full extension.
3. **Pull-back and settling:** the foam draws in with the dome. The rim stays fixed while the center travels behind the ring, rebounds once, and settles flat. The core carries the active veil's wave pattern throughout the burst.
4. **Handover:** the active layers (`cover-veil-*` and `glow-veil-*`) take over during frames 37 to 45. The sprite preview, emulator, and game use the model's `VEIL_ALPHA` weights. The same frame of the 48-frame wave loop drives the burst and both halves of the veil.
5. **Active veil:** the active veil keeps running on its own loop.

### Timeline in the preview model

Veil formation takes 48 frames at 15 fps (3.2 s). Frame numbers start at 0. Frame `f` is at `f / 15` seconds from the first ripple, or `1 + f / 15` seconds from the start of the discharge. The motion itself takes 3.1 s (`kawooshDuration`). The remaining time lets the active veil finish the same loop. Shutdown does not use the burst: the open veil fades out (see [architecture.md](architecture.md#the-veil)).

| Phase | Time (s) | Frames | What happens |
| --- | --- | --- | --- |
| Ignition | 0–0.40 | 0–6 | The center lights up as the rim fills. The light peaks at frame 6. |
| Burst | 0.40–1.05 | 6–15 | The light moves forward with the water and fades by frame 10. The column grows with `burstEase` 2.2. |
| Hold | 1.05–1.20 | 16–17 | Full length. Frame 16 is the strike. The shoulder keeps rolling. |
| Pull-back | 1.20–2.50 | 18–37 | Frame 18 starts at full length. The sides draw in, the current reverses at 1.375 s, and the tip breaks into trailing spray. |
| Recoil | 2.50–3.10 | 38–46 | The center dips 0.30 gate radii behind the ring, then returns 0.11 radii in front. |
| Handover | 2.47–3.00 | 37–45 | The covers and lights take over during recoil. |
| Active veil | 3.00–3.20 | 45–47 | The veil alone. The next frame is frame 0 of its loop. |

The phase boundaries fall between samples. Frame 6 is both the last masked frame and the first burst frame, with zero extension. Frame 7 is the first visible column. The last small displacement is hidden once the overlay clears on frame 45. `gateLook` changes from `activating` to `active` at frame 48. It keeps the elapsed time beyond that boundary so a slow browser frame cannot restart the waves late.

### Opening sound

`stargate-hum.ogg` loops at its normal volume from charging until shutdown. The loop continues through ignition and recoil.

The game and emulator play `stargate-open.ogg` once, on the first ripple after discharge. The blast belongs to ignition. The whoosh follows the column out and back. The [generator](../resources/audio/generate.py) fits both to the animation by moving the sound's keyframes while keeping the measured pitches. The two reference clips below supplied measurements only. Rebuilding the sounds requires neither clip.

X keeps the existing audio. The sound envelope turns at 1.50 s, 0.30 s after the surface starts to shorten. At that point the tip still has about 93% of its reach. The first ripple, the passage through the ring at 2.50 s, and the echo retain their original timing.

| Reference (`kawoosh_sound_ref.mp4`) | Sound timeline | Sound |
| --- | --- | --- |
| 0.03–0.60 s | 0–0.40 s | A sharp blast sweeps down in frequency over a low note near 65 Hz. |
| 0.60–1.70 s | 0.40–1.50 s | The spray grows louder as the column launches. The roar drops from about 330 to 160 Hz at full extension. |
| 1.70–2.66 s | 1.50–2.50 s | The rush dips as the column turns, then swells until the center crosses the ring. |
| 2.66–4.19 s | 2.50–4.10 s | The bright spray falls away in 40 ms. A hollow echo follows the dip at frame 39. A softer cluster of tones rings through the rebound at frame 44. |

The game mix raises both the ignition blast and the rush by 3.5 dB (1.5 times the RMS amplitude). The boost eases out over the last 35 ms of the blast and back in over the first 35 ms of the rush. It ends just before the echo.

The sustained tones near 330 and 160 Hz can sound like a voice. The generator cuts the column's pitched midrange by 12 dB before reverb and shifts the emphasis to the broader noise bands near 310 and 150 Hz.

The switch to `active` at 3.2 s does not replay the cue. The echo continues for another 0.9 s over the hum.

### Closing sound

The hum stops and `stargate-close.ogg` starts when the veil begins to fade. The direct sound lasts 60 ticks, the same as `FADE_TICKS` in `scripts/gate_visuals.lua`. The [generator](../resources/audio/generate.py) shortens the lead-in so the final sweep can play at its original speed.

The game and emulator play the closing sound at 0.64 volume, 20% below the opening's 0.8. This keeps the short hiss from overpowering the opening rush.

| Reference (`kawoosh_closing_cound_reference.mov`) | Game | Sound |
| --- | --- | --- |
| 0.24–1.00 s | 0–0.16 s | A short swell with less of the recording's sustained bass. |
| 1.00–1.92 s | 0.16–0.72 s | The rush broadens, then most of its energy shifts below 350 Hz. |
| 1.92–2.20 s | 0.72–1.00 s | The spray rises from about 650 Hz to 5 kHz. The hiss cuts off in the last 10 ms. |
| 2.20–3.24 s | 1.00–2.00 s | Only the muffled reflections remain. |

`CLOSE_RUSH` shapes 15 bands of seeded noise. `generate_close` sends a copy through the hall with extra bass below 125 Hz. The direct sound stops when the veil disappears, so there is no impact after shutdown.

## Current technique (in detail)

The sandbox and sprite model share the motion, geometry, and shaders in `tools/sprites/lib/kawoosh.js`. The sprite preview uses the model's metadata. The emulator reads the opening layout and sequences from the resolved game prototypes.

### Timeline: `kawooshState(P, t)`

`ext` is the length fraction. `pull` measures progress through retraction. `dome` thins the spray and changes its distribution. `shape` in `update` controls the actual dome profile. `settle` controls the transition to the veil. `bend` is the signed depth of the center during recoil. Positive depth points south, out of the gate. Negative depth is behind the ring. All lengths below are in gate radii unless marked otherwise.

Each phase uses its own progress `k` from 0 to 1. The preset durations in seconds are `tRipple = 0.4`, `tBurst = 0.65`, `tHold = 0.15`, `tRetract = 1.3`, and `tFade = 0.6`.

1. **Launch.** `ext = 1 − (1 − k)^2.2`. The fast start carries the flare forward. The zero end speed lets the column reach full length without a sudden stop.
2. **Hold.** `ext = 1`. The noise, waves, and steam keep moving. The spiral stays fixed.
3. **Pull-back.** `ext = 1 − k² × (1 + (2 − slope) × (1 − k) + 1.34 × (1 − k)²)`. The end slope is `2π × recoil × tRetract / (length × tFade)`, capped at 3. Without a recoil phase the slope is zero. The extra `1.34 × k² × (1 − k)²` shortens the middle of the return without altering either endpoint or either endpoint velocity. At 2 s, 63% of the centerline length remains.
4. **Recoil.** `ext = 0` and `bend = −recoil × sin(2πk) × (1 − k)`. The preset uses `recoil = 0.4`. The center crosses the plane at about −4.19 radii per second on both sides of the transition. One damped cycle gives a deep hollow, a smaller rebound, and zero speed at rest. Restarting from zero speed would put a pause at the plane.

### How the foam returns

The motion of the surface and the motion of the material on it have separate clocks. X keeps U's geometry and timing. U drove the fine spray, swells, and underlying mist with the same reversing `flow`. Even with a changing silhouette, individual patches retraced their launch paths. X adds a depth-dependent displacement and lateral movement. All terms are functions of sample time and a stable seed. Scrubbing backwards or rendering frames out of order gives the same result.

```js
// t is in seconds from the first ripple. b = 1.05, c = 1.20 for vortex.
const turn = Math.max(0, t - b - .055), span = .54;
const flow = t - (turn < span ? turn * turn / span : 2 * turn - span);
const age = Math.max(0, t - c);
const shear = age * age / (age + .17);
```

The current starts slowing at 1.105 s, reverses at 1.375 s, and reaches inward speed 1 at 1.645 s. `shear` starts at zero with zero slope, so there is no jump at frame 18. For a card with seed `q`, compute:

```js
const eddy = Math.sin(3 * q.th + q.u * 4.5 + .72 * t);
const travel = q.u + (flow + shear * (.08 + 1.20 * q.depth + .18 * eddy))
  * P.puffFlow * (.7 + .6 * q.depth);
const u = travel - Math.floor(travel);
const lateral = shear * (.50 * eddy + .25 * Math.sin(q.phase + 1.8 * t)) * (1 - .55 * settle);
```

`q.depth` ranges from 0 near the inside to 1 on the outside. The inner cards move back first. Outer cards can continue toward the tip relative to the shortening surface. `lateral` adds radians to the original angle and sway. Nearby seeds share a turn, and their phases prevent a rigid rotation. In the mist shader, three low-frequency noise samples displace the billow coordinates by `shear × (1 − settle) × (1.8, 1.8, 2.4) × drift`. The veil waves keep running forward throughout.

To check the difference, match cards by their seeded phase before and after reversal. At 0.90 and 1.85 s, `flow` is 0.90 in both U and X. Divide each card's axial position by the instantaneous burst length at each time, then take the absolute difference. The median was about 1% for U and 14.1% for X (516 matched cards). The [motion test](../../tools/sprites/tests/kawoosh-motion.mjs) takes the centers of cards with strength above 0.33 in both samples and discards jumps over half a length at the wrap. It includes the small displacement of the spray ahead of the crest. It does not measure velocity in tiles per second.

### Why the dome changes shape

Shortening the outgoing column alone would carry a round head all the way back to the ring. X blends the profile toward `sheet = baseR × sqrt(1 − u²) × (1 − 0.53 × smoothstep(0.07, 0.95, u))` with weight `draw = 0.84 × smoothstep(0, 0.73, pull)`. This widens the attachment and narrows the front. `shape = smoothstep(0.59, 1, pull)` then blends the result into a full dome of radius `baseR × sqrt(1 − u²)`. At launch the same dome starts flat and gives way to the normal profile over 1.5 radii of extension.

The axial coordinate initially varies as `u`. Over the last 34 percent of the pull, `surfaceZ` changes that factor to `u³`. On the unit dome this is `(1 − r²)^(3/2)`, where `r` is distance from the center. Both displacement and slope vanish at the rim. The center can therefore travel behind the ring without pulling the edge loose. Only `bend` becomes negative. Keeping the column length nonnegative avoids reversing the skin or restarting the spray. The mesh remains visible through the zero crossing.

| Frame | Center relative to the gate plane | What to look for |
| --- | --- | --- |
| 37 | 0.14 radii in front | The last shallow dome. |
| 38 | 0.13 radii behind | The center has crossed the plane. |
| 39 | 0.29 radii behind (1.34 tiles) | Deepest sampled hollow. The veil crests crowd together. |
| 42 | In the plane | The center is moving out again. |
| 44 | 0.11 radii in front (0.51 tiles) | Highest sampled rebound. The active layers have reached 96% strength. |
| 46 | Less than 0.01 radii in front | The active veil is visible on its own. |

### Shape: lathe mesh

- `profile(P, u, shape, roll, draw)` gives the radius along the burst (`u` from 0 at the gate to 1 at the front). `baseR` is 1. At `u = 0.24` the radius reaches `0.72 − 0.285 × roll`. It stays there until `u = 0.24 + 0.115 × roll`, then grows toward `0.68 + 0.035 × roll` at `u = 0.58 + 0.095 × roll`. The cap starts at `u = 0.61 + 0.05 × roll` with exponent `capFlat = 2.65`. These are profile controls before the return blend and displacement.
- `roll` multiplies a smooth rise between 0.6925 and 1.455 s by a fall between 3.5% and 51% of the pull. The two overlap. The shoulder continues rolling after maximum reach. `peel` rises over 4% to 35% of the pull and falls over 57% to 88%. It increases displacement toward the tip and separates the trailing spray from the surface.
- The mesh (140 × 112) carries grooves (`arms`, `armDepth`, `twist`) and noise lumps (`noiseAmp` 0.042, `noiseScale` 5), which flow over time (`noiseFlow` 0.75) so the outline churns.
- The three grooves (`armDepth = 0.045`) and displacement start at zero and build over the first 16 percent of the column. The mist starts at the full opening radius. Its vertex shader tapers it to `coreScale = 0.985` over the first 0.4 gate radii. Previously the deepest groove at the base left only `0.97 × 0.93 = 0.9021` of the radius. Raising opacity could not fill that missing geometry.
- Broad swells (`swell` 0.04) travel along the column and roll over its head. Their displacement falls to zero at the gate. The grooves and swells smooth out as the dome flattens.
- The folds (`foldAmp`) are now 0. They were ruled out as a cause of stripes, but they are not needed.
- Average the normals at the two ends of each angular row. The tip ring shares one averaged normal from the preceding row. Both steps hide shading seams. The swells use Cartesian coordinates so the tip vertices coincide.

### Water skin (`skin`, MeshPhysicalMaterial)

The skin adds a faint sheen. `opacity` starts at 0.1 and falls with `1 − settle`. The material uses `water = 0.3`, `thickness = 1.2`, `roughness = 0.4`, `tintDepth = 3`, and `gloss = 0.2`. At higher opacity it gave a glassy look and a gray outline around the steam. `lipSize = 0` and `droop = 0` in the reference preset. The optional torus at the gate is unrelated to the moving white focusing band.

### Mist core (`cloud`, ShaderMaterial on the same lathe mesh)

- **Drawing:** back side, see-through, no depth writes, clipping chunks included.
- **Billows:** smooth `fbm` noise (`cloudScale` 4.6, `cover` 0.85). A second sample toward the light `(-0.65, 1, 0.35)` shades the underside. The lathe normals point inward, so the shader reverses them for lighting.
- **Foam:** `frontLight` sets the brightness and the strength of the white flecks on both the mist and the spray. The lower spray overlaps the head in the game view. Its fill light falls off earlier to preserve the blue folds behind the bright crest.
- **Colors:** `surgeColor` starts with the veil's cover `(6, 40, 60) / 255` plus `1.6 × (0.12, 0.62, 0.95) × v`. Light varies `v` from 0.115 to 0.445. The shader adds up to 0.021 green and mixes toward `(0.94, 0.98, 1)` where air and bubbles scatter light. This keeps the foam close to the veil's 200° hue. The white ignition crest is separate.
- **Blue rim:** `gate` is the projected coordinate on the opening. The radius for the base light uses `length((gate.x, max(gate.y, 0)))`. This lets the light continue down the neck. Noise shifts the edge slightly. The light tapers between 0.53 and 0.84 radii, leaving roughly the outer quarter blue. Near the lower rim the outgoing spray and base light both fade. Taking their maximum alone left a blue band. Blend up to 63% toward `spray + (1 − spray) × base`. `throat` fills up to 35% of the remaining contrast in the shaded neck and fades out before the head. This is a color adjustment. Rail visibility is controlled separately.
- **Waves:** `veilWaves` samples `veilValue` from `lib/stargate-parts.js` into a 160 × 160 single-channel texture for each loop frame. Both the sandbox and the preview use it. The shader stretches the pool across the length of the column. Two scales of noise bend the crests. During recoil the crests crowd towards the hollow, then spread back out as the center rises.
- **Opacity:** `cloud` (1.45) sets the density. The base alpha is `density × mix(0.38, 0.62, billow) × smoothstep(0, 0.65, facing)`. At full extension the minimum is `(0.70 + 0.15 × billow) × smoothstep(0, 0.43, facing)`. Highlights and moving specks add opacity up to 0.96. As the pool forms, the top becomes denser than the bottom to preserve the track below. The baked opening texture would make the pool opaque.
- **Contact with the ring:** grazing angles make the sides of the column almost transparent. `seal` gives the core the veil's projected depth near the rim. Its weight falls away between 0.07 and 0.46 radii along the column. It also fades as the total reach drops from 0.60 to 0.12 radii. The sprite model sets the final opacity after the steam is drawn.
- **Fraying:** `fray = (0.7 × dome + 0.37 × peel) × (1 − settle)` opens ragged gaps at the head. An early version exposed the deck through the center as the surface turned edge-on. `taut` maintains a minimum opacity of `0.82 + 0.10 × billow` inside 0.45 projected radii, tapering to zero at 0.96. It fades away as reach falls from 0.87 to 0.12 radii.
- **Flow:** `cloudFlow` 1.85 carries the billows and specks with the reversing current.

### Why the waves stay in step

The active veil combines 28 wave trains with broader surges in [`veilValue`](../../tools/sprites/lib/stargate-parts.js). `veilWaves` samples the same function at `frame / 48`. It stores brightness alone, capped at 1.2 and scaled into one byte. The texture starts at the bottom, so its sample rows reverse the canvas convention. The sandbox reuses the 48 masks when scrubbing.

Projecting just `x` and `y` onto the column would stretch one strip along each side. Instead, for reach `L`, the shader starts with `water.y = (y + 0.6L − 1.2z) / (1 + 0.6L)`. As the dome forms, the coordinates move towards `(x, y) × (1 − 0.65z)`. Negative depth then draws the crests towards the hollow. As `settle` rises from 0.48 to 0.65, the shader aligns those crests with `(x, y − 1.192z)`. The coefficient is `tan(50°)`. Without that last correction the moving dome and the flat glow showed two sets of crests.

The moving sheet approaches `(0.085, 0.55, 0.86)` before the handover. Its shading varies by only `0.05 × depth` around that value. The previous darker base and stronger shading made the recoil look shadowed. The extra light in the active layers cannot brighten an opaque sprite drawn above them. Brighten the water itself and preserve its transparency instead.

### Steam (`puffMesh`, InstancedMesh of camera-facing cards)

- **Count and size:** `puffs` 840, `puffSize` 0.18 of the local radius (at least 0.6 radius), opacity factor `steam` 0.8.
- **Cards:** the vertex shader turns each card to face the camera. The fragment shader draws a round fade, broken into wisps by `fbm`, and shades the card as a sphere. `lightView` turns the light into view space in `onBeforeRender`. Colors run from `(0.16, 0.31, 0.56)` to `(0.97, 0.99, 1)`.
- **Sorting and depth:** cards are sorted back to front for the 50° camera (by `y × 0.766 + z × 0.643`) and drawn with `depthTest: false`.
- **Stream:** each card rides from the gate to the front and is reborn at the gate (`puffFlow` 0.36, speed varied by `depth`). `life` fades the card in and out at the ends of its path. The same seeded placement and per-card attributes reproduce the pattern even when depth sorting changes the draw order.
- **Sway and breathing:** each card sways around the column (±0.15 rad) and breathes (±8 percent), each with its own random `phase`.
- **Changing wisps:** the seed follows the card through depth sorting. The pattern evolves with `time` instead of jumping when a card moves.
- **Pull-back:** the foam strength rises from `0.12 + 0.52 × roll` to `froth` (0.88). Fine grain breaks the bright arcs into droplets. The lag term is `0.22 × sin(π × pull) × pull`, weighted by `depth²`. Its radial contribution is 0.12 times that value and the axial contribution is `0.88 × u` times it. Near the tip `slip` adds `peel × smoothstep(0.47, 0.97, u) × (0.37 × depth³ − 0.21 × (1 − depth))` to the axial position. Outer droplets run ahead while inner droplets drain. `inner` brings some cards closer to the axis and `drain` reduces the density at the head. The last foam clears during the dip.
- **Sandbox:** the sliders are in the Steam section.

### Flash

The column starts as a flat dome. Its core and steam share a hole that shrinks from 1 to 0.18 gate radii during frames 0 to 6. The steam cards face the camera, so the shader projects their pixels back onto the gate plane before masking them. The outer clusters stay bright. The inner ones thin out to avoid stacking into a white disc. As the column extends through the first 1.5 radii, the dome spreads into the normal profile.

`flashMat` draws the white crest and the expanding central light. The white band is 0.1 gate radii wide. The wave mask perturbs its radius by `0.045 × (wave − 0.45)`. The white core hides the edge of the clipped mist. The light at the center starts growing while the hole is still open. Its radius is `0.08 + 0.58 × fill²`. At launch the light follows the leading face for 0.22 s.

| Focusing band | Candidate 44 | Candidate 45 |
| --- | --- | --- |
| Solid white half-width | 0.025 radii | 0.05 radii |
| End of white falloff | 0.093 radii | 0.186 radii |
| Halo | Single smooth falloff ending at 0.16 radii | Gaussian `exp(−distance² / 0.20²)` fading to zero between 0.24 and 0.40 radii |
| Color outside the white core | Cyan | Pale cyan grading to blue on both sides |
| Stationary highlight at the gate | Narrow white line | None |

The static highlight and the focusing band belong to different shaders. Change `flashMat` for the band, `cloud` for the contact opacity, and the mesh for the fit. Changing the iris radius to widen the band would move the water front out of alignment.

### Sprite model: `tools/sprites/models/stargate-kawoosh.js`

- The preview combines `main-single`, `top`, the four veil layers from `models/stargate.js` with `opacity: VEIL_ALPHA`, and `kawoosh`.
- The `kawoosh` layer uses WebGL at 32 px per tile (`halfRes: true`), with no ground cut.
- `animate` passes the burst time to `update`. The real veil layers keep their own cover and additive light, including the partial transparency over the tracks.
- The burst takes and casts no building shadows (`unshadowed`, `noCastShadow`).
- Group scale: `VEIL_R` = `RING.inner + 0.05` = 4.65 tiles. Position: `(0, RING.cy, VEIL_Z)`, with `VEIL_Z = RING_Z + 0.35`.
- The model has no export path (`export: null`).

### How the five layers fit together

The two halves of the active veil each have a dark cover and an additive light. The back cover uses 50 percent opacity away from the very edge. The front share rises smoothly with height. The lower opening therefore shows the track, while the upper opening hides more of the deck. The [active veil implementation](../../tools/sprites/lib/stargate-parts.js) splits the light between the halves. Keep both halves on the same frame, even while changing their strength.

| Frames | Four active layers | Moving overlay |
| --- | --- | --- |
| 0–6 | Hidden. | White focusing band and central flare over forming mist. |
| 7–37 | Hidden. | The column, mist, and then the returning water supply the whole surface. |
| 38–44 | Multiply each cover and light by `smoothstep(37, 45, frame)`. | The bending sheet carries the highlights while its opacity falls. |
| 45–47 | Full disc at full strength. | Fully transparent. |
| 48 onward | Continue with frame 0 of the ordinary active loop. | No burst. |

The deck and lower lamps are below the back veil. Travelers, the upper arch, its lamps, and the mist are between the two halves, in that order. Putting the mist behind the arch cuts the steam off where the arch ends. The resolved shifts of all five opening layers include the gate's six-pixel vertical correction.

### How the mist hides the rails

`gateDepth` in the [sprite model](../../tools/sprites/models/stargate-kawoosh.js) runs after the water, crest, and steam are composited. It works on the full image before cropping and downsampling. Coordinates are relative to the gate opening. The center is `(0, 0)` and the top is `(0, 1)`. Use projected height rather than the height of a mesh vertex. Otherwise the transparent band moves over the rails as the mesh bends.

1. **Find the flat veil's depth.** The back cover has opacity `B = 0.5`. The front cover has opacity `F = veilFront(y)`, a smooth rise from zero at `y = −0.8` to one at `y = 0.8`. Together they transmit `T = (1 − B)(1 − F)` of the background. The lower edge transmits half, the center a quarter, and the upper edge none. The lights add color without hiding more track.
2. **Keep the depth of the billows.** At full extension, use the denser of the composited mist and the flat veil. Forcing the mist to the veil's opacity would expose the track through the thickest part of the column. The weight `m = smoothstep(0, 0.58, ext)` reaches one at frame 10 and falls back to zero over frames 31 to 38. The crest, flare, and spray outside the opening keep their own falloff.
3. **Thicken just the middle.** For opacity `a`, the final adjustment is `a + (1 − a) × 0.2 × m × mask`. This removes a fifth of the remaining transparency. A pixel at 90% opacity rises to 92%. The mask tapers from 0.36 to 0.56 radii above and below the center, and from 0.68 to 0.96 radii towards the rim. At ignition and during recoil `m = 0`, so this adjustment has no effect.
4. **Transfer coverage to the real covers.** At veil weight `w`, the returning covers transmit `(1 − wB)(1 − wF)`. The mist must supply the remaining opacity `1 − T / ((1 − wB)(1 − wF))`. For example, at the center on frame 41, `w = 0.5`. Each cover transmits 75%. The mist transmits `0.25 / 0.75²`, or about 44.4%. The three layers together still transmit 25%. At `w = 1` the mist clears completely. This also avoids division by zero at the opaque top.

**Brightness is separate from coverage.** Normal blending alone would dim the billows over the lower track. The mist sheet stores half the emitted color. Draw it twice, first normally and then additively. The second pass adds light without hiding more of the track. `preview.gain = 2` does the same in the sprite preview. As the mist thickens, the pool's extra light fades out in premultiplied color space. This preserves shading in overlapping clouds.

The hole is centered at `(0, VEIL_Z − RING.cy × cot(50°))` in projected tiles relative to the building center before applying `VEIL_DY`. Its horizontal radius is `4.65 × (1 − 0.82 × fill)`. Multiply that radius by `cot(50°)` for the vertical radius. At 64 px per tile the opening has radii of about 297.6 and 249.7 px. In the emulator's default capture the center is near `(550, 546)` after the six-pixel correction. The extra canvas height goes below the building.

### Reference files for X

The [bake](../../tools/sprites/kawoosh-bake.mjs) reads `out/stargate-kawoosh.json` and `out/stargate-kawoosh-kawoosh.png` from `tools/sprites/`. The four veil images come from the exported gate artwork. Only the local preview (`?kawoosh=local`) reads the renderer output directly in the browser.

The overlay has 48 frames of 363 × 545 px in eight columns and six rows. `halfRes: true` means each frame spans 726 × 1090 px on the 64 px per tile canvas before zoom. Its center is shifted by `(0.140625, 3.453125)` tiles. Read these values from the metadata on subsequent renders. The crop changes with the spray.

These SHA-256 values identify X. The main game sheet is 2,195,842 bytes. The local snapshot of `lib/kawoosh.js` alone cannot reproduce the result: the final opacity and light adjustments live in the sprite model.

```text
351be62070f7d8fbea2500786578250d460133d47e6088accb6aecc1416ab91a  tools/sprites/lib/kawoosh.js
32d69b4d35ac26bf11ba907632c2b3c657a2d2fa429680e49c585cdbc77b140a  tools/sprites/models/stargate-kawoosh.js
3c84208083f15777d6eba62bcc221c5a0317e478fdff8dc09c47cfda4b3d91bf  tools/sprites/out/stargate-kawoosh-kawoosh.png
f22527e4c670def5f209bed27245044f58bc79d01065f66081dd1f1f27e433ff  stargate/graphics/entity/stargate/stargate-kawoosh.png
```

## Game asset: how the kawoosh sheet is made

The game and emulator play two synchronized animations. The upper arch sits between them. Four short sheets carry the covers and lights of the veil with the opacity already applied to each frame.

### Pipeline

```text
tools/sprites/lib/kawoosh.js (vortex preset)
  + tools/sprites/models/stargate-kawoosh.js
      │  node render.mjs stargate-kawoosh            (in tools/sprites/, WebGL)
      ▼
tools/sprites/out/stargate-kawoosh-kawoosh.png + stargate-kawoosh.json   (local, not in git)
      │  node tools/sprites/kawoosh-bake.mjs         (repository root, cwebp and headless Chrome)
      │  + stargate/graphics/entity/stargate/stargate-{cover,glow}-veil-{back,front}.png/.lua
      ▼
stargate/graphics/entity/stargate/stargate-kawoosh*.png + stargate-kawoosh.lua
      │  prototypes/entities.lua: two animations
      ├── scripts/gate_visuals.lua: play_kawoosh(record)
      └── tools/html-emulator/stargate/: loadOpening() with game-data.json
```

`render.mjs` writes the local preview. `kawoosh-bake.mjs` converts it into the game sheets. `./make.sh stargate` packages those sheets as they are. The emulator loads them from the mod directory. `npm --prefix tools/html-emulator run game-data` extracts their layout and frame sequences from Factorio's prototype dump.

### Inputs

| Input | What the bake takes from it |
| --- | --- |
| `out/stargate-kawoosh-kawoosh.png` | The burst overlay: 48 frames of 363 × 545 px, eight a row, at 32 px a tile (`halfRes`). |
| `out/stargate-kawoosh.json` | `sheets.kawoosh` (size, `line_length`, `shift` of `(0.140625, 3.453125)` tiles) and `sheets["cover-veil-front"].preview.opacity` (one weight per frame). |
| `stargate-cover-veil-back.png`, `stargate-cover-veil-front.png` | The veil's two dark covers: one picture each, full resolution (64 px a tile), normal blending. |
| `stargate-glow-veil-back.png`, `stargate-glow-veil-front.png` | The veil's two lights: the 48-frame wave loop, half resolution (32 px a tile), additive. |
| The four `.lua` files beside them | The bake reads `width`, `height`, and `line_length`. The game reads `shift` directly from these files. |

### What the bake does for frame `f`

X was approved after a WebP encoding step. To preserve its exact colors, the bake runs `cwebp -q 91 -alpha_q 100 -m 5 -mt` in memory before scaling the mist. Alpha stays lossless. With `cwebp` 1.6.0 and the same Chrome build, all five output PNGs matched X byte for byte. The bake writes no WebP file. Playback uses the five PNGs.

1. Scale each decoded mist frame to half size, rounding both dimensions up: 182 × 273 px, 16 px a tile, drawn at scale 2. The shaders already cut the hole at ignition.
2. For each veil layer, keep one blank frame for frames 0 to 37. Store frames 38 to 47 in the next ten slots. Use the single picture for a cover and wave frame `f` for a light. Multiply each by `veilAlpha[f]`.
3. Scale the covers to half size as well (32 px a tile, drawn at scale 1). Keep the lights at their size (32 px a tile), so they match the live veil exactly. Keep every layer's shift and blend mode, and keep each frame centered. Flattening the lights onto a transparent canvas with `lighter` also adds alpha. It makes the track disappear just before the loop starts.

The light frame used is `f` itself. The veil loop and the burst both have 48 frames at 4 ticks each (15 fps), so frame 47 of the bake leads straight into loop frame 0.

### Output and how the game plays it

- `stargate-kawoosh.png` has 48 frames. `stargate-kawoosh.lua` stores the burst's `width`, `height`, `scale`, `shift`, and `line_length`. It also stores `veil_frames` and `veil_columns` for the four short sheets, and the covers' frame sizes (`cover_veil_back`, `cover_veil_front`) and `cover_scale`.
- `stargate-kawoosh-cover-veil-back.png` and `stargate-kawoosh-glow-veil-back.png` form the back pair. The two files ending in `-front.png` form the front pair. Each has 11 frames in four columns and reuses its active sheet's shift. The lights also reuse their active sheet's frame size.

### Resolution

The burst and the covers are stored at half the resolution of their sources. The opening uses about 23 MB of video memory (uncompressed RGBA).

| Sheet | Pixels a tile | Frame | Video memory |
| --- | --- | --- | --- |
| `stargate-kawoosh.png` | 16 | 182 × 273 | 9.54 MB |
| `stargate-kawoosh-cover-veil-*.png` | 32 | 294 × 250 and 294 × 215 | 7 MB |
| `stargate-kawoosh-glow-veil-*.png` | 32 | 296 × 219 and 296 × 218 | 6 MB |

This was checked in game with a graphics probe that screenshotted the same opening with both versions every 8 ticks.
- From tick 184 to the open veil, the screenshots are identical.
- At normal zoom, the two versions are hard to tell apart.
- At zoom 1, the full splash (around tick 120) shows softer spray, with fewer sharp droplets. This was accepted.
- The covers showed no visible change. They are smooth gradients: halving them changed pixels by 0.1 to 0.4 levels out of 255 on average.
- Halving the burst changed pixels by 1.8 levels on average, but that average hides the spray. Judge a lower resolution from zoomed screenshots, not from the average error.
- `opening_sequence` in `prototypes/entities.lua` converts the zero-based timeline to one-based Factorio indices. The short sheets use index 1 through frame 37, then indices 2 to 11. Each sequence repeats its last index for a 49th slot.
- `play_kawoosh` in `scripts/gate_visuals.lua` offsets both animations by the current game tick so they start together at frame 0. They can run for 196 ticks. At `VEIL_FORM_TICKS` (192 ticks), `show_veil` selects the companion variation showing loop frame 0 and stops both animations. The extra slot covers the gate's 3-tick update, so no tick goes blank.
- Shutdown does not use these sheets. The open veil fades out over 60 ticks instead (see [architecture.md](architecture.md#the-veil)).

### Rebaking and checking

First [render the candidate](#render-a-candidate). The bake needs `cwebp` and Google Chrome through the sprite renderer's `playwright-core`. Install the emulator dependencies once with `npm --prefix tools/html-emulator ci`. On a Steam-only Mac, set [`FACTORIO_BIN` and `FACTORIO_DATA`](../../docs/dev/testing-and-probes.md#without-applicationsfactorioapp-steam-only-macos) first. Run these commands from the repository root. The Factorio checks share one working directory. Run them in order.

```sh
node tools/sprites/tests/kawoosh-motion.mjs
node tools/sprites/kawoosh-bake.mjs
npm --prefix tools/html-emulator run game-data
npm --prefix tools/html-emulator test
./tests/run-prototype-tests.sh
./stargate/tests/run-runtime-tests.sh
git diff --check
./make.sh stargate
```

- **Inspect the mist alone.** Crop frames from the sheet with ffmpeg, frame `f` at column `f % 8` and row `f // 8`. The raw mist stores half its light. For example, frames 3 (iris), 12 (column), and 42 (handover) side by side:
  `ffmpeg -i stargate-kawoosh.png -filter_complex "[0]crop=182:273:546:0[a];[0]crop=182:273:728:273[b];[0]crop=182:273:364:1365[c];[a][b][c]hstack=3" -frames:v 1 check.png`
- **Motion test.** Checks the strike frame, timing, monotone return, velocity through the ring, displacement of individual foam patches, and deterministic scrubbing. Run it after editing the shared generator.
- **Prototype suite.** Checks both opening animations, the blend modes, the 49 sequence entries, the final wave frames, the sheet sizes, and the scale and position of both mist passes.
- **Runtime suite.** Checks that the kawoosh and the veil companions never draw together, that lamps stay yellow for the 192 ticks, and that the light rises and settles. It samples ticks 48, 154, 183, and 197.
- **In game.** Compare the final frames against the same gate 192 ticks later. Use the same light and lamp color in both shots. At night even two identical gates can light each other differently.

### Keep in step

- **Frame count.** The bake, the prototype (`VEIL_FRAMES`), `KAWOOSH`, and `VEIL_FORM_TICKS` all assume 48 frames at 4 ticks. The veil loop is also 48 frames. If the first fully settled frame changes, update `VEIL_LIGHT_STEADY` in `scripts/gate_visuals.lua`. Frame 45 starts at tick 180.
- **Veil artwork.** A new veil render (`node render.mjs stargate ... --export`) needs a rebake. If the cover gradient or the waves change, render the mist again too.
- **Determinism.** Use the same `cwebp` and Chrome versions for byte comparisons. Other versions may differ slightly in compression or rounding without any visible change.

## Experiment history

Candidate numbers refer to local snapshots in `tools/sprites/out/kawoosh-candidates/` (ignored by Git). A numbered PNG shows one frame over a flat background. Its `NN-label.kawoosh.js` records the shared effect code at the time. It does not include the model, renderer, or compositor. Copying an old module over the current one can break imports or pair the wrong veil timing with the burst. Use the tables below for the history. Numbers can skip because earlier versions of the script counted unrelated PNGs. Attempts before candidate 01 have no snapshots.

### From candidate 48 to X

The lettered comparisons used synchronized clips at 15 fps. The game views load the baked PNG at 16 px per tile into the emulator. They use a fixed canvas across versions so a shorter sprite cannot change the apparent size of the building. The side view uses the sandbox. Each replay adds six open frames to the 48-frame formation. All variants of a view occupy one video frame. The phone player draws the requested rectangles on a canvas, so switching versions preserves time. These clips are review material only.

| Versions | What changed | Decision |
| --- | --- | --- |
| A to D | A was candidate 48. B narrowed it. C used smaller, denser patches. D kept C's head and brightened the dark neck. | Keep the fine spray. Judge the projected overlap in the game view. |
| D to H | E and F tested shorter centerlines. G and H narrowed F's body by another 10% and 20%. | Keep F's 2.1 radii and H's width. |
| H to S | Restore the moving neck. Take the blue from the active veil, lighten the foam (N), extend it to the center (Q), and blend the overlapping regions (S). | Leave blue at the rim. Remove the horizontal band through the neck without whitening the head. |
| S to V | S's rounded head hung at full length and returned as a large drop. T turned earlier. U drew in the sides and let the front break up. V tapered to a point more quickly. | Keep U's outline, 0.15 s hold, and 1.30 s pull. |
| U, W, X, Y | W kept the current moving outward on the contracting surface. X let the inner mist turn before the spray. Y added stronger circulating eddies. | X preserved U's composition and broke the visible reversal of the foam. Check this at normal speed before stepping through frames. |

### Materials and look

| Attempt | Result | Why | Potential |
| --- | --- | --- | --- |
| Glass water skin (transmission 0.9, clearcoat), mist added as light | Slimy, watery, too glossy. The sandbox blew out to white. | A pre-rendered sprite cannot refract the live background. An additive layer alone cannot conceal it. | None for the body. A faint sheen might help at the edges. |
| Matte skin plus billowy mist with "crowns" (normal blending) | Better, but see-through. The deck showed through and it read as jelly. | Low opacity over a busy floor. | Opacity must stay high in the middle. |
| Opaque core with cauliflower bump puffs (`1 − abs(noise)` bumps, crevice shadow) | Iceberg, then snow mountain. Crisp hard surfaces. | Lit bumps on an opaque surface read as solid matter at sprite size. | Avoid. |
| Softer bumps, glow at thin edges, droplet glints | Still icy. The glints read as ice glitter. | Glitter on an opaque surface. | Specks work only inside see-through mist. |
| Noise texture on one smooth surface (candidates 01–04) | A flat "sky with clouds" texture. | No volume. A texture cannot fake overlap and self-shadowing. | None. |
| Lit spheres along the surface (05–06) | Real volume, but the outlines read as bubbles and the tip as grapes. | Hard sphere silhouettes. | Replaced by soft cards. |
| Camera-facing soft cards ("steam", 07) | A solid white blob when dense and large. | Too many and too opaque. | Thin and small cards work (08–09). |
| Steam over a deep blue core (08) | Too deep and saturated. | The film is pale. | None. |
| Steam over a pale icy core (09) | The user liked the steam edges, but the core was too solid. | The core was opaque. | Led to the film-based mist. |
| Mist core with droplet specks under thin steam (10 and 11) | The first convincing translucent column. | It matches the film's gray-blue mist. | Base of all later work. |

### Stripes and seams

| Cause | How it was found | Fix |
| --- | --- | --- |
| Below-floor parts hidden only inside the footprint, so straight seams showed at the building edge | Seams fixed in screen space across all frames | Disable depth testing on the sprite overlay materials. `unoccluded` only affects glow passes. |
| Shadow maps covering only a box around the gate | Suspected, not the cause | The burst is unshadowed anyway. |
| Custom ShaderMaterial ignoring clipping planes | The mist was not cut while the skin was | `clipping: true` plus the `clipping_planes_*` chunks. |
| A flat ground cut through a bumpy see-through surface left ragged parallel edges | Stripes were gone after removing the cut (13 to 14) | No ground cut. |
| Depth-tested camera-facing cards cut by surfaces crossing their plane | Core alone (16) had no stripes, and the sandbox showed one card with a straight edge | `depthTest: false` on the steam (19). |
| Folds (`foldAmp`) | Turned off (15): not the cause | Left at 0. |
| Two-pass skin (back side, then front side) | Tested and reverted: not the cause | |
| Water transmission | Tested (`water` 0) and reverted: not the cause | |

### Motion and timing

The frame numbers in early comparisons differ from the current sequence. Up to candidate 41, the sprite started 0.12 s before launch. The emulator first played the old opening for 2 s. Candidate 42 starts at the first ripple and removes that extra playback step. Compare the same phase rather than the same numbered frame across this change.

| Attempt | Result |
| --- | --- |
| Static cards and slow core noise | Looked fine paused, but frozen in motion. |
| Streaming cards plus faster core flow plus outline churn (20) | Moving, but the sway was in sync, so the cards lined up into braided, rope-like bands. |
| Random sway and breathing phase per card (21) | Natural churning. |
| Traveling swells and real veil waves from launch (30) | The mist had moved over a nearly static core. Moving the specks with the current and sampling the veil from launch kept the hold alive. Reversing the inward normals corrected the lighting. |
| Denser mist and complete foam cells (37) | The old 160 cards at size 0.32 and steam 0.55 formed featureless white patches. Using 235 cards at 0.33 and 0.78 with depth weighting and stronger shadows improved volume. The bubble walls looked like cracked glass. |
| Broken foam (38) | Partial arcs and grain preserved the highlights without a white web. A seed per card kept the detail attached to the spray. Thinning the inner cards cleared the center first. |
| Projected crests and half resolution (39) | The patterns lined up as the dome flattened. Half resolution softened the finest spray and reduced the PNG from 44 MB to 13 MB. The spray still scattered too far sideways. |
| Suction and recoil (40) | Reducing spray lag to 35 percent and foam from 1 to 0.72 kept the spray closer to the water. The center dipped behind the gate instead of pausing at the plane. The bend was visible from the side and above. Two sets of crests overlapped. |
| Align the rebound (41) | Late projection onto the flat pool removed the doubled highlights. Earlier projection would have hidden the bend. The track stayed visible, but the rebound still looked dark. |
| Combined ignition (42) | A flat white disc after a complete opening looked like a second event. Starting the flare during formation and carrying it forward shortened the sequence from 5.2 to 3.2 s. The deck clipped the traveling flare. |
| Feather the flare and brighten the returning water (43) | Disabling depth testing on all overlay materials removed the cut. The renderer's `unoccluded` flag alone had no effect. The brighter core matched the active pool on the rebound. The initial wash still looked gray-green. |
| Circular attachment and real veil behind the focusing band (44) | The moving mask solved the color mismatch. Removing grooves at the base closed the gaps. A 96 percent opacity target and white contact line raised average upper edge opacity from 32 to 95 percent at frame 20. |
| Wide focusing band and softer contact (45) | Doubling the band width gave the white crest a softer gradient. The stationary line competed with it. Removing that line and retaining the circular fit let the deck show through the mist without opening gaps. |
| Mist ignition and split veil (46) | The same core and billows lift off behind the crest. Matching the projected depth of both covers hides the upper rails. Reusing the active lights as additive layers keeps the bottom translucent through the handover. |
| Dense column (47) | Forcing every pixel to the flat veil's opacity in candidate 46 exposed the track through the thickest mist. Keep the denser billows and ease back to the veil as the column flattens. |
| Denser middle (48) | Reduce the remaining transmission through the center by a fifth. The mist still varies in density as the billows move. |

The emulator initially had separate **Kawoosh** and **Loop** checkboxes. The sandbox also exposed recoil on a slider. The selected design makes the effect part of **Activate**, keeps recoil in the preset, and uses the ordinary playback controls. The reference is the interactive demo, not a recording.

### Ending and transition to the veil

| Attempt | Result | Why |
| --- | --- | --- |
| Burst fades out over an empty ring | Wrong: the sequence must end on the active veil. | |
| Real veil layers faded in under the burst (22–23) | The veil appeared, but as dissipate-and-reveal, not a transformation. The preview also drew the veil at half size. | The preview ignored `halfRes`, now fixed. Structurally wrong anyway. |
| Burst settles into an imitation veil (swirling highlights in the core shader, 24–26) | A real transformation, but the texture changed visibly at the handover. The imitation's highlights were bigger and paler. | An imitation never matches. |
| Steam lingering longer, blue starting later, and the core sampling the baked veil (27–29) | The pattern continues through the handover, but the pool becomes opaque before the track reappears. | The baked veil includes a full cover. |
| Sample only the waves and bring in the real veil over frames 31 to 38 (30 to 39) | The track stays visible. | The active veil supplies its own depth and light. |
| Delay the handover until the dip (40 onward) | The center can travel behind the rim before the flat veil takes over. | The active veil would hide the bend if it appeared earlier. The integrated opening moves this handover to frames 39 to 44. |

The baked texture was tried three ways: sRGB-encoded (27, too light and pale), raw (28, too dark and saturated), and halfway (29, still a shade deeper blue than the real veil).

In the sprite preview, a 400 × 128 px sample across the lower opening averaged 98% opacity at frame 38 in candidate 29. Candidate 39 averaged 56% there, the same as the active veil. This measures the combined burst and cover alpha, excluding additive light. With recoil (41), the same area averaged 54% at the deepest point and 58% at the rebound.

In the combined opening (43), the average daytime brightness across the pool was 124 out of 255 at the rebound and 121 to 122 on the active veil. In the HTML emulator, frames 46 and 47 and the first frame of the next loop matched the active veil pixel for pixel over all three track layouts, by day and at night.

In candidate 44 the emulator's daytime pixels between 82% and 94% of the radius matched the same frames of the active veil exactly on frames 3 to 5. In candidate 45 the wider halo reaches this sample on frame 3. By frame 5 all 49,302 sampled pixels match again. This is a change in the moving light, not the water palette.

The contact check sampled the upper semicircle between 91% and 97.5% of the radius in the overlay alone. On frame 20 the lowest sampled opacity was zero in candidate 43 and 53 percent in candidate 45. The average rose from 32 to 66 percent. These values include the water skin and steam. The former 60 percent target applied only to the mist at the rim.

### Rail visibility at full extension

Changing the track layout while keeping the wave frame fixed isolates the background visible through the moving mist. In the daytime capture, subtract the red channels of the single and double track layouts. Average the absolute differences over three strips, each 300 × 50 px, starting at `(400, 321)`, `(400, 481)`, and `(400, 641)`. Lower numbers mean less visible track.

| Frame 20 | Upper | Middle | Lower |
| --- | ---: | ---: | ---: |
| Wide glow (45) | 11.91 | Not sampled | 2.90 |
| Mist ignition (46) | 0.7 | 9.54 | 18.43 |
| Dense column (47) | 0.6 | 3.2 | 3.0 |
| Denser middle (48) | 0.6 | 2.6 | 3.0 |
| X, earlier WebP preview | 0.63 | 1.84 | 0.61 |
| X, baked game PNG in the emulator | 0.69 | 1.90 | 0.67 |
| Settled veil | 0.57 | 9.44 | 18.43 |

An earlier check compared candidates 47 and 48 independently of the track artwork. In their 398 × 673 px WebP frames the sample was a 150 × 25 px rectangle starting at `(124, 170)`. Transmission is `1 − mean(alpha) / 255`. At frame 20 it fell from 8.388% in candidate 47 to 6.711% in candidate 48. Across frames 9 to 31 the mean reduction was 19.94%. The alpha in frames 0 to 6 and 38 to 47 was identical between the two versions. Recalculate sample positions from the new crop before comparing other versions.

[Browser regression checks](../../tools/html-emulator/tests/browser.mjs) compare the upper strip with the settled veil to within one level. At frames 11, 20, and 32 the middle strip must show at most 42% of the settled contrast and the lower strip at most 65%. At frames 38, 41, and 43 all three strips must match the active veil within one level.

## Earlier ideas, not part of the reference

These are untested options from earlier drafts.

1. **Build-up motion:** further options for the rolling head:
   - spawn steam cards at the front during the burst, so the front rolls
   - push the head's radius out ahead of the length (`headR` overshooting during the burst)
   - add a short ring of spray around the rim at the start
2. **Dark funnel before the burst:** the film shows a dark hole in the pool (4.9 s). It could be drawn as a darkening in the last frames of the opening, or at the start of the kawoosh layer, before the flash.

## Reproduce and compare

### Choose the right view

The repository server from [Install and check](#install-and-check) can serve all four views. The last three require local dependencies or a render. A separate server rooted at `tools/sprites/` on port 8765 also works for the sandbox and sprite preview. Drop the `/tools/sprites` prefix in that case.

| View | Purpose |
| --- | --- |
| [Emulator with the game sheets](http://127.0.0.1:8791/tools/html-emulator/stargate/?activate) | Review the complete activation over the exported gate, with track and lighting controls. This is the reference. |
| [Emulator with a local PNG](http://127.0.0.1:8791/tools/html-emulator/stargate/?kawoosh=local) | Compare a new candidate over the same gate before baking. `?out=` selects gate artwork separately. |
| [Sprite preview at frame 20](http://127.0.0.1:8791/tools/sprites/out/stargate-kawoosh-preview.html?variant=kawoosh&frame=20&zoom=0.5) | Compare day and night at a fixed frame. Remove `frame` for playback. `window.showFrame("kawoosh", f)` draws the requested frame into `panel-0` and `panel-1`. |
| [Sandbox at full extension](http://127.0.0.1:8791/tools/sprites/kawoosh-sandbox.html?preset=vortex&t=1.1&cam=side) | Check the mesh and motion. Other camera names are `front`, `factorio`, and `persp`. Try `t=2.6` and `t=2.933` for the hollow and rebound. The torus can hide the small rebound from exactly side-on. |

The sandbox saves parameters under `localStorage.kawoosh`. Use the **Vortex preset** button or `?preset=vortex` to avoid inheriting an old experiment. **Copy parameters** exports JSON. Browsers cache ES modules. Reload without the cache after a shader edit. Reset the embedded browser's page zoom with Cmd+0 if the preview looks too small. Copying a freshly rendered image to a new name has helped when the read tool failed to open it.

### Render a candidate

Use Node, Chrome, and the packages in `tools/sprites/package.json`. For a fresh installation, run `npm install --no-package-lock` in `tools/sprites/`. The committed lockfile uses an internal registry. The burst uses WebGL. Blender is unnecessary. On a Mac with the Steam build of Factorio, run from the repository root:

```sh
cd tools/sprites
export FACTORIO_DATA="$HOME/Library/Application Support/Steam/steamapps/common/Factorio/factorio.app/Contents/data"
node render.mjs stargate-kawoosh
```

The full render took about 40 to 130 seconds on the development Mac. For a change confined to the burst shader or geometry, `node render.mjs stargate-kawoosh --layer=kawoosh` updates that sheet in an existing render. A change to the camera, `VEIL_ALPHA`, or the loop timing requires a full render. The four veil layers carry the handover metadata. A partial render would leave their old values in place.

From `tools/sprites/`:

1. `./kawoosh-candidate.sh <label> [frame] [norender]` saves a numbered still and a copy of the shared module. It needs ffmpeg. For example, `./kawoosh-candidate.sh wide-glow 3 norender` uses the current output without rendering again. The number is local to the machine. The script reads `line_length` and `halfRes` from the sheet metadata. An earlier fixed eight-column crop returned frame 14 for frame 16 on a seven-column sheet.
2. Compare the selected and local emulator views at normal speed first. Slow playback to inspect the return. Check full frames, a strip of six to nine stages, and consecutive frames during the hold. Compare the side profile with full reference stills if available.
3. Once a candidate is selected, return to the repository root for [rebaking and checking](#rebaking-and-checking). Reload the ordinary emulator to check the game sheets. Include changes to the model, shaders, five game PNGs, `stargate-kawoosh.lua`, `game-data.json`, and visual references together. The local `out/` directory is never packaged.

### Inspect exact frames without a recording

Open [the capture view](http://127.0.0.1:8791/tools/html-emulator/stargate/?capture&activate). It waits for scripted frames instead of playing. `?capture` alone uses a shorter canvas for the active veil GIF. Including `activate` gives the burst its full height. After `window.previewReady` is true, run these calls individually in the browser console:

```js
window.showFrame("activating", 3);  // white band and growing centre
window.showFrame("activating", 7);  // first visible column, no cut across the light
window.showFrame("activating", 16); // first full extension and strike
window.showFrame("activating", 20); // shoulder turning over
window.showFrame("activating", 28); // spray falls behind the returning surface
window.showFrame("activating", 33); // returning foam
window.showFrame("activating", 39); // hollow
window.showFrame("activating", 44); // rebound
window.showFrame("activating", 47); // last activation frame
window.showFrame("activating", 48); // first ordinary active frame
window.showFrame("active", 0);      // same image as the previous call
```

For the local render, append `&kawoosh=local`. At default zoom, the following browser console check measures the mean absolute RGB difference from the same wave frame of the open veil. It turns the lamps off because they change color when the gate opens. The view is a WebGL canvas, so the check copies it into a 2D canvas before reading pixels. Repeat with **None**, **One track**, and **Two tracks**, both by day and at night.

```js
{
  const view = document.getElementById("view");
  const copy = Object.assign(document.createElement("canvas"), { width: view.width, height: view.height });
  const context = copy.getContext("2d");
  const pixels = (state, frame) => {
    window.showFrame(`${state}@unlit`, frame);
    context.drawImage(view, 0, 0);
    return context.getImageData(250, 291, 600, 510).data;
  };
  for (const frame of [45, 46, 47, 48]) {
    const opening = pixels("activating", frame);
    const active = pixels("active", frame % 48);
    let sum = 0;
    for (let i = 0; i < opening.length; i++) {
      if (i % 4 !== 3) sum += Math.abs(opening[i] - active[i]);
    }
    console.log(frame, sum / (600 * 510 * 3));
  }
}
```

With the game sheets on two tracks, Chrome measured 0.14 to 0.15 levels out of 255 at frames 45 to 47, by day and at night. The baked covers have half the resolution of the active covers. Substituting the active covers alone reduced the difference to zero. Moving the light one frame back increased it to over 8 levels. The browser test allows 0.25 levels for these three frames and requires zero at frame 48. The cyan light reaches its steady intensity on tick 180.

An earlier Factorio 2.1.25 graphics probe with full-resolution covers compared the same double track gate one loop apart at 64 px per tile. It held the lamps and light constant. In the 620 × 570 px crop, frames 45 to 47 matched exactly by day. At midnight the mean absolute difference was below 0.014 levels out of 255, with a maximum of two. The change from frame 47 to frame 0 averaged 7.54 by day and 7.24 at midnight, the same as in the active loop to two decimal places. The four baked layers matched the active sprites exactly in premultiplied color and alpha on all three frames.

For a rim measurement, call `showBurst(20)` in the capture view's console. It draws the overlay alone on a transparent canvas, without the opaque ground. Copy the canvas into a 2D canvas as above to read it. Sample the alpha channel at angles 0.5° through 179.5° in 1° steps. Use radii 0.91 to below 0.975 in steps of 0.005. The sample coordinates at default zoom are `floor(550 + 297.6 × r × cos(angle))` and `floor(506 − 249.7 × r × sin(angle))`. Convert the angle to radians first. Divide mean alpha by 255 to compare with the contact measurements above.

## Files

- **`tools/sprites/lib/kawoosh.js`:** the shared kawoosh: `PRESETS` (`vortex` is current, `series` is an alternative), `kawooshState`, `createKawoosh` (returns `update` and `veilMap`), and `kawooshDuration`.
- **`tools/html-emulator/stargate/`:** the activation sequence, with the five game sheets and their resolved layouts in `game-data.json`.
- **`tools/sprites/kawoosh-sandbox.html`:** the live sandbox, with sliders for timing, shape, vortex, surface, material, and steam. It also has presets, cameras, a reference overlay, clay and wireframe modes, bloom, and its own flat pool shader.
- **`tools/sprites/models/stargate-kawoosh.js`:** the sprite model, projected depth, and handover weights.
- **`tools/sprites/kawoosh-candidate.sh`:** the candidate script.
- **`tools/sprites/preview.js`:**
  - a Zoom menu and `?zoom=` option
  - `preview.opacity`: a weight for each building frame
  - `preview.gain`: light above 1 uses additive blending
  - `halfRes` sheets drawn at twice their pixel size
- **`tools/sprites/render.js`:** marks `halfRes` sheets with `halfRes: true` in the JSON.
- **`docs/dev/generated-assets.md`:** the `halfRes` preview handling, effect layers below the floor, and the two causes of stripes in see-through effect layers.

## Factorio integration

- **Timing.** The veil forms for 192 ticks after the 60-tick discharge (`VEIL_FORM_TICKS` in [`scripts/gate_visuals.lua`](../scripts/gate_visuals.lua)): the kawoosh's 48 frames at 4 ticks each. Lamps stay yellow and travelers wait until it ends. `stargate-open.ogg` plays at its start, as in the emulator.
- **Layers.** `bte-stargate-kawoosh-back` draws the back veil below the arch. `bte-stargate-kawoosh` draws the mist and the front veil above it. Shutdown fades the open veil out over 60 ticks.
- **Compositing.** [`tools/sprites/kawoosh-bake.mjs`](../../tools/sprites/kawoosh-bake.mjs) keeps the covers and lights separate. The last frame is held one slot, and `show_veil` places the companions on loop frame 0, so the wave carries on across the switch.
- **Gameplay.** With **Deadly opening burst** on, `scripts/hazards.lua` strikes 64 ticks after ignition (see [architecture.md](architecture.md#the-veil)). For a pixel at `(x, y)` in a baked frame of size `w × h`, its center relative to the gate in tiles is `shift + (0, 6/64) + (x + 0.5 − w/2, y + 0.5 − h/2) / 16`. The gate ends 7 tiles south of center. On frame 16, averaging alpha within 0.125 tiles of each tile center and using 50% as the cutoff gives 6, 6, 6, and 4 covered centers in the next four rows. The fifth row has at most 2% center coverage. The rectangular checks use these widths even as the spray moves. An entity is caught if its collision box reaches into them. The tip reaching partway into a tile does not by itself make the tile lethal.
- **Validation.** The prototype suite checks the sheet and frame sequence. The runtime suite checks that the kawoosh and the veil never draw together, the lamp colors, and the veil light over the 192 ticks.
