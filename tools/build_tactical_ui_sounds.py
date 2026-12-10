#!/usr/bin/env python3
"""Rebuild the four original, deterministic tactical UI cues (no third-party samples)."""
import math
from pathlib import Path
import random
import struct
import wave

OUTPUT = Path(__file__).resolve().parents[1] / "assets/audio/sfx/tactical"
RATE = 48000


def build(name: str, duration: float) -> None:
    rng = random.Random(519)
    samples = []
    filtered = phase = 0.0
    for index in range(int(duration * RATE)):
        time = index / RATE
        fraction = time / duration
        noise = rng.uniform(-1, 1)
        filtered = 0.75 * filtered + 0.25 * noise
        envelope = min(1.0, time / 0.0025) * (1 - fraction) ** 3
        if name == "hover":
            value = (0.19 * math.sin(2 * math.pi * 1400 * time) + 0.18 * filtered) * envelope
        elif name == "click":
            contact = math.sin(2 * math.pi * (220 * time + 210 * time * math.exp(-time * 35)))
            value = (0.45 * contact + 0.65 * (noise - filtered) * math.exp(-time * 120)) * envelope
        else:
            frequency = 430 + 700 * fraction if name == "open" else 1000 - 650 * fraction
            phase += 2 * math.pi * frequency / RATE
            value = (0.22 * math.sin(phase) + 0.12 * filtered) * envelope
        samples.append(value)
    gain = 0.45 / max(abs(value) for value in samples)
    with wave.open(str(OUTPUT / (name + ".wav")), "wb") as stream:
        stream.setnchannels(1)
        stream.setsampwidth(2)
        stream.setframerate(RATE)
        stream.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, value * gain)) * 32767)) for value in samples))


if __name__ == "__main__":
    OUTPUT.mkdir(parents=True, exist_ok=True)
    for cue, length in [("hover", 0.045), ("click", 0.085), ("open", 0.17), ("close", 0.12)]:
        build(cue, length)
