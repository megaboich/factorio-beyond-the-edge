#!/usr/bin/env python3
"""Generate the Stargate sound bank and encode it as Ogg Vorbis.

Seeded noise, oscillators, and the CC0 water recordings in tools/audio/stargate produce identical
files on each run. Needs ffmpeg with libvorbis. Helpers are duplicated from warp-drive's generator
on purpose: the mods share no code. The sounds combine patterns measured in the film's gate sounds
(see the elements below) with Warp Drive's hall, drone, and wind.

  stargate-open     an ignition blast, then the column rushing out, pulling back and echoing away
  stargate-close    a low rush, a rising sweep cut short as the veil disappears, and a muffled tail
  stargate-wagon-1 to -6  the whoosh of a carriage crossing the veil at speed
  stargate-traveller-1 to -6  the softer whoosh of a person, vehicle, or creature
  stargate-train-body     the first stretch of bubbling under the passing carriages
  stargate-hum      the gate's seamless loop from charging to shutdown: a gigawatt drone and the gap's wind

The six character splashes, vehicle splash, and train loop are finished recordings. See
docs/dev/generated-assets.md for their sources.
"""

from __future__ import annotations

import argparse
import math
import random
import shutil
import struct
import subprocess
import tempfile
import wave
from collections.abc import Callable, Sequence
from pathlib import Path

SAMPLE_RATE = 48_000
VORBIS_QUALITY = 5
PEAK = 0.8

OUTPUT_DIRECTORY = Path(__file__).resolve().parent
WATER_SOURCES = OUTPUT_DIRECTORY.parents[2] / "tools/audio/stargate"


def clamp(value: float, minimum: float = 0.0, maximum: float = 1.0) -> float:
    return max(minimum, min(maximum, value))


def smoothstep(value: float) -> float:
    value = clamp(value)
    return value * value * (3.0 - 2.0 * value)


def samples_for(seconds: float) -> int:
    return round(seconds * SAMPLE_RATE)


def noise(count: int, seed: int) -> list[float]:
    generator = random.Random(seed)
    return [generator.uniform(-1.0, 1.0) for _ in range(count)]


def svf(samples: Sequence[float], cutoff: float | Sequence[float], q: float = 0.707, mode: str = "low") -> list[float]:
    """State-variable filter; `cutoff` may vary per sample. Band output has unity peak gain."""
    k = 1.0 / q
    varying = not isinstance(cutoff, (int, float))

    def coefficients(frequency: float) -> tuple[float, float, float]:
        g = math.tan(math.pi * clamp(frequency, 10.0, 0.45 * SAMPLE_RATE) / SAMPLE_RATE)
        a1 = 1.0 / (1.0 + g * (g + k))
        return a1, g * a1, g * g * a1

    a1, a2, a3 = coefficients(cutoff[0] if varying else cutoff)
    ic1 = ic2 = 0.0
    output: list[float] = []
    for index, x in enumerate(samples):
        if varying:
            a1, a2, a3 = coefficients(cutoff[index])
        v3 = x - ic2
        v1 = a1 * ic1 + a2 * v3
        v2 = ic2 + a2 * ic1 + a3 * v3
        ic1 = 2.0 * v1 - ic1
        ic2 = 2.0 * v2 - ic2
        output.append(v2 if mode == "low" else k * v1 if mode == "band" else x - k * v1 - v2)
    return output


def normalize(samples: Sequence[float], peak: float = PEAK) -> list[float]:
    measured = max(abs(sample) for sample in samples) or 1.0
    return [sample * peak / measured for sample in samples]


def fade_edges(samples: list[float], fade_in: float = 0.004, fade_out: float = 0.08) -> list[float]:
    count = len(samples)
    rise, fall = samples_for(fade_in), samples_for(fade_out)
    return [s * smoothstep(i / rise) * smoothstep((count - 1 - i) / fall) for i, s in enumerate(samples)]


# Elements: the separate patterns heard in the film's gate sounds, each rendered alone so they can be judged
# and then mixed into every sound the same way. Measured from the film's open and close (3.4 s each):
#   rumble   a sub-bass roar centred near 68 Hz under the whole sound, pulsing irregularly 2-4 times a second
#   chord    a harmonic stack on a ~163 Hz fundamental (partials near 650-2000 Hz), with close detuned pairs
#            that beat; it glides up about a fifth in its first 0.2 s, holds, and stops dead (open, 0.1-1.0 s)
#   kawoosh  a band of noise sweeping down from ~4 kHz to ~500 Hz and straight back up: the splash (open, 1.0-1.6 s)
#   wash     broadband noise up to ~5 kHz that wobbles and decays slowly: the veil settling (open, 1.6-3.4 s)
#   ripple   a low tone wandering between 150 and 250 Hz: the puddle's surface (open, 1.8-2.6 s)
#   whine    a thin steady tone near 1.2 kHz with slight vibrato (close, throughout, clearest at 2.1-2.7 s)
#   thump    a low swell at 100-150 Hz, the veil falling in on itself (close, 1.75 s)
#   cut      not a sound but an envelope: the close stops dead at 2.8 s, leaving only a faint room tail
ELEMENT_DURATION = 3.0


def element_rumble(count: int = samples_for(ELEMENT_DURATION), seed: int = 0xE001) -> list[float]:
    generator = random.Random(seed)
    low = svf(svf(noise(count, seed), 90), 90)
    pulses = [(generator.uniform(1.4, 4.2), generator.uniform(0, math.tau)) for _ in range(3)]
    output = []
    for index in range(count):
        time = index / SAMPLE_RATE
        pulse = 0.55 + 0.45 * sum(math.sin(math.tau * rate * time + phase) for rate, phase in pulses) / len(pulses)
        tone = math.sin(math.tau * 68 * time + 0.6 * math.sin(math.tau * 0.7 * time))
        output.append(pulse * (3.0 * low[index] + 0.25 * tone))
    return normalize(output)


def element_chord(count: int = samples_for(ELEMENT_DURATION), seed: int = 0xE002, glide: float = 0.2) -> list[float]:
    generator = random.Random(seed)
    partials = []
    for harmonic in range(4, 13):
        for detune in (0.0, generator.uniform(2.0, 6.0)):
            partials.append((harmonic, detune, generator.uniform(0, math.tau), generator.uniform(0.4, 1.0) / harmonic ** 0.5))
    phases = [phase for _, _, phase, _ in partials]
    output = []
    for index in range(count):
        time = index / SAMPLE_RATE
        fundamental = 163 * (2 / 3 + (1 / 3) * smoothstep(time / glide))
        value = 0.0
        for number, (harmonic, detune, _, gain) in enumerate(partials):
            phases[number] += math.tau * (fundamental * harmonic + detune) / SAMPLE_RATE
            value += gain * math.sin(phases[number])
        output.append(value)
    return normalize(output)


def element_kawoosh(count: int = samples_for(ELEMENT_DURATION), seed: int = 0xE003, down: float = 0.25, up: float = 0.3) -> list[float]:
    def cutoff(time: float) -> float:
        if time < down:
            return 4000 * (500 / 4000) ** smoothstep(time / down)
        return 500 * (4000 / 500) ** smoothstep((time - down) / up)

    band = svf(noise(count, seed), [cutoff(i / SAMPLE_RATE) for i in range(count)], q=2.5, mode="band")
    body = svf(noise(count, seed + 1), 700)
    output = []
    for index in range(count):
        time = index / SAMPLE_RATE
        envelope = smoothstep(time / 0.03) * (1.0 if time < down + up else math.exp(-(time - down - up) / 0.25))
        output.append(envelope * (band[index] + 0.6 * body[index] * math.exp(-time / 0.35)))
    return normalize(output)


def element_wash(count: int = samples_for(ELEMENT_DURATION), seed: int = 0xE004, decay: float = 1.4) -> list[float]:
    generator = random.Random(seed)
    wobbles = [(generator.uniform(3.0, 9.0), generator.uniform(0, math.tau)) for _ in range(2)]
    cutoffs = [2500 + 1500 * math.sin(math.tau * 0.8 * i / SAMPLE_RATE) for i in range(count)]
    hiss = svf(svf(noise(count, seed), cutoffs), 250, mode="high")
    output = []
    for index in range(count):
        time = index / SAMPLE_RATE
        wobble = 0.7 + 0.3 * sum(math.sin(math.tau * rate * time + phase) for rate, phase in wobbles) / 2
        output.append(hiss[index] * wobble * smoothstep(time / 0.08) * math.exp(-time / decay))
    return normalize(output)


def element_ripple(count: int = samples_for(ELEMENT_DURATION), seed: int = 0xE005) -> list[float]:
    generator = random.Random(seed)
    drifts = [(generator.uniform(0.6, 2.5), generator.uniform(0, math.tau)) for _ in range(3)]
    phase = 0.0
    output = []
    for index in range(count):
        time = index / SAMPLE_RATE
        frequency = 200 + 50 * sum(math.sin(math.tau * rate * time + offset) for rate, offset in drifts) / 3
        phase += math.tau * frequency / SAMPLE_RATE
        output.append((math.sin(phase) + 0.3 * math.sin(2 * phase)) * smoothstep(time / 0.2))
    return normalize(output)


def element_whine(count: int = samples_for(ELEMENT_DURATION)) -> list[float]:
    phase = 0.0
    output = []
    for index in range(count):
        time = index / SAMPLE_RATE
        phase += math.tau * (1210 + 12 * math.sin(math.tau * 5.5 * time)) / SAMPLE_RATE
        output.append(math.sin(phase) * smoothstep(time / 0.3))
    return normalize(output)


def element_thump(count: int = samples_for(ELEMENT_DURATION), at: float = 0.2) -> list[float]:
    phase = 0.0
    output = []
    for index in range(count):
        elapsed = index / SAMPLE_RATE - at
        frequency = 150 - 50 * smoothstep(elapsed / 0.3)
        phase += math.tau * frequency / SAMPLE_RATE
        envelope = 0.0 if elapsed < -0.08 else smoothstep((elapsed + 0.08) / 0.08) * math.exp(-max(0.0, elapsed) / 0.18)
        output.append(envelope * math.sin(phase))
    return normalize(output)


def elements() -> dict[str, Callable[[], Sequence[float]]]:
    return {
        "rumble": element_rumble,
        "chord": element_chord,
        "kawoosh": element_kawoosh,
        "wash": element_wash,
        "ripple": element_ripple,
        "whine": element_whine,
        "thump": element_thump,
    }


# Building blocks borrowed from Warp Drive's generator (mono here; the mods share no code), so the
# gate and the drive sound like the same family of machines.


def silence(seconds: float) -> list[float]:
    return [0.0] * samples_for(seconds)


def place(target: list[float], source: Sequence[float], at: float, gain: float = 1.0) -> None:
    offset = samples_for(at)
    for index, sample in enumerate(source):
        if 0 <= offset + index < len(target):
            target[offset + index] += gain * sample


def crossing_spray(seconds: float, seed: int, top: float, fall: float, attack: float = 0.02) -> list[float]:
    """The rush at contact: a noise band sweeping down to 540 Hz over a dull burst."""
    count = samples_for(seconds)

    def cutoff(time: float) -> float:
        return top * (540 / top) ** smoothstep(time / fall) if time < fall else 540

    band = svf(noise(count, seed), [cutoff(i / SAMPLE_RATE) for i in range(count)], q=2.5, mode="band")
    dull = svf(noise(count, seed + 1), 700)
    output = []
    for index in range(count):
        time = index / SAMPLE_RATE
        shape = smoothstep(time / attack) * math.exp(-max(0.0, time - fall) / 0.075)
        output.append(shape * (band[index] + 0.8 * dull[index] * math.exp(-time / 0.35)))
    return output


HUM_FUNDAMENTAL = 50.0
HUM_THROB = 1.5


def hum_bloom(seconds: float, attack: float, decay: float = 1e9) -> list[float]:
    """The powered gate's drone: harmonics of HUM_FUNDAMENTAL beating against slightly sharp twins,
    breathing at HUM_THROB."""
    phases = [0.0] * 20
    output = []
    count = samples_for(seconds)
    for index in range(count):
        time = index / SAMPLE_RATE
        value = 0.0
        for twin, detune in enumerate((0.0, 0.35)):
            partial = 0.0
            for harmonic in range(1, 11):
                slot = twin * 10 + harmonic - 1
                # Rounded to quarter hertz so every partial completes whole cycles in the hum loop.
                frequency = round(4 * (harmonic * HUM_FUNDAMENTAL + detune * harmonic ** 0.5)) / 4
                phases[slot] += math.tau * frequency / SAMPLE_RATE
                partial += math.sin(phases[slot]) / harmonic ** 0.85
            value += math.tanh(0.7 * partial)
        throb = 0.75 + 0.25 * math.cos(math.tau * HUM_THROB * time)
        output.append(0.5 * value * throb * smoothstep(time / attack) * math.exp(-time / decay))
    return output


# Freeverb tunings at 44.1 kHz, scaled to the output rate.
COMB_TUNING = (1116, 1188, 1277, 1356, 1422, 1491, 1557, 1617)
ALLPASS_TUNING = (556, 441, 341, 225)


def hall(source: Sequence[float], tail: float = 1.0, room: float = 0.86, damp: float = 0.3) -> list[float]:
    """Freeverb-style hall (one channel of Warp Drive's): the big room the gate's sounds ring in."""
    scale = SAMPLE_RATE / 44_100
    padded = list(source) + silence(tail)
    mixed = [0.0] * len(padded)
    for tuning in COMB_TUNING:
        buffer = [0.0] * round(tuning * scale)
        position = 0
        store = 0.0
        for index, x in enumerate(padded):
            output = buffer[position]
            store = output * (1.0 - damp) + store * damp
            buffer[position] = 0.015 * x + store * room
            mixed[index] += output
            position = (position + 1) % len(buffer)
    for tuning in ALLPASS_TUNING:
        buffer = [0.0] * round(tuning * scale)
        position = 0
        for index, x in enumerate(mixed):
            delayed = buffer[position]
            buffer[position] = x + 0.5 * delayed
            mixed[index] = delayed - x
            position = (position + 1) % len(buffer)
    return mixed


def master(samples: Sequence[float], seconds: float, peak: float = PEAK, drive: float = 1.6) -> list[float]:
    """Cut to length, soft-saturate so impacts are dense rather than peaky, and level."""
    cut = list(samples[:samples_for(seconds)]) + silence(max(0.0, seconds - len(samples) / SAMPLE_RATE))
    return fade_edges(normalize([math.tanh(drive * x) for x in normalize(cut, 1.0)], peak))


# The hum loops from charging to shutdown; every component completes whole cycles in it, so it repeats
# without a seam. 4 s holds 200 cycles of 50 Hz and 6 of the 1.5 Hz throb.
HUM_DURATION = 4.0


# Each rush keyframe gives the time in ms and the RMS level in dB below full scale per band.
# See docs/kawoosh.md for how the two references fit the opening and closing animations.
RUSH_BANDS = (56, 96, 150, 215, 310, 440, 625, 880, 1250, 1800, 2600, 3850, 5800, 8500, 12600)
OPEN_RUSH = (
    # Ignition: the crack sweeps down from the spray to the body of the blast in only 170 ms.
    (   0, 38, 41, 38, 38, 42, 43, 41, 43, 44, 42, 38, 38, 39, 45, 59),
    (  18, 33, 41, 30, 34, 42, 43, 41, 43, 44, 42, 38, 37, 39, 45, 59),
    (  38, 30, 47, 32, 34, 40, 43, 42, 39, 41, 38, 35, 37, 41, 50, 65),
    (  59, 31, 40, 37, 38, 36, 42, 44, 43, 40, 35, 34, 41, 48, 55, 63),
    (  76, 36, 38, 38, 41, 40, 41, 46, 39, 37, 34, 36, 46, 51, 56, 65),
    (  95, 34, 36, 37, 43, 38, 38, 38, 33, 28, 33, 39, 45, 50, 58, 64),
    ( 110, 33, 39, 35, 38, 37, 33, 30, 29, 30, 34, 41, 48, 52, 58, 64),
    ( 127, 35, 45, 37, 35, 36, 32, 33, 30, 33, 42, 46, 49, 54, 61, 66),
    ( 142, 36, 42, 44, 36, 31, 31, 37, 36, 37, 45, 48, 48, 55, 62, 69),
    ( 168, 34, 43, 40, 34, 38, 34, 42, 37, 44, 45, 46, 47, 53, 61, 71),
    ( 205, 31, 35, 34, 33, 40, 36, 40, 38, 41, 43, 44, 45, 50, 59, 69),
    ( 295, 30, 34, 37, 37, 44, 36, 42, 40, 44, 45, 44, 49, 54, 60, 68),
    ( 355, 35, 40, 36, 39, 39, 44, 42, 43, 44, 47, 48, 51, 57, 61, 67),
    # Frame 6: the column launches. The first rush opens out into a broad, bright spray.
    ( 400, 34, 34, 34, 35, 39, 36, 40, 42, 42, 46, 46, 49, 52, 57, 60),
    ( 435, 40, 35, 30, 34, 36, 30, 37, 40, 40, 42, 44, 47, 48, 50, 55),
    ( 465, 42, 31, 27, 36, 37, 33, 35, 38, 39, 43, 40, 41, 43, 45, 50),
    ( 505, 43, 28, 29, 36, 34, 38, 38, 36, 39, 41, 37, 35, 38, 42, 47),
    # Put the weight of the descending note into the 310 Hz noise band, then the 150 Hz band.
    ( 550, 37, 32, 34, 33, 30, 32, 32, 34, 38, 39, 38, 37, 40, 40, 45),
    ( 600, 33, 32, 33, 36, 26, 31, 32, 34, 36, 41, 42, 41, 42, 42, 47),
    ( 660, 30, 31, 31, 36, 27, 30, 35, 34, 39, 40, 41, 41, 42, 42, 46),
    ( 780, 35, 35, 34, 37, 26, 34, 34, 34, 40, 44, 43, 42, 41, 44, 51),
    ( 830, 35, 37, 36, 34, 27, 39, 34, 36, 40, 46, 43, 43, 42, 47, 53),
    ( 930, 39, 39, 34, 37, 39, 38, 40, 38, 43, 45, 43, 42, 45, 51, 57),
    # Hold: the churning low mids take over from the spray.
    (1050, 44, 33, 32, 31, 33, 36, 40, 39, 40, 45, 44, 44, 49, 51, 54),
    (1120, 47, 32, 27, 28, 37, 35, 44, 38, 43, 45, 45, 47, 49, 51, 53),
    (1190, 41, 36, 25, 33, 34, 33, 44, 38, 45, 43, 46, 47, 50, 49, 52),
    (1300, 43, 29, 26, 30, 31, 34, 42, 38, 40, 42, 46, 47, 49, 50, 53),
    (1370, 42, 32, 24, 30, 32, 38, 40, 39, 42, 46, 48, 49, 51, 54, 57),
    (1435, 39, 34, 26, 31, 35, 37, 43, 40, 43, 46, 50, 50, 53, 54, 60),
    # Pull-back: a lull as the tip turns, then a second swell into the ring.
    (1500, 36, 37, 34, 38, 43, 44, 44, 43, 48, 51, 52, 54, 55, 56, 61),
    (1605, 43, 34, 33, 40, 53, 45, 42, 44, 46, 45, 50, 50, 51, 43, 59),
    (1640, 39, 34, 37, 35, 51, 46, 45, 41, 44, 41, 48, 47, 49, 46, 59),
    (1690, 37, 42, 40, 36, 48, 46, 44, 46, 48, 49, 50, 52, 53, 56, 61),
    (1780, 36, 38, 30, 43, 38, 37, 34, 30, 43, 44, 44, 47, 49, 54, 61),
    (1835, 37, 32, 31, 39, 44, 38, 37, 35, 39, 45, 43, 46, 51, 55, 60),
    (2050, 43, 35, 30, 37, 34, 37, 36, 34, 37, 44, 46, 47, 48, 50, 54),
    (2110, 34, 37, 35, 32, 32, 35, 37, 34, 37, 47, 46, 47, 49, 51, 54),
    (2240, 31, 37, 34, 30, 34, 35, 39, 35, 41, 42, 47, 47, 48, 51, 53),
    (2360, 35, 27, 29, 29, 27, 37, 33, 33, 37, 41, 40, 42, 46, 46, 49),
    (2405, 34, 32, 32, 32, 31, 34, 30, 33, 36, 38, 41, 42, 44, 45, 49),
    (2440, 35, 32, 32, 34, 27, 36, 35, 34, 36, 38, 40, 43, 44, 45, 48),
    (2475, 33, 35, 36, 37, 30, 38, 35, 35, 37, 41, 43, 47, 48, 49, 50),
    # Recoil: the top disappears in 40 ms. Leave room for the hollow answer on frame 39.
    (2500, 32, 37, 37, 38, 36, 38, 39, 38, 42, 42, 45, 49, 52, 53, 53),
    (2520, 31, 39, 37, 39, 38, 45, 42, 45, 48, 49, 51, 54, 60, 60, 61),
    (2540, 31, 41, 35, 40, 42, 51, 48, 51, 54, 55, 57, 60, 62, 67, 70),
    (2570, 35, 43, 33, 39, 46, 52, 43, 46, 48, 53, 56, 59, 60, 67, 71),
    (2615, 32, 42, 35, 44, 45, 41, 42, 46, 51, 53, 58, 59, 62, 70, 73),
    (2730, 35, 40, 38, 39, 47, 46, 43, 45, 51, 54, 57, 59, 64, 66, 68),
    (2780, 37, 41, 37, 39, 44, 46, 43, 44, 51, 54, 57, 59, 63, 66, 72),
    (2860, 36, 42, 45, 38, 43, 48, 44, 45, 54, 54, 58, 59, 63, 68, 74),
    (2930, 36, 46, 42, 41, 44, 50, 43, 46, 53, 55, 57, 59, 64, 68, 74),
    (3000, 43, 46, 39, 40, 42, 48, 44, 44, 54, 55, 57, 59, 64, 67, 76),
    (3080, 41, 42, 45, 40, 41, 48, 46, 44, 59, 55, 58, 60, 66, 70, 79),
    # The veil settles at 3200 ms. The echo carries over the steady hum.
    (3200, 41, 47, 40, 48, 41, 47, 45, 45, 60, 55, 62, 62, 67, 71, 77),
    (3300, 41, 48, 43, 44, 45, 50, 43, 47, 60, 57, 61, 60, 65, 67, 74),
    (3450, 45, 53, 44, 44, 44, 50, 47, 47, 60, 58, 59, 61, 65, 67, 72),
    (3750, 47, 55, 47, 50, 49, 55, 52, 52, 63, 62, 64, 63, 68, 70, 76),
    (3960, 54, 61, 53, 54, 58, 60, 58, 57, 68, 67, 70, 70, 75, 78, 83),
    (4100, 90, 90, 90, 90, 90, 90, 90, 90, 90, 90, 90, 90, 90, 90, 90),
)
OPEN_DURATION = OPEN_RUSH[-1][0] / 1000

# Closing takes 60 ticks (scripts/gate.lua). Shorten the low lead-in, but keep the last 280 ms
# of the reference sweep in real time. All the movement is in noise, with no pitched hum layer.
CLOSE_RUSH = (
    # The veil starts to fade. A short breath of spray over the low pressure swell.
    (   0, 33, 36, 37, 38, 48, 46, 45, 40, 40, 46, 46, 44, 47, 52, 62),
    (  40, 26, 28, 29, 34, 41, 40, 41, 34, 33, 43, 39, 36, 38, 44, 53),
    (  85, 25, 28, 23, 29, 36, 37, 37, 39, 32, 37, 37, 34, 34, 40, 50),
    ( 125, 23, 27, 29, 36, 32, 39, 32, 34, 34, 33, 33, 33, 36, 43, 53),
    ( 155, 24, 30, 28, 39, 35, 36, 32, 36, 34, 38, 37, 36, 41, 45, 55),
    # The rush fills out, then darkens as the strongest bands fall below 350 Hz.
    ( 185, 21, 30, 28, 33, 31, 32, 33, 31, 30, 37, 38, 37, 41, 43, 52),
    ( 220, 25, 26, 29, 29, 30, 28, 32, 31, 28, 35, 34, 37, 39, 42, 49),
    ( 260, 29, 25, 28, 31, 28, 27, 29, 30, 28, 33, 31, 34, 36, 41, 45),
    ( 310, 28, 25, 23, 31, 24, 28, 26, 26, 27, 30, 32, 33, 34, 37, 42),
    ( 350, 26, 25, 23, 28, 22, 25, 25, 27, 23, 30, 31, 32, 34, 37, 42),
    ( 395, 24, 25, 28, 23, 22, 23, 26, 27, 22, 29, 30, 30, 33, 37, 42),
    ( 430, 25, 25, 25, 23, 20, 24, 26, 25, 23, 26, 31, 32, 35, 33, 39),
    ( 470, 25, 24, 19, 22, 20, 23, 27, 24, 26, 27, 31, 34, 36, 38, 45),
    ( 510, 21, 19, 19, 20, 22, 24, 28, 26, 26, 28, 33, 36, 37, 42, 51),
    ( 550, 20, 22, 21, 19, 22, 20, 29, 24, 27, 30, 34, 35, 37, 41, 50),
    ( 585, 17, 20, 19, 22, 21, 21, 27, 24, 31, 32, 35, 34, 36, 40, 48),
    ( 630, 17, 17, 17, 19, 21, 25, 24, 24, 30, 34, 37, 36, 38, 42, 47),
    ( 660, 21, 15, 18, 19, 19, 25, 23, 22, 30, 34, 35, 37, 39, 43, 47),
    ( 680, 19, 15, 18, 23, 18, 26, 21, 22, 29, 30, 32, 36, 38, 43, 48),
    ( 705, 20, 20, 20, 24, 17, 24, 21, 23, 26, 32, 34, 37, 37, 44, 47),
    # The bass drops away. The spray sweeps up through 1.25, 2.6, and 5.8 kHz in quick succession.
    ( 725, 20, 21, 23, 23, 21, 25, 21, 24, 23, 30, 35, 36, 39, 43, 47),
    ( 745, 22, 24, 24, 25, 24, 26, 18, 20, 21, 27, 34, 36, 39, 42, 48),
    ( 765, 26, 22, 25, 31, 27, 27, 21, 22, 19, 23, 31, 34, 39, 43, 49),
    ( 785, 29, 20, 24, 33, 29, 24, 28, 24, 22, 24, 28, 32, 38, 44, 48),
    ( 810, 29, 20, 18, 31, 31, 28, 27, 27, 27, 24, 25, 31, 37, 41, 47),
    ( 835, 31, 22, 17, 31, 31, 28, 28, 25, 26, 26, 23, 28, 33, 38, 46),
    ( 855, 34, 24, 17, 30, 27, 28, 26, 24, 27, 26, 22, 26, 28, 36, 45),
    ( 875, 31, 27, 21, 27, 25, 23, 27, 21, 26, 25, 24, 25, 25, 32, 42),
    ( 900, 28, 24, 22, 25, 25, 24, 24, 21, 24, 26, 25, 24, 25, 30, 40),
    ( 925, 24, 22, 25, 28, 24, 26, 24, 21, 22, 28, 27, 27, 28, 31, 39),
    ( 945, 22, 23, 28, 27, 27, 28, 29, 23, 20, 25, 28, 28, 28, 31, 38),
    ( 960, 24, 22, 26, 27, 32, 29, 32, 23, 22, 25, 29, 27, 27, 30, 39),
    ( 980, 30, 21, 25, 30, 33, 28, 33, 28, 25, 25, 29, 25, 27, 33, 42),
    # The top cuts out first. The last trace of the middle disappears with the veil.
    ( 990, 33, 25, 27, 32, 33, 33, 31, 30, 23, 23, 28, 28, 33, 39, 49),
    ( 995, 40, 37, 36, 36, 32, 29, 29, 34, 25, 29, 36, 42, 47, 53, 60),
    (1000, 90, 90, 90, 90, 90, 90, 90, 90, 90, 90, 90, 90, 90, 90, 90),
)


def rush(keyframes: Sequence[tuple[int, ...]], seed: int) -> list[float]:
    """Shape independent bands of continuous noise so the water keeps moving between keyframes."""
    if any(len(row) != len(RUSH_BANDS) + 1 for row in keyframes):
        raise ValueError("Each rush keyframe needs a time and one level per band")
    times, *levels = zip(*keyframes)
    offsets = [samples_for(ms / 1000) for ms in times]
    output = [0.0] * offsets[-1]
    for number, (centre, curve) in enumerate(zip(RUSH_BANDS, levels)):
        # Two passes narrow each band. Run the second backwards to cancel the filter delay.
        band = svf(noise(len(output), seed + number), centre, q=2.5, mode="band")
        band = svf(band[::-1], centre, q=2.5, mode="band")[::-1]
        rms = math.sqrt(sum(x * x for x in band) / len(band))
        gains = [10 ** (-level / 20) / rms for level in curve]
        for start, end, gain, target in zip(offsets, offsets[1:], gains, gains[1:]):
            step = (target - gain) / (end - start)
            for i in range(start, end):
                output[i] += band[i] * (gain + (i - start) * step)
    return output


def opening_resonances() -> list[float]:
    """Follow the narrow peaks that move through the rush. Each point is (ms, Hz, dB below full
    scale RMS). Interpolate the pitch, not the waveform, so the sweeps can follow the animation."""
    output = silence(OPEN_DURATION)

    def glide(*points: tuple[int, int, int]) -> None:
        phase = 0.0
        for (start, low, a), (end, high, b) in zip(points, points[1:]):
            first = samples_for(start / 1000)
            length = samples_for((end - start) / 1000)
            gain, target = math.sqrt(2) * 10 ** (-a / 20), math.sqrt(2) * 10 ** (-b / 20)
            for i in range(length):
                t = i / length
                phase += math.tau * (low + (high - low) * t) / SAMPLE_RATE
                output[first + i] += (gain + (target - gain) * smoothstep(t)) * math.sin(phase)

    # The blast has a low, almost stationary pressure note under a rapidly falling crack.
    glide((0, 72, 90), (44, 63, 25), (90, 66, 29), (160, 65, 28), (213, 67, 29), (330, 62, 90))
    glide((76, 622, 90), (120, 591, 32), (157, 580, 43), (187, 552, 90))
    glide((122, 427, 90), (142, 363, 35), (179, 295, 39), (212, 219, 90))

    # The sustained glides near 330 and 160 Hz can sound like a voice. Cut the pitched midrange
    # by 12 dB before the hall and carry the motion in the broader noise bands.
    def undertone(*points: tuple[int, int, int]) -> None:
        glide(*((ms, hz, db + 12) for ms, hz, db in points))

    # Expansion. The high spray recedes while the centre of the roar falls by an octave.
    undertone((440, 672, 90), (538, 647, 36), (659, 651, 38), (775, 610, 90))
    undertone((510, 355, 90), (605, 335, 30), (655, 324, 35), (743, 328, 26), (813, 314, 90))
    undertone((627, 302, 90), (778, 275, 28), (853, 238, 38), (897, 226, 90))
    undertone((958, 135, 90), (1140, 160, 27), (1220, 170, 29), (1290, 164, 26), (1380, 146, 32), (1460, 137, 90))
    undertone((1250, 247, 90), (1368, 240, 28), (1420, 230, 32), (1510, 214, 90))

    # Pull-back. Two short rising whistles, then the column folds into the ring.
    undertone((1690, 628, 90), (1780, 708, 34), (1850, 725, 90))
    undertone((1720, 838, 90), (1784, 885, 31), (1810, 889, 37), (1860, 932, 90))
    glide((2010, 59, 90), (2100, 51, 34), (2200, 51, 29), (2255, 47, 32), (2320, 50, 90))
    undertone((2080, 294, 90), (2180, 324, 34), (2250, 333, 30), (2335, 307, 90))
    undertone((2310, 256, 90), (2360, 218, 31), (2410, 227, 90))
    undertone((2340, 560, 90), (2390, 571, 35), (2420, 647, 37), (2485, 651, 90))
    undertone((2370, 302, 90), (2460, 278, 31), (2500, 283, 90))

    # Recoil. A hollow descending pair answers first, then a higher, softer cluster over the rebound.
    glide((2520, 409, 90), (2610, 382, 38), (2690, 362, 90))
    glide((2540, 486, 90), (2615, 498, 39), (2650, 493, 42), (2720, 478, 90))
    glide((2550, 473, 90), (2607, 452, 42), (2670, 425, 90))
    glide((2670, 144, 90), (2760, 152, 36), (2810, 160, 43), (2930, 163, 34), (3060, 149, 90))
    glide((2700, 697, 90), (2790, 668, 47), (2840, 677, 52), (2920, 633, 45), (2980, 620, 90))
    glide((2920, 614, 90), (3010, 632, 46), (3080, 686, 48), (3150, 736, 90))
    glide((2950, 567, 90), (3070, 596, 46), (3140, 586, 90))
    glide((3090, 237, 90), (3190, 267, 41), (3310, 260, 90))
    glide((3350, 198, 90), (3460, 219, 43), (3570, 241, 90))
    return output


def generate_open() -> list[float]:
    """Keep the reflections of the pitched ripples audible after the bright spray falls away."""
    output = rush(OPEN_RUSH, 0x0900)
    ripples = opening_resonances()
    place(output, ripples, 0.0)
    place(output, hall(ripples, tail=0.0, room=0.87, damp=0.34), 0.0, 0.68)
    output = master(output, OPEN_DURATION, drive=1.0)

    # Both phases gain 1.5x RMS after soft limiting. The denser rush needs a little more gain.
    # Keep the blast's sharp attack and ease back to unity for the dip at launch and the echo.
    launch, recoil, edge = samples_for(0.4), samples_for(2.5), samples_for(0.035)
    knee = 0.65
    headroom = PEAK - knee
    for i in range(recoil):
        mix = smoothstep(min(abs(i - launch), recoil - i) / edge)
        lifted = (1.53 if i < launch else 1.56) * output[i]
        if abs(lifted) > knee:
            lifted = math.copysign(knee + headroom * math.tanh((abs(lifted) - knee) / headroom), lifted)
        output[i] += mix * (lifted - output[i])
    return output


def generate_close() -> list[float]:
    """Cut the direct rush at the end of the fade. Only the muffled room sound carries on."""
    water = rush(CLOSE_RUSH, 0x0C00)
    # The reference loses the hiss in 10 ms. The room keeps more bass than midrange.
    send = svf(water, 2700)
    place(send, svf(water, 125), 0.0, 2.0)
    output = hall(send, tail=1.0, room=0.94, damp=0.14)
    place(output, water, 0.0, 5.0)
    return master(output, len(output) / SAMPLE_RATE, drive=1.3)


def water_recording(ffmpeg: str, name: str) -> list[float]:
    """Always decode the original take, never the mix from a previous run."""
    raw = subprocess.check_output([ffmpeg, "-loglevel", "error", "-i", str(WATER_SOURCES / f"{name}.ogg"),
                                   "-ar", str(SAMPLE_RATE), "-ac", "1", "-f", "f32le", "-"])
    return [value for (value,) in struct.iter_unpack("<f", raw)]


# Each take's quiet lead to trim (ms), top of the sweep (Hz), and fall time (ms).
CROSSINGS = ((75, 2900, 140), (65, 3400, 155), (70, 2800, 170),
             (90, 3200, 140), (75, 2600, 155), (90, 3100, 170))


# How each whoosh departs from the sharp rush of CROSSINGS: the pitch and the length of its fall, its
# rise (s), the low-pass that takes off its hiss (Hz), and its fade-in (s). Carriages pass at speed, so
# theirs strikes harder, but many pass at a time: with its full hiss, a train was shrill.
CARRIAGE = (0.7, 1.2, 0.035, 2200, 0.025)
TRAVELLER = (0.5, 1.6, 0.11, 1400, 0.06)


def generate_crossing(ffmpeg: str, index: int, softness: tuple[float, float, float, float, float]) -> list[float]:
    """A falling rush that swells at contact, with the original underwater movement behind it."""
    trim, top, fall = CROSSINGS[index]
    pitch, stretch, attack, cutoff, fade_in = softness
    source = water_recording(ffmpeg, f"stargate-wagon-{index + 1}")
    seconds = len(source) / SAMPLE_RATE
    water = silence(seconds)
    place(water, source, -trim / 1000)
    # The carriage's splash peaks after 16 ticks. Clear the tail for the next carriage.
    for i in range(len(water)):
        water[i] *= 1 - 0.8 * smoothstep((i / SAMPLE_RATE - 0.25) / 0.2)

    def rms(samples: Sequence[float]) -> float:
        return math.sqrt(sum(x * x for x in samples) / len(samples))

    # Level each take by energy rather than its highest bubble. Leave peak headroom for the
    # separate splash or train body, the gate's hum, and overlapping whooshes on fast trains.
    def mix(top: float, fall: float, attack: float) -> list[float]:
        spray = crossing_spray(seconds, 0xB100 + 2 * index, top, fall / 1000, attack)
        body_gain = 0.115 / rms(water)
        spray_gain = 0.19 / rms(spray[:samples_for(0.15)])
        return [0.32 * math.tanh((body_gain * x + spray_gain * y) / 0.32) for x, y in zip(water, spray)]

    mixed = svf(mix(pitch * top, stretch * fall, attack), cutoff)
    # Both whooshes get the level of the sharp rush, so the playback gains alone set how loud they are.
    level = rms(fade_edges(mix(top, fall, 0.02), fade_in=0.018, fade_out=0.045)) / rms(mixed)
    return fade_edges([level * x for x in mixed], fade_in=fade_in, fade_out=0.045)


def generate_train_body(ffmpeg: str) -> list[float]:
    """Crossfade into the loop, which repeats the same recording from 1 s with a 0.4 s linear rise."""
    source = water_recording(ffmpeg, "stargate-train-body")
    start, fade = samples_for(1.0), samples_for(0.4)
    return [x * (1 - clamp((i - start) / fade)) for i, x in enumerate(source[:start + fade])]


def generate_hum() -> list[float]:
    """The gate's loop: a gigawatt drone, the dimensional gap's wind howling through it, and a
    faint wash of the veil. Noise is filtered over two passes and the second kept, so the loop's end
    flows into its start; the howl's pitch wander completes whole cycles in the loop."""
    count = samples_for(HUM_DURATION)
    source = noise(count, 0x4D01)
    howl = [0.0] * count
    for centre, cycles, phase in ((180.0, 1, 0.0), (270.0, 1, 2.1), (410.0, 2, 4.0), (620.0, 1, 1.0)):
        path = [centre * (1.0 + 0.15 * math.sin(math.tau * cycles * i / count + phase)) for i in range(count)]
        for index, sample in enumerate(svf(source + source, path + path, q=9.0, mode="band")[count:]):
            howl[index] += sample
    hiss = svf(svf(source + source, 2200), 300, mode="high")[count:]
    rumble = svf(svf(source + source, 90), 90)[count:]
    drone = hum_bloom(HUM_DURATION, attack=1e-6)
    output = []
    for index in range(count):
        breathe = 0.6 + 0.4 * math.sin(math.tau * 3 * index / count)
        output.append(0.55 * drone[index] + 0.7 * howl[index] * breathe + 0.12 * hiss[index] + 1.5 * rumble[index])
    return normalize(output, PEAK * 0.35)


def write_wave(path: Path, samples: Sequence[float]) -> None:
    pcm = bytearray()
    for sample in samples:
        pcm.extend(struct.pack("<h", round(clamp(sample, -1.0, 1.0) * 32_767.0)))
    with wave.open(str(path), "wb") as output:
        output.setnchannels(1)
        output.setsampwidth(2)
        output.setframerate(SAMPLE_RATE)
        output.writeframes(pcm)


def encode_ogg(ffmpeg: str, wave_path: Path, output_path: Path) -> None:
    subprocess.run(
        [ffmpeg, "-y", "-hide_banner", "-loglevel", "error", "-i", str(wave_path), "-map_metadata", "-1",
         "-bitexact", "-serial_offset", "1", "-c:a", "libvorbis", "-q:a", str(VORBIS_QUALITY), str(output_path)],
        check=True,
    )


def outputs(ffmpeg: str) -> dict[str, Callable[[], Sequence[float]]]:
    return {
        "stargate-open": generate_open,
        "stargate-close": generate_close,
        **{f"stargate-wagon-{i + 1}": lambda i=i: generate_crossing(ffmpeg, i, CARRIAGE) for i in range(len(CROSSINGS))},
        **{f"stargate-traveller-{i + 1}": lambda i=i: generate_crossing(ffmpeg, i, TRAVELLER) for i in range(len(CROSSINGS))},
        "stargate-train-body": lambda: generate_train_body(ffmpeg),
        "stargate-hum": generate_hum,
    }


# Homebrew's plain ffmpeg formula has no libvorbis; its ffmpeg-full keg does.
FFMPEG_FULL = "/opt/homebrew/opt/ffmpeg-full/bin/ffmpeg"


def has_libvorbis(ffmpeg: str) -> bool:
    encoders = subprocess.run([ffmpeg, "-hide_banner", "-encoders"], capture_output=True, text=True).stdout
    return " libvorbis " in encoders


def find_ffmpeg(requested: str) -> str:
    for candidate in (shutil.which(requested), shutil.which(FFMPEG_FULL)):
        if candidate and has_libvorbis(candidate):
            return candidate
    raise SystemExit("ffmpeg with libvorbis is required; install it with: brew install ffmpeg-full")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--ffmpeg", default="ffmpeg", help="ffmpeg executable (default: ffmpeg from PATH)")
    parser.add_argument("--only", nargs="+", metavar="NAME", help="render only these outputs, such as stargate-open")
    parser.add_argument("--out", metavar="DIR", type=Path, default=OUTPUT_DIRECTORY,
                        help="write the sound bank here instead of beside this script, to audition it")
    parser.add_argument("--elements", metavar="DIR", type=Path,
                        help="write each element alone as DIR/<element>.wav instead of the sound bank")
    arguments = parser.parse_args()
    if arguments.elements:
        arguments.elements.mkdir(parents=True, exist_ok=True)
        for name, element in elements().items():
            write_wave(arguments.elements / f"{name}.wav", fade_edges(list(element())))
            print(f"wrote {name}.wav")
        return
    ffmpeg = find_ffmpeg(arguments.ffmpeg)
    sounds = outputs(ffmpeg)
    names = arguments.only or list(sounds)
    unknown = sorted(set(names) - set(sounds))
    if unknown:
        raise SystemExit(f"unknown outputs: {', '.join(unknown)}")
    arguments.out.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as temporary:
        for name in names:
            wave_path = Path(temporary) / f"{name}.wav"
            write_wave(wave_path, sounds[name]())
            output_path = arguments.out / f"{name}.ogg"
            encode_ogg(ffmpeg, wave_path, output_path)
            print(f"generated {output_path.name}")


if __name__ == "__main__":
    main()
