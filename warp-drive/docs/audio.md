# Warp Drive: Audio synthesis and playback

Technical reference for the **Beyond the Edge: Warp Drive** procedural sound bank, acoustic layering, and Factorio runtime scheduling. Gameplay mechanics are documented in the [Warp Drive manual](../README.md); entity companions and visual timing are covered in [architecture.md](architecture.md).

## Procedural sound bank

Every sound in `warp-drive/resources/audio/` is deterministically synthesized at `48 kHz` Ogg Vorbis from pure Python (`warp-drive/resources/audio/generate.py`, using standard library math and `ffmpeg` `libvorbis` encoding with no external audio samples):

| Asset group | Duration | Channels | Acoustic role |
| --- | --- | --- | --- |
| `warp-buzz-01.ogg` – `20.ogg` | `0.5 s` each | Mono | Progressive `20`-step capacitor charge hum, inverter buzz, and rising whine (`190 Hz → 760 Hz`). |
| `warp-failed-activation-01.ogg` – `20.ogg` | `1.6 s` each | Mono | Step-matched interrupted-charge spin-down ending in a mechanical relay dropout. |
| `warp-activation.ogg` | `5.0 s` | Stereo | Suction buildup, `0.54 s` dimensional breach vortex, stereo hall bloom, and crossfade into warp ambience. |
| `warp-deactivation.ogg` | `3.2 s` | Stereo | Reversed vortex collapse, normal-space re-entry thump, capacitor spin-down, and relay clunk. |
| `warp-background-01.ogg`, `02.ogg` | `6.0 s` each | Mono | Alternating `12 s` phase-contiguous ship-wide subspace ambience and sonar pings. |
| `warp-field-hum.ogg` | `256` ticks (`~4.27 s`) | Mono | Seamless positional loop emitted by the Warp Drive core itself during subspace flight. |

All sound prototypes register under Factorio's `game-effect` mixer category rather than `ambient` (which maps to the music volume slider and defaults to roughly one-third of effects volume). Midrange harmonics above `150 Hz` carry every cue so charge progression and transitions remain clear on laptop speakers and compact headphones as well as full-range audio setups.

## Synthesis architecture

### Seamless charge steps and matched aborts

Each `0.5 s` charge step (`24,000` samples with `libvorbis` preroll compensation) is built from harmonic oscillators completing exact integer cycle counts across the file, aligned on a shared zero-crossing with a `6 ms` edge taper so consecutive steps join without clicks as capacitor charge climbs. Every `warp-failed-activation-NN.ogg` starts at the exact pitch and harmonic profile of step `NN` before sagging unevenly and dropping out, ensuring an aborted charge sounds like the live machine losing containment rather than cutting to a generic sound effect.

### Dimensional breach and vortex transition

`warp-activation.ogg` was timed to the former `activation` core overlay's `0.54 s` flash. The drive now enters warp straight into the warp overlay, whose first shock ring reaches the building's edge at `0.77 s` (tick `46`), when the ship-wide shockwave starts:

1. **Suction (`0.00 – 0.54 s`):** Continues the step-20 waveform while sweeping the capacitor whine upward by `1.6` octaves alongside rising air intake and reverse-hall pre-verb, dropping to near-silence for a split-second breath immediately before breach.
2. **Dimensional breach (`0.54 s`):** Layers a `90 Hz → 30 Hz` sub-bass displacement thump, a stereo feedback-comb phasing roar (`0.4 ms → 9 ms` delay sweep), resonant howling wind bands, and a `55 Hz` detuned harmonic drone pulsing at the core's `1.875 Hz` cycle inside a Freeverb-style stereo hall.
3. **Ambience handoff:** Sub-`120 Hz` energy tapers back so a `4 ms` look-ahead limiter (`0.64` ceiling, keeping Vorbis reconstruction peaks below `-0.5 dBFS`) preserves midrange punch while fading the final seconds of the `12 s` background composition underneath—landing on the exact phase boundary where `warp-background-01.ogg` begins.

### Positional core hum

`warp-field-hum.ogg` sustains the `55 Hz` harmonic drone alongside band-passed plasma breath and subtle electrical sparks across `256` game ticks—exactly four `64`-tick building animation cycles (`204,800` samples without preroll). Filtered noise is rendered across two consecutive loop passes, retaining the second pass so filter startup transients never cause a loop seam.

## Runtime playback and save-safe scheduling

Factorio's Lua API provides no handle to stop or pitch-shift a playing `play_sound` instance. `scripts/warp.lua` therefore composes ship-wide audio (`LuaSurface.play_sound` without a position so platform panning never attenuates ship-wide transitions) from short one-shot files governed by serialized tick deadlines on each drive record (`charge_sound_next_tick`, `charge_sound_step`, `warp_sound_next_tick`, and `warp_background_sound_index`):

- **Charging:** Schedules the current progress step (`1 – 20`) every `30` ticks (`0.5 s`). Aborting after the first step has played triggers the matching `warp-failed-activation-NN` one-shot and `300`-tick lockout; aborting before any sound plays stays silent without lockout.
- **Active warp:** Plays `warp-activation` on entry, schedules alternating `warp-background-01` / `02` segments every `360` ticks (`6.0 s`) after the `300`-tick (`5.0 s`) activation finishes, and spawns the hidden `bte-warp-drive-field-hum` companion (`working_sound` fades in and attenuates naturally with camera distance and zoom).
- **Disengaging:** Stops scheduling future background segments, destroys `bte-warp-drive-field-hum`, and plays `warp-deactivation`.

## Regenerating audio assets

Regenerate the full bank (~20 s) or individual cues from the repository root (requires Python 3.9+ and `ffmpeg` with `libvorbis`):

```sh
python3 warp-drive/resources/audio/generate.py
python3 warp-drive/resources/audio/generate.py --only warp-activation warp-deactivation
```

Changing `ACTIVATION_DURATION` in `generate.py` requires matching `WARP_ACTIVATION_SOUND_TICKS` in `warp-drive/scripts/warp.lua`, and `ACTIVATION_BREACH` (`0.54 s`) should stay close to the warp shock ring's arrival (`SHOCK_ARRIVE` in `tools/sprites/models/warp-drive.js`) and the first ship-wide ring in `scripts/shockwaves.lua`.
