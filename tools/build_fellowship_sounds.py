#!/usr/bin/env python3
"""Deterministic, sample-free house and travel audio (Python 3 + numpy).

Run directly, or through import_audio.py --fellowship-only. Only fellowship
assets and their manifest entries are replaced. --check validates the existing
PCM, registrations, levels and loop boundaries without writing anything.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import wave

import numpy as np

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "assets/audio/fellowship"
MANIFEST = ROOT / "assets/audio/manifest.json"
RATE = 48000
SEAM = 0.080
TAU = 2 * np.pi
# duration, playback gain dB, bus, variants. All sources are mono 48 kHz PCM.
SPECS = {
    "fellowship.alchemy_loop": (9.0, -23, "Ambience", 1),
    "fellowship.refinery_loop": (10.0, -25, "Ambience", 1),
    "fellowship.cooking_loop": (8.0, -24, "Ambience", 1),
    "fellowship.greenhouse_loop": (10.0, -24, "Ambience", 1),
    "fellowship.soulforge_loop": (12.0, -25, "Ambience", 1),
    "fellowship.research_loop": (10.0, -24, "Ambience", 1),
    "fellowship.construction_loop": (10.0, -19, "Ambience", 1),
    "fellowship.contribute": (0.72, -12, "UI", 3),
    "fellowship.build_start": (0.95, -12, "SFX", 1),
    "fellowship.claim": (1.25, -12, "UI", 1),
    "fellowship.tier_up": (2.70, -13, "UI", 1),
    "fellowship.craft_start": (0.32, -14, "UI", 3),
    "fellowship.collect": (0.52, -13, "UI", 3),
    "fellowship.infuse": (1.50, -13, "SFX", 1),
    "fellowship.found": (2.00, -13, "UI", 1),
    "fellowship.cosmetic": (0.65, -15, "UI", 1),
    "fellowship.chest_open": (0.85, -14, "SFX", 1),
    "fellowship.chest_close": (0.58, -14, "SFX", 1),
    "fellowship.coins": (0.68, -14, "UI", 3),
    "fellowship.door_open": (0.95, -13, "SFX", 1),
    "fellowship.door_close": (0.70, -12, "SFX", 1),
    "fellowship.gate_open": (0.80, -15, "SFX", 1),
    "fellowship.gate_close": (0.60, -14, "SFX", 1),
    "fellowship.hatch": (1.60, -12, "SFX", 1),
    "travel.map_open": (0.85, -16, "UI", 1),
    "travel.map_hover": (0.095, -22, "UI", 3),
}


def timeline(duration):
    return np.arange(round(duration * RATE)) / RATE


def band(signal, low=35, high=7200):
    """Smooth zero-phase filtering; no raw white-noise edge in any layer."""
    frequency = np.fft.rfftfreq(len(signal), 1 / RATE)
    transfer = 1 / np.sqrt(1 + (frequency / high) ** 8)
    transfer *= 1 / np.sqrt(1 + (low / np.maximum(frequency, 1e-9)) ** 4)
    transfer[0] = 0
    return np.fft.irfft(np.fft.rfft(signal) * transfer, n=len(signal))


def air(rng, duration, low=200, high=2200):
    noise = band(rng.normal(size=len(timeline(duration))), low, high)
    return noise / max(1e-9, np.sqrt(np.mean(noise * noise)))


def envelope(t, duration, attack=0.010, release=0.035):
    # Squared sines keep both amplitude and slope smooth at the ends.
    return (np.sin(np.minimum(1, t / attack) * np.pi / 2) ** 2
            * np.sin(np.clip((duration - t - 1 / RATE) / release, 0, 1) * np.pi / 2) ** 2)


def place(buffer, sound, at, level=1):
    start = round(at * RATE)
    count = min(len(sound), len(buffer) - start)
    if count > 0:
        buffer[start:start + count] += level * sound[:count]


def bell(frequency, duration=0.65, decay=5.0):
    t = timeline(duration)
    # Slightly inharmonic glass; the highest partials decay first.
    out = sum(level * np.sin(TAU * frequency * ratio * t)
              * np.exp(-t * decay * damping)
              for ratio, level, damping in [(1, 1, 1), (2.006, .22, 1.7), (2.99, .07, 2.8)])
    return out * envelope(t, duration, .009, .080)


def wood(rng, frequency=180, duration=.20):
    t = timeline(duration)
    out = sum(level * np.sin(TAU * frequency * ratio * t) * np.exp(-t * damping)
              for ratio, level, damping in [(1, 1, 22), (1.73, .42, 34), (2.61, .14, 48)])
    out += .15 * air(rng, duration, 140, 1800) * np.exp(-t * 65)
    return out * envelope(t, duration, .007, .030)


def bubble(rng, frequency=400, duration=.15):
    t = timeline(duration)
    phase = TAU * np.cumsum(frequency * (1 + .85 * np.exp(-t * 24))) / RATE
    out = np.sin(phase + .16 * np.sin(phase * 1.7)) * np.exp(-t * 23)
    out += .05 * air(rng, duration, 600, 2600) * np.exp(-t * 65)
    return out * envelope(t, duration, .010, .025)


def rustle(rng, duration=.45, low=500, high=3000):
    t = timeline(duration)
    grains = .60 + .23 * np.sin(TAU * 19 * t) + .17 * np.sin(TAU * 37 * t + .7)
    return air(rng, duration, low, high) * np.sin(np.pi * t / duration) ** 1.6 * grains


def creak(rng, duration=.50, frequency=155):
    t = timeline(duration)
    glide = frequency * (1 + .22 * np.sin(np.pi * t / duration))
    phase = TAU * np.cumsum(glide) / RATE
    rubbing = .55 + .30 * np.sin(TAU * 23 * t + .8 * np.sin(TAU * 4 * t))
    out = (.75 * np.sin(phase) + .17 * np.sin(phase * 2.03)) * rubbing
    out += .10 * air(rng, duration, 180, 1100)
    return out * np.sin(np.pi * t / duration) ** 1.4


def chord(buffer, at, frequencies, duration, level=.1, rise=False):
    t = timeline(duration)
    out = np.zeros(len(t))
    for i, frequency in enumerate(frequencies):
        glide = frequency * (1 - .035 * np.exp(-t * 9)) if rise else frequency + t * 0
        phase = TAU * np.cumsum(glide) / RATE
        out += (np.sin(phase) + .15 * np.sin(phase * 2)) / len(frequencies)
    out *= envelope(t, duration, .12, min(.65, duration * .5))
    out *= (.6 + .4 * np.sin(np.pi * t / duration))
    place(buffer, out, at, level)


def coin_cluster(buffer, rng, at, count=5, level=.08):
    for i in range(count):
        place(buffer, bell(rng.uniform(1250, 1850), .22, 19),
              at + i * .052 + rng.uniform(0, .018), level * rng.uniform(.65, 1))


def loop_sound(name, duration, rng):
    t = timeline(duration)
    out = np.zeros(len(t))
    if name in ["alchemy_loop", "cooking_loop"]:
        # A low wet body, then independently timed water cavities and surface fizz.
        out += .028 * air(rng, duration, 90, 460) * (1 + .22 * np.sin(TAU * .38 * t))
        out += (.007 if name == "alchemy_loop" else .018) * air(rng, duration, 900, 3700)
        rate = 4.2 if name == "alchemy_loop" else 7.0
        for at in np.arange(.08, duration - .2, 1 / rate):
            place(out, bubble(rng, rng.uniform(260, 850)), at + rng.uniform(0, .08),
                  rng.uniform(.025, .09) if name == "alchemy_loop" else rng.uniform(.012, .04))
        if name == "alchemy_loop":
            for at, frequency in [(1.3, 1046.5), (4.6, 1318.5), (7.2, 1568)]:
                place(out, bell(frequency, 1.2, 4), at, .018)
            out += .004 * np.sin(TAU * 523.25 * t) * (.6 + .4 * np.sin(TAU * .22 * t))
    elif name == "refinery_loop":
        out += .065 * air(rng, duration, 65, 700) * (.7 + .25 * np.sin(TAU * .24 * t))
        out += .008 * air(rng, duration, 650, 2000)
        for at in rng.uniform(.1, duration - .2, 30):
            place(out, rustle(rng, .045, 900, 2800), at, .026)
        for at in [2.4, 6.8, 7.35]:
            place(out, wood(rng, 235), at, .040)
            place(out, bell(690, .38, 12), at + .012, .032)
    elif name == "greenhouse_loop":
        out += .014 * air(rng, duration, 250, 1900) * (.65 + .3 * np.sin(TAU * .17 * t))
        for at in [.4, 2.6, 5.9, 8.6]:
            place(out, rustle(rng, rng.uniform(.6, 1.0), 500, 3000), at, .028)
        for at in [.9, 1.7, 3.9, 5.2, 7.1, 8.5]:
            place(out, bubble(rng, rng.uniform(650, 1050), .21), at, .050)
        for at, frequency in [(2.1, 1174.66), (2.38, 1568), (6.6, 1318.51), (7.0, 1760)]:
            place(out, bell(frequency, 1.3, 3.8), at, .020)
    elif name == "soulforge_loop":
        # Stable D major/add9, gentle beating, no sub-bass or dissonant growl.
        for frequency, level in [(110, .040), (110.22, .024), (164.81, .015), (220, .009)]:
            out += level * np.sin(TAU * frequency * t)
        out *= .78 + .20 * np.sin(TAU * .16 * t)
        out += .014 * air(rng, duration, 250, 1700) * (.7 + .3 * np.sin(TAU * .27 * t))
        for at, frequency in [(.5, 587.33), (3.4, 880), (6.8, 739.99), (9.0, 1174.66)]:
            place(out, bell(frequency, 2.5, 1.9), at, .018)
    elif name == "research_loop":
        out += .003 * air(rng, duration, 240, 1500)
        for i, at in enumerate(np.arange(.20, duration - .1, .77)):
            place(out, wood(rng, 510 if i % 2 else 620, .055), at, .026)
        for at in [1.0, 4.2, 7.5]:
            place(out, rustle(rng, .50, 550, 2800), at, .050)
            place(out, rustle(rng, .23, 400, 1800), at + .22, .024)
        for at in [2.0, 2.25, 2.75, 5.3, 5.6, 6.0, 8.6, 9.0]:
            place(out, rustle(rng, .17, 1000, 3400), at, .024)
    elif name == "construction_loop":
        out += .003 * air(rng, duration, 150, 1000)
        for at in [.4, 1.1, 1.8, 5.1, 5.8, 6.5]:
            # Friction grains under a rounded stroke, not an electric saw buzz.
            place(out, rustle(rng, .46, 240, 2100), at, .060)
        for at in [2.9, 3.48, 4.05, 7.7, 8.24]:
            place(out, wood(rng, rng.uniform(130, 185), .26), at, .11)
        for at in [2.25, 6.9, 9.0]:
            place(out, creak(rng, .58, 135), at, .025)
    else:
        raise ValueError(name)
    return out


def one_shot(name, duration, rng, variant):
    out = np.zeros(round(duration * RATE))
    if name == "contribute":
        place(out, wood(rng, 145 + variant * 9, .30), .015, .30)
        place(out, wood(rng, 255, .18), .15, .12)
        coin_cluster(out, rng, .07, 5, .10)
        place(out, rustle(rng, .27, 350, 1900), .03, .065)
    elif name == "build_start":
        place(out, wood(rng, 180, .28), .012, .30)
        place(out, bell(780, .30, 12), .018, .075)
        chord(out, .06, [261.63, 329.63, 392], .84, .25, True)
        for at, frequency in [(.16, 523.25), (.27, 659.25), (.38, 783.99)]:
            place(out, bell(frequency, .48, 6), at, .075)
    elif name == "claim":
        for at, frequency in [(.015, 659.25), (.13, 783.99), (.26, 1046.5)]:
            place(out, bell(frequency, .95, 4.5), at, .22)
        chord(out, .025, [261.63, 329.63, 392], 1.15, .10)
    elif name in ["tier_up", "found"]:
        if name == "tier_up":
            notes = [(0.02, 523.25), (.20, 659.25), (.38, 783.99), (.66, 1046.5), (.89, 1318.5)]
            base, swell = [130.81, 196, 261.63, 329.63], 2.60
        else:
            notes = [(.02, 392), (.24, 523.25), (.48, 659.25), (.72, 783.99)]
            base, swell = [130.81, 196, 261.63], 1.94
        chord(out, .015, base, swell, .28, True)
        for at, frequency in notes:
            place(out, bell(frequency, min(1.7, duration - at), 2.8), at, .19)
            place(out, bell(frequency * 2, .75, 6), at + .07, .025)
        place(out, rustle(rng, duration * .85, 900, 4000), .08, .022)
    elif name in ["craft_start", "collect"]:
        frequency = (640 if name == "craft_start" else 880) * (1 + .018 * (variant - 1))
        place(out, wood(rng, 290, .15), .008, .16)
        place(out, bell(frequency, duration - .02, 12), .014, .19)
        if name == "collect":
            place(out, bell(frequency * 1.5, .36, 9), .10, .14)
    elif name == "infuse":
        t = timeline(.9)
        phase = TAU * np.cumsum(160 + 340 * (t / .9) ** 1.5) / RATE
        whoosh = (.10 * np.sin(phase) + .075 * air(rng, .9, 180, 2600))
        place(out, whoosh * np.sin(np.pi * t / .9) ** 1.5, .005)
        for frequency, level in [(587.33, .25), (880, .10), (1174.66, .05)]:
            place(out, bell(frequency, .93, 4), .56, level)
        chord(out, .4, [146.83, 220, 293.66], 1.08, .12)
    elif name == "cosmetic":
        place(out, rustle(rng, .37, 400, 2800), .01, .16)
        for at, frequency in [(.17, 1174.66), (.24, 1568), (.32, 1760)]:
            place(out, bell(frequency, .30, 12), at, .065)
    elif name in ["chest_open", "chest_close"]:
        opening = name == "chest_open"
        place(out, creak(rng, .61 if opening else .34, 145 if opening else 125), .01, .14)
        place(out, wood(rng, 110, .24), .56 if opening else .29, .20 if opening else .36)
        place(out, wood(rng, 420, .10), .03 if opening else .33, .08)
    elif name == "door_open":
        # The latch lifts, then a long low creak as the heavy leaves swing.
        place(out, bell(1650, .07, 70), .01, .06)
        place(out, wood(rng, 420, .08), .012, .12)
        place(out, creak(rng, .78, 118), .09, .17)
        place(out, rustle(rng, .5, 250, 1400), .2, .03)
    elif name == "door_close":
        # A short creak, the thud of oak on the frame, the latch dropping.
        place(out, creak(rng, .26, 132), .0, .12)
        place(out, wood(rng, 82, .34), .24, .55)
        place(out, wood(rng, 160, .20), .245, .18)
        place(out, bell(1500, .09, 60), .31, .07)
    elif name == "gate_open":
        place(out, bell(2100, .06, 80), .01, .05)
        place(out, creak(rng, .62, 185), .05, .13)
    elif name == "gate_close":
        place(out, creak(rng, .22, 200), .0, .10)
        place(out, wood(rng, 260, .18), .21, .30)
        place(out, bell(1900, .08, 70), .25, .06)
    elif name == "hatch":
        # Three little cracks, the shell falling open, a bright chirp of welcome.
        for at, f in [(.02, 1250), (.26, 1400), (.46, 1180)]:
            place(out, wood(rng, f, .07), at, .22)
            place(out, rustle(rng, .08, 1500, 4500), at, .05)
        place(out, rustle(rng, .3, 700, 3200), .62, .10)
        place(out, wood(rng, 640, .12), .64, .14)
        for at, f in [(.80, 1318.5), (.92, 1568), (1.04, 2093)]:
            place(out, bell(f, .5, 7), at, .12)
        chord(out, .78, [523.25, 659.25, 783.99], .8, .07, True)
    elif name == "coins":
        coin_cluster(out, rng, .008, 7, .12)
        place(out, wood(rng, 310, .16), .02, .055)
    elif name == "map_open":
        place(out, rustle(rng, .64, 450, 2600), .01, .13)
        place(out, rustle(rng, .26, 750, 3000), .11, .065)
        chord(out, .04, [261.63, 392, 523.25], .78, .12, True)
        place(out, bell(1046.5, .42, 10), .32, .025)
    elif name == "map_hover":
        place(out, bell(1450 + variant * 85, .09, 65), .002, .10)
        place(out, rustle(rng, .055, 1000, 3600), .002, .065)
    else:
        raise ValueError(name)
    return out


def finish(signal, looping):
    signal = band(signal)
    if looping:
        n = round(SEAM * RATE)
        angle = np.linspace(0, np.pi / 2, n)
        seam = signal[-n:] * np.cos(angle) + signal[:n] * np.sin(angle)
        # Rotate the overlap to the front. Both joins follow adjacent samples
        # from the source; there is no fade to silence once per loop.
        signal = np.concatenate((seam, signal[n:-n]))
    else:
        signal *= envelope(np.arange(len(signal)) / RATE, len(signal) / RATE, .008, .035)
    source_peak = float(np.max(np.abs(signal)))
    peak_db = -3 if looping else -2
    gain = 10 ** (peak_db / 20) / max(source_peak, 1e-9)
    return np.rint(signal * gain * 32767).astype("<i2"), 20 * np.log10(gain)


def registration(event, paths):
    _, gain, bus, _ = SPECS[event]
    looping = event.endswith("_loop")
    entry = dict(paths=paths, gain_db=gain, pitch_variance=0 if looping else .015,
                 positional=looping or bus == "SFX", loop=looping, bus=bus)
    if looping:
        entry.update(max_distance=12.0, full_distance=2.0, fade=.8)
    if event in ["fellowship.claim", "fellowship.tier_up", "fellowship.found", "fellowship.infuse"]:
        entry["pitch_variance"] = 0
    return entry


def build():
    OUT.mkdir(parents=True, exist_ok=True)
    entries, stats = {}, []
    for event, (duration, _, _, variants) in SPECS.items():
        name = event.split(".", 1)[1]
        looping = event.endswith("_loop")
        paths = []
        for variant in range(variants):
            seed = int.from_bytes(hashlib.sha256(f"{event}:{variant}:v1".encode()).digest()[:8], "little")
            rng = np.random.default_rng(seed)
            raw_duration = duration + (SEAM if looping else 0)
            signal = (loop_sound(name, raw_duration, rng) if looping
                      else one_shot(name, duration, rng, variant))
            pcm, gain = finish(signal, looping)
            path = OUT / (name + (f"_{variant + 1}" if variants > 1 else "") + ".wav")
            with wave.open(str(path), "wb") as stream:
                stream.setnchannels(1)
                stream.setsampwidth(2)
                stream.setframerate(RATE)
                stream.writeframes(pcm.tobytes())
            relative = path.relative_to(ROOT).as_posix()
            paths.append("res://" + relative)
            stats.append(dict(source="procedural:build_fellowship_sounds.py/" + path.stem,
                              output=relative, input_duration_s=raw_duration, leading_trim_s=0,
                              output_duration_s=len(pcm) / RATE, input_channels=1, output_channels=1,
                              gain_applied_db=round(float(gain), 3), codec="pcm_s16le",
                              loop_crossfade_s=SEAM if looping else 0))
        entries[event] = registration(event, paths)
    # Re-read immediately before merging: never rebuild or discard other audio.
    manifest = json.loads(MANIFEST.read_text())
    manifest["events"].update(entries)
    manifest["process_stats"] = [s for s in manifest["process_stats"]
                                 if not s.get("output", "").startswith("assets/audio/fellowship/")] + stats
    manifest["processing"]["fellowship"] = (
        "Original deterministic numpy synthesis, no samples; mono 48 kHz PCM; 35 Hz high-pass / "
        "7.2 kHz low-pass; one-shots -2 dBFS peak with 8/35 ms protection; loops -3 dBFS peak, "
        "80 ms equal-power tail/head overlap and rotation; quiet manifest mix gains; "
        "facility Ambience loops full at 2 m, fading to silence at 12 m.")
    MANIFEST.write_text(json.dumps(manifest, indent=2) + "\n")
    print(f"Built {len(stats)} fellowship/travel files for {len(entries)} events in {OUT}")
    check()


def check():
    """Check meaningful delivery constraints, including the actual loop wrap."""
    manifest = json.loads(MANIFEST.read_text())
    files = 0
    for event, (duration, gain, bus, variants) in SPECS.items():
        entry = manifest["events"][event]
        assert entry == registration(event, entry["paths"]), f"Registration mismatch: {event}"
        assert len(entry["paths"]) == variants
        looping = event.endswith("_loop")
        for resource in entry["paths"]:
            path = ROOT / resource.removeprefix("res://")
            with wave.open(str(path), "rb") as stream:
                assert (stream.getnchannels(), stream.getsampwidth(), stream.getframerate()) == (1, 2, RATE)
                pcm = np.frombuffer(stream.readframes(stream.getnframes()), dtype="<i2").astype(float) / 32767
            assert abs(len(pcm) / RATE - duration) < 1 / RATE
            assert np.isfinite(pcm).all()
            peak = np.max(np.abs(pcm))
            assert abs(20 * np.log10(peak) - (-3 if looping else -2)) < .01
            assert np.sqrt(np.mean(pcm ** 2)) > .005, f"Silent asset: {path}"
            if looping:
                assert 6 <= duration <= 12
                # The wrap must be no sharper than an ordinary adjacent sample.
                assert abs(pcm[0] - pcm[-1]) <= np.max(np.abs(np.diff(pcm))) + 1 / 32767
                window = round(.04 * RATE)
                seam_rms = np.sqrt(np.mean(np.concatenate((pcm[-window:], pcm[:window])) ** 2))
                assert seam_rms > np.sqrt(np.mean(pcm ** 2)) * .10, f"Silent loop seam: {path}"
            else:
                assert abs(pcm[0]) < 1e-4 and abs(pcm[-1]) < 1e-4
            files += 1
    print(f"FELLOWSHIP PCM CHECK: PASS / {files} files, {len(SPECS)} events")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Validate existing assets without writing")
    args = parser.parse_args()
    check() if args.check else build()
