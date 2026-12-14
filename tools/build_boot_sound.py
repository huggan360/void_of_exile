#!/usr/bin/env python3
"""Build the launch cinematic's sound (assets/audio/music/boot_cinematic.ogg).

Original and deterministic, synthesised with numpy (no third-party samples):
a space drone with sparkles, a riser and reverse swell into the dive, a
whoosh, reverse swell and sub thump at every cut, a sucking pull-out, and
metal-ring impacts with a glint for the two marks.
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
LENGTH = END + 4.0

rng = np.random.default_rng(4217)
n_total = int(LENGTH * RATE)
dry = np.zeros((2, n_total))
wet_send = np.zeros((2, n_total))


def secs(duration):
    return np.arange(int(duration * RATE)) / RATE


def note(name):
    names = {"C": -9, "C#": -8, "D": -7, "D#": -6, "E": -5, "F": -4, "F#": -3, "G": -2, "G#": -1, "A": 0, "A#": 1, "B": 2}
    return 440.0 * 2 ** ((names[name[:-1]] + 12 * (int(name[-1]) - 4)) / 12)


def smooth(x, a, b):
    s = np.clip((x - a) / (b - a), 0.0, 1.0)
    return s * s * (3 - 2 * s)


def pink(n):
    spectrum = np.fft.rfft(rng.standard_normal(n))
    freqs = np.fft.rfftfreq(n, 1 / RATE)
    spectrum /= np.sqrt(np.maximum(freqs, 20.0))
    out = np.fft.irfft(spectrum, n)
    return out / (np.abs(out).max() + 1e-9)


def svf(signal, cutoff, q, mode="band"):
    """Time-varying state-variable filter (topology-preserving transform)."""
    cutoff = np.broadcast_to(np.asarray(cutoff, dtype=float), signal.shape)
    g_all = np.tan(np.pi * np.clip(cutoff, 20, RATE * 0.45) / RATE)
    k_all = 1.0 / np.broadcast_to(np.asarray(q, dtype=float), signal.shape)
    out = np.empty_like(signal)
    ic1 = ic2 = 0.0
    for i in range(signal.size):
        g = g_all[i]
        k = k_all[i]
        v3 = signal[i] - ic2
        v1 = (g * v3 + ic1) / (1 + g * (g + k))
        v2 = ic2 + g * v1
        ic1 = 2 * v1 - ic1
        ic2 = 2 * v2 - ic2
        out[i] = v1 * k if mode == "band" else v2 if mode == "low" else signal[i] - k * v1 - v2
    return out


def glide(n, points):
    """Log-interpolated frequency curve through (position 0..1, Hz) points."""
    u = np.linspace(0, 1, n)
    xs, ys = zip(*points)
    return np.exp(np.interp(u, xs, np.log(ys)))


def place(signal, start, gain=1.0, pan=0.0, send=0.25):
    """Mono or stereo signal into the mix; pan may be a per-sample array."""
    if signal.ndim == 1:
        p = np.broadcast_to(np.asarray(pan, dtype=float), signal.shape)
        signal = np.stack([signal * np.cos((p + 1) * np.pi / 4), signal * np.sin((p + 1) * np.pi / 4)]) * 1.414
    begin = int(start * RATE)
    if begin < 0:
        signal, begin = signal[:, -begin:], 0
    end = min(n_total, begin + signal.shape[1])
    if end <= begin:
        return
    dry[:, begin:end] += signal[:, : end - begin] * gain
    wet_send[:, begin:end] += signal[:, : end - begin] * gain * send


def whoosh(duration, peak, freqs, q=1.4, flutter=0.25):
    """Air rushing past: filtered noise swelling to `peak` (0..1) and dying away."""
    n = int(duration * RATE)
    u = np.linspace(0, 1, n)
    rise = np.clip(u / peak, 0, 1) ** 2.2
    fall = np.exp(-np.clip(u - peak, 0, None) / (1 - peak) * 4.5)
    env = rise * fall
    cutoff = glide(n, freqs)
    air = svf(pink(n) * 0.6 + rng.standard_normal(n) * 0.4, cutoff, q)
    body = svf(pink(n), cutoff * 0.35, 0.8, "low")
    # Turbulence: a fast, slightly irregular flutter strongest at the peak.
    rate = 22 + 30 * env
    wobble = 1 + flutter * env * np.sin(2 * np.pi * np.cumsum(rate) / RATE + rng.uniform(0, 6))
    out = (air + body * 0.45) * env * wobble
    return out / (np.abs(out).max() + 1e-9)


def reverse_swell(duration):
    """A reversed cymbal-and-room tail that sucks up into a cut."""
    n = int(duration * RATE)
    t = secs(duration)
    hiss = svf(rng.standard_normal(n), 7000, 0.7, "high") * np.exp(-t * 5.5 / duration)
    metal = sum(np.sin(2 * np.pi * f * t + rng.uniform(0, 6)) * np.exp(-t * 7 / duration) for f in (note("E7"), note("G7"), note("B7"), note("E8"))) * 0.12
    out = (hiss + metal)[::-1]
    out *= np.minimum(1, (n - np.arange(n)) / (0.004 * RATE))  # crisp stop at the cut
    return out / (np.abs(out).max() + 1e-9)


def impact(duration=2.2, top=82.4, bottom=41.2, weight=1.0):
    """A sub drop with a short punch and a dark noise body."""
    t = secs(duration)
    freq = bottom + (top - bottom) * np.exp(-t * 7)
    sub = np.sin(2 * np.pi * np.cumsum(freq) / RATE) * np.exp(-t * 1.6)
    punch = np.sin(2 * np.pi * note("B2") * t * np.exp(-t * 4)) * np.exp(-t * 18) * 0.6
    n = t.size
    body = svf(rng.standard_normal(n), 380, 0.7, "low") * np.exp(-t * 9) * 0.9
    click = svf(rng.standard_normal(n), 3500, 0.7, "high") * np.exp(-t * 160) * 0.5
    out = sub * weight + punch + body + click
    out *= np.minimum(1, t / 0.002)
    return out / (np.abs(out).max() + 1e-9)


def riser(duration):
    """Tension into the dive: a rising, tightening noise band with gliding tones."""
    n = int(duration * RATE)
    u = np.linspace(0, 1, n)
    band = svf(rng.standard_normal(n), glide(n, [(0, 260), (1, 5200)]), 1.2 + 5 * u)
    tones = 0
    for base in (note("E2"), note("E3"), note("E4")):
        f = base * 2 ** u
        tones = tones + np.sin(2 * np.pi * np.cumsum(f) / RATE) * np.sin(np.pi * u) ** 0.5
    trem = 1 - 0.35 * (0.5 + 0.5 * np.sin(2 * np.pi * np.cumsum(4 + 14 * u ** 2) / RATE))
    out = (band + tones * 0.08) * u ** 2.4 * trem
    return out / (np.abs(out).max() + 1e-9)


def ring(base, duration=5.0, bright=1.0):
    """Struck silver: inharmonic partials with slow beating."""
    t = secs(duration)
    out = 0
    for ratio, amp, decay in ((1, 1.0, 0.7), (2.32, 0.55, 1.1), (4.25, 0.32, 1.7), (6.63, 0.2 * bright, 2.6), (9.38, 0.12 * bright, 3.5)):
        f = base * ratio
        out = out + amp * (np.sin(2 * np.pi * f * t) + np.sin(2 * np.pi * f * 1.0023 * t + 1.3)) * np.exp(-t * decay)
    out *= np.minimum(1, t / 0.003)
    return out / (np.abs(out).max() + 1e-9)


def glint(duration=0.9):
    """The sheen crossing a mark: a bright, narrow sweep."""
    n = int(duration * RATE)
    u = np.linspace(0, 1, n)
    out = svf(rng.standard_normal(n), glide(n, [(0, 4500), (0.6, 9500), (1, 7000)]), 6.0) * np.sin(np.pi * u) ** 2
    return out / (np.abs(out).max() + 1e-9)


def bell(freq, duration, decay=1.6):
    t = secs(duration)
    env = np.minimum(1, t / 0.004) * np.exp(-t * decay)
    return sum(a * np.sin(2 * np.pi * freq * m * t) * np.exp(-t * decay * m * 0.6) for m, a in ((1, 1.0), (2.0, 0.35), (2.76, 0.18))) * env


# Space: a dark drone and a low rumble under the stars, gone into the dive,
# back for the marks and resolving at the end. Every pitched cue (drone, bells,
# rings, sparkles, riser tones, impact sub drops, swell shimmer) is in E minor,
# the key of the space theme LaunchIntro plays underneath (G major / E minor).
t = secs(LENGTH)
drone_env = smooth(t, 0.1, 2.5) * (1 - 0.6 * smooth(t, DIVE, DIVE + 0.6) * (1 - smooth(t, PULL_OUT, STUDIO)))
drone_env *= 1 - smooth(t, END - 0.6, LENGTH)
for i, name in enumerate(["E2", "B2", "E3", "B3", "G4"]):
    f = note(name)
    for side, detune in ((0, 0.998), (1, 1.002)):
        dry[side] += np.sin(2 * np.pi * f * detune * t + i) * drone_env * (0.07 if f < 100 else 0.03)
rumble = svf(pink(t.size), 90, 0.9, "low")
dry += rumble / np.abs(rumble).max() * drone_env * 0.12

# Distant sparkles while the stars drift in.
for _ in range(26):
    at = rng.uniform(0.4, DIVE - 0.4)
    pitch = note(str(rng.choice(["E6", "G6", "A6", "B6", "D7", "E7"])))
    ping = np.sin(2 * np.pi * pitch * secs(0.5)) * np.exp(-secs(0.5) * rng.uniform(9, 16))
    place(ping, at, 0.035 * rng.uniform(0.4, 1), pan=rng.uniform(-0.9, 0.9), send=0.8)

# Into the star: a riser, a reverse swell, then the impact and the rush through.
place(riser(DIVE - 0.5), 0.5, 0.32, send=0.3)
place(reverse_swell(1.4), DIVE - 1.4, 0.3, send=0.15)
place(impact(2.4, note("E2"), note("E1")), DIVE, 0.85, send=0.35)
place(whoosh(1.4, 0.18, [(0, 900), (0.18, 2600), (1, 260)], q=1.1), DIVE - 0.2, 0.55, pan=np.linspace(-0.3, 0.3, int(1.4 * RATE)))
place(bell(note("E5"), 3.0, 1.2), DIVE + 0.02, 0.07, send=0.6)

# Every cut: a reverse swell into it, a whoosh across the stereo field, a sub
# thump as the light opens, and one note of a rising motif.
motif = ["B4", "D5", "E5", "G5", "B5"]
for k in range(1, PLATES):
    at = DIVE + k * PLATE_STEP
    side = 1 if k % 2 else -1
    place(reverse_swell(0.55), at - 0.55, 0.22, send=0.1)
    w = whoosh(1.15, 0.3, [(0, 450), (0.3, 2200 + 250 * k), (1, 380)], q=1.6)
    place(w, at - 0.3, 0.6, pan=np.linspace(-0.75 * side, 0.75 * side, w.size))
    place(impact(1.3, note("G2"), note("E1"), 0.8), at + 0.02, 0.32, send=0.3)
    place(bell(note(motif[k]), 2.2, 1.9), at + 0.05, 0.06, pan=(k - 2) * 0.25, send=0.6)

# The pull-out: the scene is sucked back into its star.
suck = whoosh(PULL_TIME + 0.25, 0.85, [(0, 300), (0.85, 3400), (1, 6000)], q=1.3)
place(suck, PULL_OUT - 0.05, 0.6, pan=np.linspace(0.4, 0, suck.size))
place(reverse_swell(1.0), STUDIO - 1.0, 0.35, send=0.1)

# The studio mark: the heaviest hit, struck silver and a glint as it shines.
place(impact(3.0, note("B1"), note("B0"), 1.2), STUDIO, 1.0, send=0.4)
place(ring(note("E3") * 2, 5.5), STUDIO + 0.01, 0.22, send=0.7)
for i, name in enumerate(["E4", "B4", "G5"]):
    place(bell(note(name), 4.5, 0.6), STUDIO + 0.03 * i, 0.05, pan=(i - 1) * 0.35, send=0.8)
place(glint(), STUDIO + 1.05, 0.12, pan=np.linspace(-0.6, 0.6, int(0.9 * RATE)), send=0.5)

# The engine mark: a lighter answer.
place(reverse_swell(0.7), ENGINE - 0.7, 0.25, send=0.1)
place(impact(1.8, note("E2"), note("E1"), 0.8), ENGINE, 0.55, send=0.35)
place(ring(note("B3") * 2, 4.0, 0.7), ENGINE + 0.01, 0.16, send=0.7)
place(glint(), ENGINE + 1.05, 0.1, pan=np.linspace(-0.6, 0.6, int(0.9 * RATE)), send=0.5)

# Room: a long stereo hall on the send, with a short pre-delay.
mix = dry.copy()
for side in range(2):
    length = int(3.2 * RATE)
    tail = rng.standard_normal(length) * np.exp(-np.arange(length) / RATE * 2.0)
    tail = np.concatenate([np.zeros(int(0.025 * RATE)), tail])
    size = n_total + tail.size
    wet = np.fft.irfft(np.fft.rfft(wet_send[side], size) * np.fft.rfft(tail, size), size)[:n_total]
    mix[side] += wet / (np.abs(wet).max() + 1e-9) * np.abs(wet_send[side]).max() * 0.9

# Gentle bus glue: soft saturation, then peak at -1 dBFS.
mix /= np.abs(mix).max()
mix = np.tanh(mix * 1.6) / np.tanh(1.6)
mix *= 0.89 / np.abs(mix).max()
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
