#!/usr/bin/env python3
"""Build the launch cinematic's sound (assets/audio/music/boot_cinematic.ogg).

Original and deterministic, synthesised with numpy (no third-party samples).
The cue times mirror scripts/ui/launch_intro.gd for five plates: keep them in
step when DIVE, PLATE_STEP, PULL_TIME or MARK_TIME change there.
"""
from pathlib import Path
import subprocess
import tempfile
import wave

import numpy as np

OUTPUT = Path(__file__).resolve().parents[1] / "assets/audio/music/boot_cinematic.ogg"
RATE = 48000
PLATES = 5
DIVE = 3.0
PLATE_STEP = 1.75
PULL_TIME = 1.2
MARK_TIME = 3.3
PULL_OUT = DIVE + PLATES * PLATE_STEP - 0.15
STUDIO = PULL_OUT + PULL_TIME
ENGINE = STUDIO + MARK_TIME
END = ENGINE + MARK_TIME - 0.4
LENGTH = END + 4.5

rng = np.random.default_rng(4217)
t = np.arange(int(LENGTH * RATE)) / RATE
mix = np.zeros((2, t.size))


def note(name: str) -> float:
    names = {"C": -9, "C#": -8, "D": -7, "D#": -6, "E": -5, "F": -4, "F#": -3, "G": -2, "G#": -1, "A": 0, "A#": 1, "B": 2}
    return 440.0 * 2 ** ((names[name[:-1]] + 12 * (int(name[-1]) - 4)) / 12)


def smooth(x, a, b):
    s = np.clip((x - a) / (b - a), 0.0, 1.0)
    return s * s * (3 - 2 * s)


def place(signal, start, gain=1.0, pan=0.0):
    begin = int(start * RATE)
    end = min(mix.shape[1], begin + signal.size)
    if end <= begin:
        return
    left, right = np.cos((pan + 1) * np.pi / 4), np.sin((pan + 1) * np.pi / 4)
    mix[0, begin:end] += signal[: end - begin] * gain * left * 1.414
    mix[1, begin:end] += signal[: end - begin] * gain * right * 1.414


def shaped_noise(duration, low_fn, high_fn, frame=2048):
    """Noise whose pass band [low_fn(u), high_fn(u)] Hz moves over u in [0, 1]."""
    n = int(duration * RATE)
    hop = frame // 4
    out = np.zeros(n + frame)
    window = np.hanning(frame)
    freqs = np.fft.rfftfreq(frame, 1 / RATE)
    for start in range(0, n, hop):
        u = start / max(1, n)
        lo, hi = low_fn(u), high_fn(u)
        spectrum = np.fft.rfft(rng.standard_normal(frame) * window)
        gain = smooth(freqs, lo * 0.7, lo) * (1 - smooth(freqs, hi, hi * 1.4))
        out[start : start + frame] += np.fft.irfft(spectrum * gain) * window
    out = out[:n]
    return out / (np.abs(out).max() + 1e-9)


def bell(freq, duration, decay=1.6):
    x = np.arange(int(duration * RATE)) / RATE
    env = np.minimum(1, x / 0.004) * np.exp(-x * decay)
    partials = [(1, 1.0), (2.0, 0.35), (2.76, 0.18), (5.4, 0.06)]
    return sum(a * np.sin(2 * np.pi * freq * m * x) * np.exp(-x * decay * m * 0.6) for m, a in partials) * env


def boom(duration=2.5, start_hz=90, end_hz=38):
    x = np.arange(int(duration * RATE)) / RATE
    freq = end_hz + (start_hz - end_hz) * np.exp(-x * 6)
    phase = 2 * np.pi * np.cumsum(freq) / RATE
    return np.sin(phase) * np.minimum(1, x / 0.01) * np.exp(-x * 1.7)


# A slow pad under everything: A minor add9, detuned, swelling in and resolving.
pad_env = smooth(t, 0.2, 3.0) * 0.55 + smooth(t, STUDIO - 0.4, STUDIO + 0.3) * 0.25
pad_env *= 1 - smooth(t, END - 0.5, LENGTH)
pad_env *= 1 - 0.35 * (smooth(t, DIVE + 0.3, DIVE + 1.0) * (1 - smooth(t, PULL_OUT - 0.4, PULL_OUT + 0.4)))
for i, name in enumerate(["A1", "E2", "A2", "B3", "C4", "E4"]):
    f = note(name)
    for side, detune in ((0, 0.997), (1, 1.003)):
        tone = np.sin(2 * np.pi * f * detune * t + i) + 0.3 * np.sin(4 * np.pi * f * detune * t)
        mix[side] += tone * pad_env * (0.11 if f < 120 else 0.045)

# High shimmer while the stars drift.
shimmer = sum(np.sin(2 * np.pi * note(n) * t + k) for k, n in enumerate(["E6", "A6", "B6"]))
shimmer *= (0.5 + 0.5 * np.sin(2 * np.pi * 0.7 * t)) * smooth(t, 0.5, 2.0) * (1 - smooth(t, DIVE - 0.3, DIVE + 0.2))
mix += shimmer * 0.012

# The dive: a rising wash into the star, a soft impact as the first plate opens.
place(shaped_noise(DIVE - 0.8, lambda u: 200 + 1800 * u * u, lambda u: 900 + 7000 * u * u) * smooth(np.arange(int((DIVE - 0.8) * RATE)) / RATE, 0, DIVE - 0.8) ** 2, 0.8, 0.22)
place(boom(2.2, 110, 42), DIVE - 0.02, 0.55)
place(bell(note("A4"), 3.0, 1.2), DIVE, 0.12)

# Each plate opens with an airy whoosh and a note of a rising motif.
motif = ["E5", "G5", "A5", "B5", "D6"]
for k in range(PLATES):
    at = DIVE + k * PLATE_STEP
    if k > 0:
        whoosh = shaped_noise(0.9, lambda u: 300 + 900 * u, lambda u: 1400 + 4200 * u)
        env = np.sin(np.pi * np.linspace(0, 1, whoosh.size)) ** 2
        place(whoosh * env, at - 0.35, 0.32, pan=(-0.4 if k % 2 else 0.4))
    place(bell(note(motif[k]), 2.4, 1.8), at + 0.05, 0.15, pan=(k - 2) * 0.25)

# The pull-out: a falling rush back into the stars...
rush = shaped_noise(PULL_TIME + 0.3, lambda u: 2200 - 1900 * u, lambda u: 9000 - 7600 * u)
rush *= np.sin(np.pi * np.linspace(0, 1, rush.size) ** 0.7) ** 2
place(rush, PULL_OUT - 0.1, 0.2)
# ...then the studio mark blooms: a deep hit and a wide bright chord.
place(boom(3.0, 70, 33), STUDIO - 0.05, 0.6)
for i, name in enumerate(["A3", "E4", "C#5", "B5"]):
    place(bell(note(name), 5.0, 0.55), STUDIO + 0.02 * i, 0.1, pan=(i - 1.5) * 0.3)
# The engine mark: a lighter, higher answer.
for i, name in enumerate(["E5", "B5", "E6"]):
    place(bell(note(name), 3.5, 0.9), ENGINE + 0.03 * i, 0.07, pan=(i - 1) * 0.4)
place(boom(1.6, 80, 50), ENGINE, 0.25)

# Room: a long, slightly different decaying-noise tail on each side.
for side in range(2):
    tail = rng.standard_normal(int(2.8 * RATE)) * np.exp(-np.arange(int(2.8 * RATE)) / RATE * 2.3)
    tail[: int(0.02 * RATE)] *= np.linspace(0, 1, int(0.02 * RATE))
    size = mix.shape[1] + tail.size
    wet = np.fft.irfft(np.fft.rfft(mix[side], size) * np.fft.rfft(tail, size), size)[: mix.shape[1]]
    mix[side] = mix[side] + wet / (np.abs(wet).max() + 1e-9) * np.abs(mix[side]).max() * 0.35

mix *= 0.8 / np.abs(mix).max()
mix[:, -int(0.05 * RATE):] *= np.linspace(1, 0, int(0.05 * RATE))
with tempfile.TemporaryDirectory() as folder:
    raw = Path(folder) / "boot.wav"
    with wave.open(str(raw), "wb") as stream:
        stream.setnchannels(2)
        stream.setsampwidth(2)
        stream.setframerate(RATE)
        stream.writeframes((mix.T * 32767).astype("<i2").tobytes())
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", str(raw), "-c:a", "libvorbis", "-q:a", "6", str(OUTPUT)], check=True)
print(f"wrote {OUTPUT} ({LENGTH:.1f} s)")
