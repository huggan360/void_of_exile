#!/usr/bin/env python3
"""Draw the fellowship's 8x8 items, then render an eight-times contact sheet.

Pillow only. Each character in a pattern is a palette index, '.' is transparent.
Boss sigils are individually authored; the shared silver bead rim ties them to
lesser essence wisps while their cores use each boss's own encounter colour.
"""
from pathlib import Path
import json
from PIL import Image, ImageColor, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
TEXTURES = ROOT / "items/textures"
OUTLINE = "201b29"


def draw(pattern, colors):
    rows = pattern.split("/")
    assert len(rows) == 8 and all(len(row) == 8 for row in rows), pattern
    image = Image.new("RGBA", (8, 8))
    palette = {str(i): ImageColor.getrgb("#" + c) + (255,) for i, c in enumerate(colors)}
    for y, row in enumerate(rows):
        for x, pixel in enumerate(row):
            if pixel != ".":
                image.putpixel((x, y), palette[pixel])
    return image


# Dark outlines, flat facets, one or two specular pixels; no smoothing.
MATERIALS = {
    "M_herb": ("......0./....0020/...02320/..023200/.023200./..020.../...20.../...0....", [OUTLINE,"31573b","62a94a","b4e56a"]),
    "M_mushroom": ("..0000../.012210./01333210/02212220/.000000./...330../..0330../..0000..", [OUTLINE,"69415d","c078ad","c0f6da"]),
    "M_wood": ("......../.00000../0122220./02333320/02212220/.0122120/..011100/...0000.", [OUTLINE,"503528","8b5a38","d0a36b"]),
    "M_ore": ("......../...000../.001120./01332210/02312120/01222110/.011110./..0000..", [OUTLINE,"4f535d","858c9c","ccd5df"]),
    "M_crystal": ("...00.../..0230../..02310./.0233210/.0232110/..02210./...010../....0...", [OUTLINE,"386a82","65bad4","c4f5ff"]),
    "M_gem": ("......../..0000../.0233210/02323210/01222110/.012110./..0110../...00...", [OUTLINE,"5c387e","a969c9","f1b6ed"]),
    "M_bone": (".....00./.00.0230/02300220/0223320./.02320../.032200./02302300/.00.00..", [OUTLINE,"8f8271","c1bba1","f0ebd4"]),
    "M_hide": (".00..00./01200210/02322320/.023320./.022210./02321210/02100120/.00..00.", [OUTLINE,"623a30","9b6041","db9d63"]),
    "M_dust": ("..0..0../...22.../..0000../...110../..02320./.0233210/.0222110/..00000.", [OUTLINE,"63527a","b395d2","ede0ff"]),
    "M_seed": ("......../....00../...0230./..023210/.0232210/.022110./..0110../...00...", [OUTLINE,"614932","a8793e","e2c76e"]),
    "M_fragment": ("..000.../.02210../0232310./02233110/.0232110/.022110./..0110../...00...", [OUTLINE,"484a5d","9296a2","8ef1ca"]),
    "M_plank": (".....00./...00230/.0023320/02333210/02321200/012100../.000..../........", [OUTLINE,"5b3829","a67141","dcaf72"]),
    "M_ingot": ("......../...0000./..023330/.0233320/02333210/02221110/.011110./..0000..", [OUTLINE,"454854","8d96a3","dae2e8"]),
    "M_prism": ("...00.../..0330../.032230./03222230/01222110/.012110./..0110../...00...", [OUTLINE,"356f74","7bd6c2","e4fff5"]),
    "M_arcane": ("..0..0../...33.../..0000../..0330../..0230../.0233210/.0232110/..00000.", [OUTLINE,"514076","a478e4","b8ffdc"]),
    "M_leather": ("......../..00000./.0233320/.0232120/02322110/0221100./01100.../.00.....", [OUTLINE,"563a33","9e6949","d9aa72"]),
    "M_moonpetal": ("...00.../.002200./02333320/.023320./02333320/.002200./...210../...00...", [OUTLINE,"677f82","b3cde4","f5fff0"]),
    "M_spectral_silk": (".0....0./.023320./02322320/.023320./02322320/.023320./.0....0./........", [OUTLINE,"514b71","a6b0ce","ddfff2"]),
    "M_whisperwood": (".....00./.0000230/01222210/02323320/02212220/.0122120/..011100/...0000.", [OUTLINE,"3b4751","829a93","c8f4dc"]),
    "M_runeforged_steel": ("...00.../..0330../.002200./.0233320/02323210/02232110/.011110./..0000..", [OUTLINE,"454956","7894af","b6fff1"]),
    "M_ancient_bone": ("...0..0./..0030../...110../..03320./.0233320/.0223210/..01110./...000..", [OUTLINE,"746568","bfb295","f6ead0"]),
    "M_astral_shard": (".0..0.../..0030../...0330./..023210/.0233310/..02310./.0.010../....0..0", [OUTLINE,"5a4386","b38bdd","f7efb3"]),
    "F_pet_treat": ("......../.00..00./02300230/02233220/.023320./02300230/.00..00./........", [OUTLINE,"6e422b","b88043","e6bc76"]),
    "F_pet_feast": ("......../..0000../.0233310/02323210/01222110/02222220/.011110./..0000..", [OUTLINE,"634036","a96540","e5b064"]),
}
FAMILIES = {"fungal":"81dec2","verdant":"8ad65a","ember":"ff853a","frost":"a2e8ff","tide":"55c7e9",
            "sand":"eac57b","shadow":"a779d5","storm":"8bafff","stone":"a4b5b8","holy":"fff0ae",
            "void":"c686ef","astral":"bca8ff","bone":"ded4b6","beast":"c79565"}
POTIONS = {"regen":"f26d86","focus":"f2c743","swift":"79d97a","pet":"dd8dcb",
           "might":"f08d48","ward":"83b9de","fortune":"b3e875"}
# Every boss has its own eight-row sigil. Dark glass surround and an independently
# placed glint are added below; 2/3 are the body and white-hot core.
BOSSES = {
    "blue_dragon": ("609bea", "..2..2../.232232./.223322./..2332../.232232./.2.22.2./...22.../..2..2.."),
    "thornmaw_bloom": ("ff8c40", "..2..2../.232232./22333322/.233332./.223322./...22.../..2222../...22..."),
    "mad_farmer": ("d9b052", "..222.../.23332../.2..32../....32../...32.../..32..../.32...../.2......"),
    "rimeheart_prism": ("a7efff", "...2..../..232.../.22322../2233322./.23332../..232.../...2..../........"),
    "vharok": ("ff693d", ".2....2./.22..22./.232232./..2332../..2222../.223322./...22.../..2..2.."),
    "scarab_regent": ("edcb55", "..2..2../.223322./2.2332.2/.233332./2.2332.2/.223322./..2..2../...22..."),
    "hollow_crown": ("b688f3", ".2.22.2./.232232./.233332./..2222../..2332../..2..2../...22.../...22..."),
    "castle_knight": ("dfe6f2", "..2222../.233332./.232232./.232232./.233332./..2332../...22.../........"),
    "castle_champion": ("ff8a3a", "..2222../.233332./.232232./22333322/.22..22./.233332./..2332../..2222.."),
    "hollow_king": ("dfc9ed", ".2.22.2./.233332./.232232./..2222../.233332./..2332../..2332../.22..22."),
    "goblin_king": ("8ecf50", ".2.22.2./.232232./22233222/.223322./..2332../.223322./...22.../........"),
    "gilded_vizier": ("f6cc63", "...22.../..2332../.232232./22333322/.232232./..2332../...22.../..2222.."),
    "magma_warden": ("ff802c", "....2.../...32.../.2.332../.232332./.233332./.223322./..2322../...22..."),
    "pyre_ent": ("ff6b35", "...22.../..2332../.233332./22333322/...22.../.232232./..2332../.22..22."),
    "abyssal_siren": ("57c7eb", "..2222../.232232./22333322/23233232/.233332./..2332../...22.../..2222.."),
    "drowned_cantor": ("679bff", "...22.../..2332../..2332../.233332./.232232./22333322/...22.../...33..."),
    "void_empress": ("bf73f0", "..2..2../.22..22./.232232./..2332../.232232./..2332../.233332./22333322"),
    "mother_mycora": ("ffc04a", "..2222../.233332./22322322/23333332/.222222./...33.../..2332../.222222."),
    "captain_saltmourn": ("4fd4bd", "...22.../..2332../...22.../.223322./2..22..2/23.22.32/.233332./..2222.."),
    "ixalith": ("6af0a0", "..2222../.233332./.22..32./...2332./..2332../.2332.../.233332./..2222.."),
    "lantern_shepherd": ("5ff0ff", "...22.../..2..2../.222222./.233332./.232232./.233332./.222222./...22..."),
    "jarl_hrimvald": ("6ad0ff", "...22.../.22232../.233332./.233232./..2.22../...22.../...22.../...22..."),
    "solenne": ("fff0c0", "..2..2../...22.../..2332../.232232./22333322/.232232./..2332../...22..."),
    "choirless_seraph": ("c070ff", ".2....2./232..232/23322332/.233332./..2332../..2332../.22..22./........"),
    "oblivara": ("ffd77a", "2..22..2/.223322./.23..32./23.33.32/23.33.32/.23..32./.223322./2..22..2"),
    "queen_briarrose": ("ff6eb4", "...22.../.223322./.233332./22322322/.233332./..2332../...22.../..22...."),
    "amber_colossus": ("ffb84a", "...22.../..2332../..2332../.233332./.232232./.233332./..2332../.222222."),
    "selenarch": ("7dff6a", "..222.../.233..../2332..../232...../232...../2332..../.233..../..222..."),
    "brood_matriarch": ("ff5fd2", ".2....2./2.2332.2/.223322./22333322/..2332../.223322./2..22..2/.2....2."),
    "stormeye_tyrant": ("9ab0ff", "...22.../.222222./22333322/23222232/23333332/22333322/.222222./..2..2.."),
    "veil_herald": ("96beff", "..2222../.233332./.232232./.22..22./.233332./..2..2../..2332../...22..."),
    "ysolde": ("c01830", ".222222./.233332./.232232./..2332../...22.../...22.../..2332../.222222."),
    "orsolt": ("b070ff", ".22222../2333332./.232232./.233332./.232232./.233332./..233332/...2222."),
    "aurik": ("ffc84a", "..2222../.233332./22322322/23233232/23233232/22322322/.233332./..2222.."),
    "ilvane": ("fff0b0", "...22.../..2332../.222222./..2332../.233332./..2332../..2332../...22..."),
    "brannoc": ("c03030", "...22.../..23332./..23232./..23332./...22.../...22.../..2332../.222222."),
    "veyl": ("ffd060", "...22.../.223322./.233332./22333322/.223322./..2332../.232232./2..22..2"),
    "azuryth": ("5ab0ff", ".2.22.2./..2332../.232232./.233332./..2332../.232232./2.2332.2/..2..2.."),
    "hrimgard": ("9ad8ff", "..2222../.233332./22322322/23233232/.233332./..2332../.22..22./2......2"),
    "morthax": ("ff7a2a", ".2....2./.232232./.233332./22333322/.232232./.222222./..2332../...22..."),
    "sekhara": ("ffd060", "...22.../..2332../.233332./22333322/.233332./..2332../...22.../.2.22.2."),
    "noctra": ("c070ff", "....222./..22332./.23332../.23..2../...22.../..22..../.22...../22......"),
    "howlmother": ("c8e0ff", ".2....2./.232232./22333322/.232232./..2332../...22.../..2332../.22..22."),
    "wickerfell": ("ffb04a", "...22.../.223322./.232232./22333322/...22.../.223322./..2332../.22..22."),
    "kaldrith": ("c070ff", ".2.22.2./.233332./..2332../.233332./22322322/.233332./..2332../.222222."),
    "asharu": ("ffd060", "..2222../.233332./22322322/23333332/.233332./..2..2../..2332../...22..."),
    "aldamar": ("b070ff", "...22.../.222222./.233332./.232232./.233332./..2332../..2332../.222222."),
    "vesperine": ("c8e0ff", "..222.../.23322../2332.22./232...2./232...../2332.22./.23322../..222..."),
    "malverne": ("ff7a2a", "..2222../.233332./.232232./..2332../.223322./22333322/...22.../..2..2.."),
    "ostrael": ("c070ff", ".2....2./.22..22./.233332./.232232./.23.232./.233.32./..2.32../.222222."),
    "ankhara": ("ffd060", "...22.../.223322./22333322/23233232/.233332./..2332../.232232./2......2"),
    "nhul": ("8a4aff", ".222222./.233332./.232232./.233332./2.2332.2/.232232./2.2..2.2/.2....2."),
}


def ramp(hex_color):
    rgb = ImageColor.getrgb("#" + hex_color)
    dark = tuple(round(v * 0.48) for v in rgb)
    light = tuple(round(v * 0.45 + 255 * 0.55) for v in rgb)
    return [OUTLINE, ''.join(f'{v:02x}' for v in dark), hex_color,
            ''.join(f'{v:02x}' for v in light), "f4fff2"]


def boss_icon(color, pattern):
    source = draw(pattern, ramp(color))
    result = Image.new("RGBA", (8, 8))
    # One dark pixel around the core silhouette, clipped to the native canvas.
    for y in range(8):
        for x in range(8):
            if source.getpixel((x, y))[3]:
                for dx, dy in [(0, -1), (-1, 0), (1, 0), (0, 1)]:
                    if 0 <= x + dx < 8 and 0 <= y + dy < 8:
                        result.putpixel((x + dx, y + dy), (*ImageColor.getrgb('#' + OUTLINE), 255))
    result.alpha_composite(source)
    # Core goes nearly white and the isolated upper right glint reads as spirit light.
    points = [(x, y) for y in range(8) for x in range(8) if pattern.split('/')[y][x] == '3']
    if points:
        result.putpixel(points[len(points) // 2], (246, 255, 242, 255))
    for point in [(7, 0), (0, 7)]:
        if result.getpixel(point)[3] == 0:
            result.putpixel(point, (229, 244, 249, 255))
            break
    return result


def main():
    catalog = json.loads((ROOT / 'scripts/fellowship/fellowship_catalog.json').read_text())
    icons = {name: draw(pattern, colors) for name, (pattern, colors) in MATERIALS.items()}
    for family in catalog['essences']['families']:
        colors = ramp(FAMILIES[family]) + ['506779', 'b5d5e0']
        icons['E_' + family] = draw('......../...00.../..0560../.056250./.0523250/.0522250/..05500./...00...', colors)
    for kind, color in POTIONS.items():
        colors = ramp(color) + ['9b754e', 'c5e1e4']
        icons['P_' + kind] = draw('..0550../..0660../..0220../.023320./.022220./.022210./.011110./..0000..', colors)
    for boss, (color, pattern) in BOSSES.items():
        icons['EB_' + boss] = boss_icon(color, pattern)
    expected = set(catalog['materials']) | {'E_' + f for f in catalog['essences']['families']} | {'EB_' + b for b in BOSSES}
    assert expected == icons.keys(), expected ^ icons.keys()
    assert len({im.tobytes() for name, im in icons.items() if name.startswith('EB_')}) == len(BOSSES)
    TEXTURES.mkdir(parents=True, exist_ok=True)
    for name, image in icons.items():
        image.save(TEXTURES / (name + '.png'))
    # 8x nearest icons, roomy labels. Rows follow material, potion, lesser, boss groups.
    columns, cell_w, cell_h = 8, 154, 102
    rows = (len(icons) + columns - 1) // columns
    sheet = Image.new('RGB', (columns * cell_w, rows * cell_h), '#292e33')
    painter = ImageDraw.Draw(sheet)
    font = ImageFont.load_default(size=11)
    for index, (name, image) in enumerate(icons.items()):
        x, y = index % columns * cell_w, index // columns * cell_h
        painter.rectangle((x + 1, y + 1, x + cell_w - 3, y + cell_h - 3), fill='#343b40')
        image = image.resize((64, 64), Image.Resampling.NEAREST)
        sheet.paste(image, (x + (cell_w - 64) // 2, y + 5), image)
        label = name if len(name) <= 23 else name[:22] + '\n' + name[22:]
        painter.multiline_text((x + 5, y + 73), label, font=font, fill='#e7eede', spacing=1)
    output = Path('/home/hugo/tmp/fellowship_items_sheet.png')
    sheet.save(output)
    print(f'Wrote {len(icons)} native 8x8 icons and {output}')


if __name__ == '__main__':
    main()
