#!/usr/bin/env python3
"""Grade the launch cinematic's layered intro plates to their reference renders.

The layers in assets/ui/boot/intro were painted apart from the flat reference
renders, and came out darker and flatter. For each plate this composites its
four layers (sky, far, mid, near) as the game stacks them at travel 0, matches
its brightness histogram to the reference render (a curve on luminance, so
hues stay put), then evens out the colour balance, and bakes the same grade
into every layer: the stacked plate gets the render's exposure without any
grade in the shader (boot_plate.gdshader `lift` stays 1).

    python3 tools/grade_intro_plates.py ~/Desktop/void_intro_images

The reference folder holds <n>_<plate>.png (1_wanderer.png, 3_heart.png...).
Plates without a usable reference (smaller than 640 px wide) are left alone.
Run it once on the original layers: grading twice compounds.
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image

INTRO = Path(__file__).resolve().parent.parent / "assets/ui/boot/intro"
LAYERS = ["0_sky", "1_far", "2_mid", "3_near"]
WORK = (960, 540)


def composite(plate: str) -> np.ndarray:
    out = None
    for layer in LAYERS:
        rgba = np.asarray(Image.open(INTRO / f"{plate}_{layer}.webp").convert("RGBA").resize(WORK, Image.LANCZOS), dtype=np.float64) / 255.0
        rgb, alpha = rgba[..., :3], rgba[..., 3:]
        out = rgb if out is None else out * (1.0 - alpha) + rgb * alpha
    return out


LUMA = np.array([0.2126, 0.7152, 0.0722])


def curve(source: np.ndarray, target: np.ndarray) -> np.ndarray:
    """256-entry lookup taking source's brightness distribution onto target's."""
    src = np.clip(np.round(source * 255.0), 0, 255).astype(int).ravel()
    src_cdf = np.cumsum(np.bincount(src, minlength=256)) / src.size
    ref = np.sort(target.ravel())
    lut = np.interp(src_cdf, np.linspace(0.0, 1.0, ref.size), ref) * 255.0
    # Smooth and keep it rising: no banding or reversed tones.
    lut = np.convolve(np.pad(lut, 4, mode="edge"), np.ones(9) / 9.0, mode="valid")
    lut = np.maximum.accumulate(lut)
    lut[0] = min(lut[0], 2.0)
    return np.clip(lut, 0, 255)


def grade(rgb: np.ndarray, lut: np.ndarray, balance: np.ndarray) -> np.ndarray:
    """Scale each pixel to its curved brightness, then tint by `balance`."""
    luma = rgb @ LUMA
    lifted = np.interp(luma * 255.0, np.arange(256), lut) / 255.0
    return np.clip(rgb * (lifted / np.maximum(luma, 1.0 / 255.0))[..., None] * balance, 0.0, 1.0)


def main() -> None:
    refs = Path(sys.argv[1]).expanduser() if len(sys.argv) > 1 else Path.home() / "Desktop/void_intro_images"
    for path in sorted(refs.glob("*_*.png")):
        plate = path.stem.split("_", 1)[1]
        if not (INTRO / f"{plate}_0_sky.webp").exists(): continue
        ref = Image.open(path).convert("RGB")
        if ref.width < 640:
            print(f"{plate}: reference too small ({ref.width} px), left alone")
            continue
        target = np.asarray(ref.resize(WORK, Image.LANCZOS), dtype=np.float64) / 255.0
        stacked = composite(plate)
        lut = curve(stacked @ LUMA, target @ LUMA)
        graded_stack = grade(stacked, lut, np.ones(3))
        # Half way toward the render's average colour: warmth, not a cast.
        balance = np.sqrt(target.mean((0, 1)) / np.maximum(graded_stack.mean((0, 1)), 1e-4) / ((target @ LUMA).mean() / max((graded_stack @ LUMA).mean(), 1e-4)))
        for layer in LAYERS:
            file = INTRO / f"{plate}_{layer}.webp"
            image = Image.open(file)
            has_alpha = image.mode == "RGBA"
            rgba = np.asarray(image.convert("RGBA")).copy()
            rgba[..., :3] = np.clip(np.round(grade(rgba[..., :3] / 255.0, lut, balance) * 255.0), 0, 255).astype(np.uint8)
            graded = Image.fromarray(rgba, "RGBA")
            if not has_alpha: graded = graded.convert("RGB")
            graded.save(file, "WEBP", quality=92, alpha_quality=100, method=6)
        print(f"{plate}: mean {stacked.mean():.3f} -> reference {target.mean():.3f}")


if __name__ == "__main__":
    main()
