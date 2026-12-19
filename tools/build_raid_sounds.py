#!/usr/bin/env python3
"""Raid sounds (docs/RAIDS.md): chest reveals by rarity, wards going out, a place waking.

Deterministic numpy synthesis with no samples, built on the fellowship sound helpers
(tools/build_fellowship_sounds.py). Writes assets/audio/raids/ and registers the events
in assets/audio/manifest.json without touching any other entry. Run from anywhere:
    python3 tools/build_raid_sounds.py
"""
from __future__ import annotations

import hashlib
import json
import sys
import wave
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_fellowship_sounds as fs  # noqa: E402

ROOT = fs.ROOT
OUT = ROOT / "assets/audio/raids"
RATE = fs.RATE
TAU = fs.TAU
# duration, gain dB, bus
SPECS = {
    "raid.reveal_common": (0.42, -15, "UI"),
    "raid.reveal_fine": (0.62, -14, "UI"),
    "raid.reveal_rare": (0.95, -13, "UI"),
    "raid.reveal_epic": (1.45, -12, "UI"),
    "raid.reveal_legendary": (2.40, -11, "UI"),
    "raid.unlock": (0.70, -12, "SFX"),
    "raid.ward_out": (0.95, -12, "SFX"),
    "raid.wake": (2.60, -10, "UI"),
}
# A minor pentatonic around A, so every reveal sits in the same key.
NOTE = {"a3": 220.0, "c4": 261.63, "d4": 293.66, "e4": 329.63, "g4": 392.0, "a4": 440.0,
        "c5": 523.25, "d5": 587.33, "e5": 659.25, "g5": 783.99, "a5": 880.0, "c6": 1046.5, "e6": 1318.5}


def shimmer(rng, duration, level=1.0, low=3500, high=7000):
    t = fs.timeline(duration)
    return fs.air(rng, duration, low, high) * np.exp(-t * 3.0) * level * fs.envelope(t, duration, .05, .3)


def sound(name, duration, rng):
    out = np.zeros(len(fs.timeline(duration)))
    if name == "reveal_common":
        fs.place(out, fs.wood(rng, 260, .16), 0, .7)
        fs.place(out, fs.bell(NOTE["e5"], .36, 9), .02, .35)
    elif name == "reveal_fine":
        fs.place(out, fs.wood(rng, 300, .14), 0, .4)
        fs.place(out, fs.bell(NOTE["e5"], .5, 6), .0, .55)
        fs.place(out, fs.bell(NOTE["a5"], .5, 6), .09, .5)
    elif name == "reveal_rare":
        for i, n in enumerate(["e5", "a5", "c6"]):
            fs.place(out, fs.bell(NOTE[n], .8, 4.2), i * .075, .55)
        fs.place(out, shimmer(rng, .9, .12), .05)
        fs.chord(out, 0, [NOTE["a3"], NOTE["e4"]], .9, .25)
    elif name == "reveal_epic":
        for i, n in enumerate(["a4", "c5", "e5", "a5", "c6"]):
            fs.place(out, fs.bell(NOTE[n], 1.1, 3.2), i * .07, .5)
        fs.chord(out, 0, [NOTE["a3"], NOTE["c4"], NOTE["e4"], NOTE["a4"]], 1.4, .45, rise=True)
        fs.place(out, shimmer(rng, 1.3, .18), .1)
    elif name == "reveal_legendary":
        t = fs.timeline(.9)
        boom = np.sin(TAU * 55 * t * (1 - .2 * t)) * np.exp(-t * 4.5) * fs.envelope(t, .9, .005, .2)
        fs.place(out, boom, 0, .9)
        fs.place(out, fs.bell(NOTE["a4"], 2.2, 1.4), 0, .8)
        fs.place(out, fs.bell(NOTE["e5"], 2.0, 1.6), .02, .5)
        for i, n in enumerate(["a5", "c6", "e6", "a5", "e6"]):
            fs.place(out, fs.bell(NOTE[n], .9, 3.0), .25 + i * .09, .35)
        fs.chord(out, .1, [NOTE["a3"], NOTE["e4"], NOTE["a4"], NOTE["c5"], NOTE["e5"]], 2.2, .5, rise=True)
        fs.place(out, shimmer(rng, 2.2, .25), .2)
    elif name == "unlock":
        fs.place(out, fs.wood(rng, 900, .05), 0, .5)
        fs.place(out, fs.wood(rng, 1200, .04), .12, .45)
        fs.place(out, fs.wood(rng, 140, .25), .3, .9)
        fs.place(out, fs.bell(1650, .3, 12), .3, .2)
    elif name == "ward_out":
        t = fs.timeline(duration)
        hiss = fs.air(rng, duration, 1800, 6500) * np.exp(-t * 3.2) * fs.envelope(t, duration, .02, .3)
        fs.place(out, hiss, 0, .45)
        whoosh = fs.air(rng, .6, 250, 1400) * np.sin(np.pi * fs.timeline(.6) / .6) ** 2
        fs.place(out, whoosh, 0, .5)
        fs.place(out, fs.bell(NOTE["e4"], .8, 3.5) * np.linspace(1, .2, len(fs.timeline(.8))), .05, .25)
    elif name == "wake":
        t = fs.timeline(duration)
        drone = np.zeros(len(t))
        for f, lv in [(55, 1), (82.4, .55), (110, .35), (116.5, .25)]:
            drone += lv * np.sin(TAU * f * t + .3 * np.sin(TAU * 3 * t))
        drone *= np.minimum(1, t / .9) * np.exp(-np.maximum(0, t - 1.4) * 2.2)
        fs.place(out, drone, 0, .55)
        for beat in [.0, .42, 1.1, 1.52]:
            bt = fs.timeline(.3)
            thump = np.sin(TAU * 60 * bt * (1 - .5 * bt)) * np.exp(-bt * 16)
            fs.place(out, thump, beat, .9)
        fs.place(out, fs.air(rng, duration, 300, 1600) * np.minimum(1, t / 1.2) * .18 * np.exp(-np.maximum(0, t - 1.6) * 3), 0)
    else:
        raise ValueError(name)
    return out


def build():
    OUT.mkdir(parents=True, exist_ok=True)
    entries, stats = {}, []
    for event, (duration, gain_db, bus) in SPECS.items():
        name = event.split(".", 1)[1]
        seed = int.from_bytes(hashlib.sha256(f"{event}:v1".encode()).digest()[:8], "little")
        signal = sound(name, duration, np.random.default_rng(seed))
        pcm, gain = fs.finish(signal, False)
        path = OUT / (name + ".wav")
        with wave.open(str(path), "wb") as stream:
            stream.setnchannels(1)
            stream.setsampwidth(2)
            stream.setframerate(RATE)
            stream.writeframes(pcm.tobytes())
        relative = path.relative_to(ROOT).as_posix()
        entries[event] = dict(paths=["res://" + relative], gain_db=gain_db, pitch_variance=0,
                              positional=bus == "SFX", loop=False, bus=bus)
        stats.append(dict(source="procedural:build_raid_sounds.py/" + path.stem, output=relative,
                          input_duration_s=duration, leading_trim_s=0, output_duration_s=len(pcm) / RATE,
                          input_channels=1, output_channels=1, gain_applied_db=round(float(gain), 3),
                          codec="pcm_s16le", loop_crossfade_s=0))
    manifest = json.loads(fs.MANIFEST.read_text())
    manifest["events"].update(entries)
    manifest["process_stats"] = [s for s in manifest["process_stats"]
                                 if not s.get("output", "").startswith("assets/audio/raids/")] + stats
    manifest["processing"]["raids"] = "Original deterministic numpy synthesis, no samples, as the fellowship cues."
    fs.MANIFEST.write_text(json.dumps(manifest, indent=2) + "\n")
    print(f"Built {len(stats)} raid sounds in {OUT}")


if __name__ == "__main__":
    build()
