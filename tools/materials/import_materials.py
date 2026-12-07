#!/usr/bin/env python3
"""Imports the bought material packs (zips on the Desktop) at game sizes.

  python3 tools/materials/import_materials.py [--packs ~/Desktop]

Writes
  assets/materials/terrain/terrain_albedo.png  every terrain layer stacked
      vertically (512 x 512 each): RGB albedo, A roughness. Imported as a
      Texture2DArray (surface_terrain.gdshader, SurfaceBlocks.TEXTURED).
  assets/materials/terrain/terrain_normal.png  the same layers' normal maps
      (OpenGL convention, Y up).
  assets/materials/props/<name>_{albedo,normal,orm}.jpg  1024 px sets for
      meshes (WorldMaterials): orm = AO, roughness, metallic.
Layer order is TERRAIN below; SurfaceBlocks.TERRAIN_LAYERS must match.
"""
import io, os, re, sys, zipfile
from PIL import Image, ImageOps

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
PACKS = os.path.expanduser(sys.argv[sys.argv.index("--packs") + 1] if "--packs" in sys.argv else "~/Desktop")
T = 512   # terrain layer size
P = 1024  # prop texture size

# name: (zip, folder inside the zip)
SOURCES = {
    "grass_lush": ("Materisl_PS_01.zip", "Grass 02/"),
    "grass_dry": ("Materisl_PS_01.zip", "Grass 03/"),
    "grass_ground": ("Materials_Ground_Dirt_01.zip", "GroundGrass_01/"),
    "dirt": ("Materials_Ground_Dirt_01.zip", "GroundDirt_03/"),
    "dirt_light": ("Materials_Ground_Dirt_01.zip", "GroundDirt_01/"),
    "mud": ("Materials_Ground_Dirt_01.zip", "GroundMud_01/"),
    "leaves": ("Materials_Tiles_02b.zip", "Ground_Leaves_01/"),
    "gravel": ("Materisl_PS_01.zip", "Ground Peables 01/"),
    "pebbles": ("Materisl_PS_01.zip", "Ground Peables 02/"),
    "cobble": ("Materisl_PS_01.zip", "Ground Stones/"),
    "sidewalk": ("Materisl_PS_01.zip", "Ground Sidewalk 01/"),
    "sidewalk_old": ("Materisl_PS_01.zip", "Ground Sidewalk 02/"),
    "stone_tiles": ("Materials_Stylized_03.zip", "Stylized_19_StoneTiles/"),
    "rock": ("Materisl_PS_01.zip", "Stone 03/"),
    "stone_wall": ("Materials_Ground_Dirt_01.zip", "StoneWall_01/"),
    "sand": ("Materials_Stylized_03.zip", "Stylized_31_Sand01/"),
    "ground_stone": ("Materials_Stylized_03.zip", "Stylized_30_GroundStone/"),
    "planks": ("Materials_WoodAndBricks_01.zip", "Wooden_Floor_01/"),
    "bricks": ("Materials_WoodAndBricks_01.zip", "OldBricks_01/"),
    "marble": ("Materials_Tiles_02b.zip", "Tiles_Decorative_06/"),
    "fan_cobble": ("Materials_MedievalTiles_01.zip", "Medieval_FloorTiles_03/"),
    "gold": ("MetallicPanelsAndGrids_01.zip", "GoldFlowerPattern_01/"),
    "engraved": ("Materials_WoodAndBricks_01.zip", "Stone_EngraveWall_01/"),
    "bark": ("Materisl_PS_01.zip", "Bark 02/"),
    "bronze": ("MetallicPanelsAndGrids_01.zip", "BronzeWall_01/"),
    "bronze_grid": ("MetallicPanelsAndGrids_01.zip", "BronzeGrid_02/"),
    "iron_grid": ("Materials_MetalPack_02.zip", "Metal_Grid_Cross/"),
    "metal_tiles": ("MetallicPanelsAndGrids_01.zip", "MetalTiles_01/"),
    "wood_dark": ("Materials_WoodenFloor_01.zip", "WoodenFloor_03/"),
    "wood_boards": ("Materials_WoodAndBricks_01.zip", "Wooden_Floor_02/"),
    "star_tiles": ("Materials_Tiles_02b.zip", "Tiles_Decorative_10/"),
}
TERRAIN = ["grass_lush", "grass_dry", "grass_ground", "dirt", "dirt_light", "mud", "leaves", "gravel", "pebbles",
           "cobble", "sidewalk", "sidewalk_old", "stone_tiles", "rock", "stone_wall", "sand", "ground_stone",
           "planks", "bricks", "marble", "fan_cobble", "gold", "engraved", "bark"]
PROPS = ["bark", "rock", "stone_wall", "bricks", "planks", "wood_dark", "wood_boards", "bronze", "bronze_grid",
         "iron_grid", "metal_tiles", "gold", "engraved", "marble", "stone_tiles", "star_tiles", "cobble", "fan_cobble"]

KIND = [  # (kind, pattern) checked in order on the lowercase file name
    ("normal_gl", r"normal ?ogl|normalogl|normal_gl"),
    ("normal_dx", r"normal"),
    ("albedo", r"base ?color|basecolor|albedo|diffuse"),
    ("rough", r"roughness"),
    ("gloss", r"gloss"),
    ("ao", r"ambient ?occlusion|_ao\b|_ao\.|ambientocclusion"),
    ("metal", r"metallic"),
]


def maps(name):
    zname, folder = SOURCES[name]
    zf = zipfile.ZipFile(os.path.join(PACKS, zname))
    out = {}
    for n in zf.namelist():
        if folder not in n or n.endswith("/"):
            continue
        low = os.path.basename(n).lower()
        if "normalaor" in low:
            continue
        for kind, pat in KIND:
            if re.search(pat, low):
                if kind not in out:
                    out[kind] = (zf, n)
                break
    return out


def load(entry, size, mode="RGB"):
    zf, n = entry
    im = Image.open(io.BytesIO(zf.read(n)))
    im.draft(mode, (size, size))
    return im.convert(mode).resize((size, size), Image.LANCZOS)


def normal_of(m, size):
    if "normal_gl" in m:
        return load(m["normal_gl"], size)
    im = load(m["normal_dx"], size)  # DirectX: flip green for Godot (OpenGL, Y up)
    r, g, b = im.split()
    return Image.merge("RGB", (r, ImageOps.invert(g), b))


def rough_of(m, size):
    if "rough" in m:
        return load(m["rough"], size, "L")
    if "gloss" in m:
        return ImageOps.invert(load(m["gloss"], size, "L"))
    return Image.new("L", (size, size), 200)


def main():
    tdir = os.path.join(ROOT, "assets", "materials", "terrain")
    pdir = os.path.join(ROOT, "assets", "materials", "props")
    os.makedirs(tdir, exist_ok=True)
    os.makedirs(pdir, exist_ok=True)
    albedo = Image.new("RGBA", (T, T * len(TERRAIN)))
    normal = Image.new("RGB", (T, T * len(TERRAIN)))
    for i, name in enumerate(TERRAIN):
        m = maps(name)
        a = load(m["albedo"], T)
        a.putalpha(rough_of(m, T))
        albedo.paste(a, (0, i * T))
        normal.paste(normal_of(m, T), (0, i * T))
        print("terrain", i, name)
    albedo.save(os.path.join(tdir, "terrain_albedo.png"), optimize=True)
    normal.save(os.path.join(tdir, "terrain_normal.png"), optimize=True)
    for name in PROPS:
        m = maps(name)
        load(m["albedo"], P).save(os.path.join(pdir, name + "_albedo.jpg"), quality=90)
        normal_of(m, P).save(os.path.join(pdir, name + "_normal.jpg"), quality=92)
        ao = load(m["ao"], P, "L") if "ao" in m else Image.new("L", (P, P), 255)
        metal = load(m["metal"], P, "L") if "metal" in m else Image.new("L", (P, P), 0)
        Image.merge("RGB", (ao, rough_of(m, P), metal)).save(os.path.join(pdir, name + "_orm.jpg"), quality=90)
        print("prop", name, sorted(m))


if __name__ == "__main__":
    main()
