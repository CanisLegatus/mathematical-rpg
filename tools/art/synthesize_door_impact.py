#!/usr/bin/env python3
"""Build a dry close-up ram, wooden failure, and short stone reflections."""
from math import exp, pi, sin, tanh
from pathlib import Path
from random import Random
from struct import pack
import wave

RATE = 48_000
DURATION = 0.79
TARGET_PEAK = 10 ** (-1.25 / 20)


def decay(t, attack, tail):
    if t < 0:
        return 0.0
    return (1.0 - exp(-t / attack)) * exp(-t / tail)


def generate():
    rng = Random(78021)
    low = chest = mid = fast = 0.0
    phase = 0.0
    direct = []
    floor_events = (
        (0.117, 0.29, 650, 0.018),
        (0.146, 0.23, 380, 0.026),
        (0.203, 0.14, 510, 0.020),
        (0.249, 0.13, 290, 0.023),
        (0.311, 0.06, 780, 0.013),
    )
    for sample in range(round(RATE * DURATION)):
        t = sample / RATE
        raw = rng.uniform(-1.0, 1.0)
        low += (raw - low) * 0.012
        chest += (raw - chest) * 0.045
        mid += (raw - mid) * 0.22
        fast += (raw - fast) * 0.56
        bite = fast - mid
        boards = mid - chest
        pressure = chest - low

        # The jamb gives sharply. The staggered ruptures have actual gaps
        # rather than making one narrow digital click.
        failure = (
            1.35 * bite * decay(t, 0.00045, 0.013)
            + 1.56 * boards * decay(t, 0.00095, 0.032)
            + 1.05 * (boards + 0.28 * bite) * decay(t - 0.012, 0.0007, 0.027)
            + 0.83 * boards * decay(t - 0.031, 0.0011, 0.022)
            + 0.44 * bite * decay(t - 0.062, 0.0006, 0.019)
        )

        # A heavy short body thud plus mid-bass/midrange body for speakers
        # that cannot reproduce the fundamental.
        phase += 2.0 * pi * (57.0 + 103.0 * exp(-t / 0.048)) / RATE
        body = (
            1.22 * sin(phase) * decay(t, 0.0019, 0.070)
            + 0.71 * sin(phase * 2.08 + 0.38) * decay(t, 0.0025, 0.046)
            + 0.52 * sin(phase * 3.17 + 0.62) * decay(t, 0.0017, 0.027)
            + 0.37 * sin(2 * pi * 395 * t) * decay(t, 0.0013, 0.017)
            + 1.65 * pressure * decay(t, 0.0022, 0.068)
        )

        # The leaf splits in flight, then individual debris hits hard floor.
        splinters = 0.78 * (boards + 0.45 * bite) * decay(t - 0.125, 0.0025, 0.034)
        debris = 0.0
        for start, volume, freq, tail in floor_events:
            age = t - start
            if age >= 0:
                knock = sin(2.0 * pi * freq * age) * 0.73 + boards * 1.1 + bite * 0.54
                debris += volume * knock * decay(age, 0.0011, tail)
        direct.append(failure + body + splinters + debris)

    # Close dry hit first, then uneven reflections. Dampen highs on each
    # bounce so it sounds like a stone corridor rather than a second blow.
    room = []
    damped = 0.0
    for value in direct:
        damped += (value - damped) * 0.14
        room.append(damped)
    walls = ((0.016, .39), (0.029, .24), (0.048, .22), (0.071, .17),
             (0.101, .14), (0.143, .095), (0.198, .070), (0.253, .048))
    early = [(round(RATE * delay), level) for delay, level in walls]
    mixed = []
    for i, dry in enumerate(direct):
        reflected = sum(level * room[i - samples] for samples, level in early if i >= samples)
        taper = min(1.0, (len(direct) - i - 1) / (RATE * 0.045))
        mixed.append(tanh((dry + reflected) * 0.82) * taper)
    peak = max(abs(value) for value in mixed)
    return pack(f"<{len(mixed)}h", *(round(value * TARGET_PEAK / peak * 32767) for value in mixed))


if __name__ == "__main__":
    target = Path(__file__).resolve().parents[2] / "assets" / "sfx" / "door-impact.wav"
    with wave.open(str(target), "wb") as stream:
        stream.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        stream.writeframes(generate())
