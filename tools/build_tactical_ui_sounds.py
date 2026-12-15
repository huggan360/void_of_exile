#!/usr/bin/env python3
"""Rebuild the tactical UI cues: crisp ticks, original and deterministic (no third-party samples).

hover_1..3  a tiny high tick (three, so passing over a row of buttons does not machine-gun)
click_1..2  a switch: a bright tick, a short wooden tock under it, and a lighter release tick
open        two ticks stepping up over a soft breath
close       two ticks stepping down
"""
import math
from pathlib import Path
import random
import struct
import wave

OUTPUT = Path(__file__).resolve().parents[1] / "assets/audio/sfx/tactical"
RATE = 48000


def tick(buffer, at, frequency, level, ring=320.0, snap=900.0, seed=1):
    """A damped resonant ping plus a bright noise transient, starting at `at` seconds."""
    rng = random.Random(seed)
    start = int(at * RATE)
    smooth = 0.0
    for index in range(start, len(buffer)):
        time = (index - start) / RATE
        if time > 0.08:
            break
        noise = rng.uniform(-1, 1)
        smooth = 0.6 * smooth + 0.4 * noise
        attack = min(1.0, time / 0.0006)
        ping = math.sin(2 * math.pi * frequency * time) * math.exp(-time * ring)
        crack = (noise - smooth) * math.exp(-time * snap)
        buffer[index] += level * attack * (0.8 * ping + 0.25 * crack)


def tock(buffer, at, frequency, level):
    """A short low body under a press, falling slightly in pitch like wood or a key."""
    start = int(at * RATE)
    phase = 0.0
    for index in range(start, len(buffer)):
        time = (index - start) / RATE
        phase += 2 * math.pi * frequency * (1.0 + 0.5 * math.exp(-time * 90)) / RATE
        buffer[index] += level * min(1.0, time / 0.001) * math.sin(phase) * math.exp(-time * 70)


def breath(buffer, level, rise, seed=7):
    """Soft filtered air, swelling in and fading."""
    rng = random.Random(seed)
    low = band = 0.0
    duration = len(buffer) / RATE
    for index in range(len(buffer)):
        time = index / RATE
        fraction = time / duration
        noise = rng.uniform(-1, 1)
        low = 0.92 * low + 0.08 * noise
        band = 0.7 * band + 0.3 * (noise - low)
        shape = math.sin(math.pi * min(1.0, fraction * (1.6 if rise else 1.2))) ** 2
        buffer[index] += level * band * shape


def write(name, buffer):
    for index in range(len(buffer)):
        remaining = (len(buffer) - index) / RATE
        buffer[index] *= min(1.0, remaining / 0.004)
    gain = 0.5 / max(abs(value) for value in buffer)
    with wave.open(str(OUTPUT / (name + ".wav")), "wb") as stream:
        stream.setnchannels(1)
        stream.setsampwidth(2)
        stream.setframerate(RATE)
        stream.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, value * gain)) * 32767)) for value in buffer))


def build():
    for variant, frequency in enumerate([3150, 3400, 2950], 1):
        buffer = [0.0] * int(0.024 * RATE)
        tick(buffer, 0.0, frequency, 1.0, ring=420, snap=1300, seed=variant)
        write("hover_%d" % variant, buffer)
    for variant, (frequency, body) in enumerate([(2350, 560), (2500, 600)], 1):
        buffer = [0.0] * int(0.075 * RATE)
        tick(buffer, 0.0, frequency, 1.0, ring=260, snap=800, seed=10 + variant)
        tock(buffer, 0.0, body, 0.55)
        tick(buffer, 0.03, frequency * 1.3, 0.32, ring=520, snap=1400, seed=20 + variant)
        write("click_%d" % variant, buffer)
    buffer = [0.0] * int(0.15 * RATE)
    breath(buffer, 0.2, True)
    tick(buffer, 0.0, 1900, 0.8, seed=31)
    tick(buffer, 0.05, 2700, 0.9, seed=32)
    write("open", buffer)
    buffer = [0.0] * int(0.12 * RATE)
    breath(buffer, 0.15, False)
    tick(buffer, 0.0, 2600, 0.85, seed=41)
    tick(buffer, 0.045, 1750, 0.75, seed=42)
    write("close", buffer)


if __name__ == "__main__":
    OUTPUT.mkdir(parents=True, exist_ok=True)
    build()
