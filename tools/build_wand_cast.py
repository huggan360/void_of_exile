#!/usr/bin/env python3
"""Rebuild the wand's shot (assets/audio/sfx/wand_cast.wav) from wand.wav, deterministic.

wand.wav carried a quarter of its energy as a 45 Hz boom, a honky 1 kHz middle and
a 0.6 s tail, so quick shots smeared into a thud. This keeps its attack and body:
- high-passes the boom away (240 Hz, 24 dB per octave)
- scoops the boxiness (-6 dB around 280 Hz, 200 to 400 Hz)
- dips the honk (-5 dB at 1 kHz, -4 dB at 1.5 kHz: 1 to 2 kHz)
- shortens the tail to 0.3 s
- lays a quiet, gliding shimmer of bell partials over it, for the magic
"""
import math
from pathlib import Path
import wave

import numpy as np

ROOT = Path(__file__).resolve().parents[1] / "assets/audio/sfx"
RATE = 48000


def biquad(signal, b, a):
    out = np.zeros_like(signal)
    x1 = x2 = y1 = y2 = 0.0
    b0, b1, b2 = (value / a[0] for value in b)
    a1, a2 = a[1] / a[0], a[2] / a[0]
    for index, x in enumerate(signal):
        y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        x2, x1, y2, y1 = x1, x, y1, y
        out[index] = y
    return out


def highpass(signal, frequency, q=0.707):
    w = 2 * math.pi * frequency / RATE
    alpha = math.sin(w) / (2 * q)
    cos = math.cos(w)
    return biquad(signal, [(1 + cos) / 2, -(1 + cos), (1 + cos) / 2], [1 + alpha, -2 * cos, 1 - alpha])


def peak(signal, frequency, gain_db, q):
    w = 2 * math.pi * frequency / RATE
    amp = 10 ** (gain_db / 40)
    alpha = math.sin(w) / (2 * q)
    cos = math.cos(w)
    return biquad(signal, [1 + alpha * amp, -2 * cos, 1 - alpha * amp], [1 + alpha / amp, -2 * cos, 1 - alpha / amp])


def shimmer(length):
    time = np.arange(length) / RATE
    out = np.zeros(length)
    for partial, level in [(2600, 1.0), (3900, 0.6), (5300, 0.35)]:
        glide = partial * (1.0 - 0.12 * (1 - np.exp(-time * 9)))
        phase = 2 * np.pi * np.cumsum(glide) / RATE
        out += level * np.sin(phase)
    flutter = 0.75 + 0.25 * np.sin(2 * np.pi * 38 * time)
    return out * flutter * np.minimum(1.0, time / 0.004) * np.exp(-time * 16)


def main():
    with wave.open(str(ROOT / "wand.wav")) as stream:
        source = np.frombuffer(stream.readframes(stream.getnframes()), dtype=np.int16).astype(float) / 32768
    length = int(0.3 * RATE)
    body = highpass(highpass(source, 240), 240)
    body = peak(body, 280, -6.0, 1.0)
    body = peak(body, 1000, -5.0, 0.9)
    body = peak(body, 1500, -4.0, 1.0)[:length]
    time = np.arange(length) / RATE
    body *= np.where(time < 0.1, 1.0, np.exp(-(time - 0.1) * 11))
    sparkle = shimmer(length)
    mix = body / np.abs(body).max() + 0.22 * sparkle / np.abs(sparkle).max()
    mix *= np.minimum(1.0, (length - np.arange(length)) / (0.015 * RATE))
    mix *= 10 ** (-2 / 20) / np.abs(mix).max()
    with wave.open(str(ROOT / "wand_cast.wav"), "wb") as stream:
        stream.setnchannels(1)
        stream.setsampwidth(2)
        stream.setframerate(RATE)
        stream.writeframes((mix * 32767).astype("<i2").tobytes())


if __name__ == "__main__":
    main()
