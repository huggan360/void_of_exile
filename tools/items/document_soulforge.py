#!/usr/bin/env python3
"""Render the Soulforge reference from the runtime check's actual item report."""
import json
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(Path(__file__).parent))
from make_fellowship_items import MATERIALS

STAT_NAMES = {'hp': 'HP', 'mp': 'MP', 'attack': 'Attack', 'defense': 'Defence', 'dexterity': 'Dexterity',
              'magic': 'Magic', 'speed': 'Speed', 'regeneration': 'Regeneration'}


def stat_text(stats):
    return ', '.join(f'+{amount} {STAT_NAMES[stat]}' for stat, amount in stats.items())


def main():
    report = json.loads(Path('/home/hugo/tmp/fellowship_items_check.json').read_text())
    source = json.loads((ROOT / 'scripts/fellowship/fellowship_catalog.json').read_text())
    lesser = {item['id'].removeprefix('E_'): item['stats'] for item in report['catalogue']
              if item['id'].startswith('E_')}
    lines = ['# Soulforge items', '',
             'Materials, essences and house brews share the fellowship catalogue. This document covers the item, '
             'drop, stat and presentation layer. The house construction and infusion transaction belong to the fellowship system.', '',
             '## Infusion contract', '',
             'An equipped weapon, armor, spell or bonus item can carry one `Item.infusion` essence id. '
             'Reinfusion replaces it. Story items, keys, food, materials, essences and other consumables cannot be infused. '
             'The binding is saved as `inf` in character, vault/bag and network item records. Missing `inf` means no binding. '
             'Unknown or ineligible bindings are discarded on decode. Resource copies retain the binding and stack count. '
             'Stacks with different bindings never merge.', '',
             'Only equipped gear adds infusion stats through `PlayerStats.gear_bonus`. The tooltip shows a green '
             'infusion footer immediately above the Divine set footer; inventory slots show a crisp 16px essence sigil '
             'at the lower right of the 48px item icon. Ingredients have no gear grade badge and cannot be equipped.', '',
             f'Lesser infusions cost {source["essences"]["lesser_count"]} essences, reduced by research savings to a minimum of two. '
             f'Boss infusions cost {source["essences"]["boss_count"]} boss essence. The public API in `Essences` supplies '
             'validation, grades, counts, costs, colours, ids and stats. Costs remain catalogue-driven:', '',
             '| Soulforge grade | Dots |', '| --- | --- |']
    for grade, cost in enumerate(source['essences']['infuse_dots'][1:], 1):
        lines.append(f'| {grade} | {cost:,} |')
    lines += ['', '## Lesser families', '',
              'Normal reward-bearing enemies drop 1-3 lesser essences on approximately one third of kills, '
              'as one public stack in a gray bag. They stack to 16. Bosses drop their unique boss essence instead. '
              'Encounter helpers with no XP or no loot do not create gathering rewards.', '',
              '| Essence id | Infusion stats | Grade |', '| --- | --- | --- |']
    for family in source['essences']['families']:
        grade = 2 if family in ['holy', 'void', 'astral', 'storm'] else 1
        lines.append(f'| `E_{family}` | {stat_text(lesser[family])} | {grade} |')
    lines += ['', 'Dungeon membership takes precedence over individual creature appearance, including each dungeon\'s '
              'ordinary minibosses and the four Hollow Heart wings. Every ordinary enemy definition has one family. '
              'Woods uses fungal for Sporeback and verdant for its other fauna. Verdance uses fungal for Capling and '
              'Moss Glimmer, and verdant for its other creatures. Wandering spirits and their genies use astral. '
              'Shared enemy definitions keep the same family when summoned or encountered elsewhere.', '',
              '| Dungeon | Family |', '| --- | --- | --- |']
    dungeons = {'Theory of Everything': 'void', 'Goblins Cave': 'verdant', 'The Sunken Court': 'sand',
                'Cinder Depths and Encore': 'ember', 'The Azure Grotto and Drowned Spire': 'tide',
                'The Sporewomb': 'fungal', 'Saltbone Wreck': 'tide', 'The Jade Ziggurat': 'verdant',
                'Afterlife': 'shadow', 'Rimewake Barrow': 'frost', 'The Glass Labyrinth': 'astral',
                'The Unlit Cathedral': 'holy', 'The Starless Sepulchre': 'void', 'The Reliquary': 'shadow',
                'The Hollow Heart (all wings)': 'holy', 'Nocturne': 'shadow', 'The Pyre': 'ember',
                'The Fracture': 'stone', 'Drowned Sun': 'sand', 'The Undercroft': 'void'}
    for name, family in dungeons.items():
        lines.append(f'| {name} | {family.capitalize()} |')
    lines += ['', '### Exact ordinary enemy drop list', '',
              'This list includes gods and ordinary minibosses. Zero-reward encounter summons are excluded.']
    for family in source['essences']['families']:
        names = [f'{e["name"]} (`{e["id"]}`)' for e in report['enemies'] if e['family'] == family]
        lines += ['', f'**{family.capitalize()}**: ' + (', '.join(names) if names else 'Reserved for future ordinary enemies.') + '.']
    lines += ['', '## Every boss essence', '',
              f'All {len(report["bosses"])} registered `BossDef` ids below always drop exactly one `EB_<id>` '
              'in shared public gray loot, even when equipment and permanent stat potions roll privately for multiple '
              'contributors. The two castle guardians count even though their original loot tables were empty. '
              'There is one shared essence per kill, rather than one per contributor. Each stacks to 16.', '',
              'Difficulty uses `Loot.BOSS_GRADES` when present. Otherwise solo HP maps to a rating of 4, 5, 6, 7, 8, 9 '
              'or 10 at the 18k, 28k, 40k, 60k, 80k and 120k boundaries. Soulforge grade is the rating divided by two, '
              'rounded up and clamped to 1-5. Infusion stats favour the two strongest cumulative Divine set stats '
              '(HP counted in units of eight, MP in units of five). Ties use the stat key for stable ordering. '
              'Bosses without a Divine set use the encounter roles listed below.', '',
              'Primary points are `min(4, grade + 1)`; secondary points are `max(1, floor(grade / 2))`. '
              'Attack is capped at three points. HP points are worth eight HP; MP points five MP. '
              'This keeps the top infusions near half a G8 bonus item, with physical sets retaining physical stats '
              'and magical sets retaining magical stats. The smallest bosses still improve their family\'s principal stats.', '',
              '| Boss | Essence id | Grade | Infusion stats | Reason |', '| --- | --- | --- | --- | --- |']
    for boss in report['bosses']:
        reason = f'{boss["set"].replace("_", " ")} Divine set priorities' if boss['set'] else 'No Divine set: ' + ' and '.join(STAT_NAMES[s].lower() for s in boss['role']) + ' encounter role'
        lines.append(f'| {boss["name"]} | `EB_{boss["id"]}` | {boss["grade"]} | {stat_text(boss["stats"])} | {reason} |')
    lines += ['', '`EB_mother_mycora` is named **Sporeheart Essence**. Other boss essence names use the actual '
              'bestiary display name followed by Essence (for example Morgrave, Aurum, Elegy and Vaelith). '
              'Each boss has an individually drawn sigil coloured after its encounter, with a bright core and sparkle. '
              'Future BossDefs automatically enter the essence catalogue; the runtime checker catches missing artwork.', '',
              '## Materials and gathering', '',
              'Materials use the new `material` slot, stack to 16, cannot be used or equipped and appear in gray loot. '
              'A gathering roll succeeds on 25% of reward-bearing kills and yields 1-3 units. It is independent of '
              'gear, egg and potion RNG, preserving existing loot streams. If public gray potion loot already exists, '
              'ingredients join it; otherwise they get their own shared gray bag beside the existing loot.', '',
              '| Habitat or family | Relative common weights |', '| --- | --- |',
              '| Woods / verdant | Enchanted Wood 5, Meadow Herb 4, Glowcap 2 |',
              '| Mountains, caves, ember, stone, storm, astral | Iron Ore 5, Mana Crystal 3, Rough Gem 1 |',
              '| Desert / sand | Rough Gem 3, Bone Shard 4, Magic Dust 3 |',
              '| Frozen / frost | Mana Crystal 5, Iron Ore 4 |',
              '| Swamp / fungal | Glowcap 5, Meadow Herb 4 |',
              '| Undead, dark, shadow, holy, void, bone | Bone Shard 5, Magic Dust 5 |',
              '| Shore / tide | Meadow Herb 3, Mana Crystal 3, Rough Gem 1 |', '',
              'Beast-like fauna add Beast Hide at weight 7 to their habitat pool, independently of essence family. '
              'Moonmoor uses swamp materials, Goldsteppe desert materials, and the Shatterpeaks cave materials. '
              'Goblins Cave uses cave materials even though its essence family is verdant. '
              'Rare Seed and Ancient Fragment have weights 0.06 and 0.02 in normal pools, rising to 1.0 and 0.5 '
              'for bosses and gods. These weights apply after the 25% gathering gate.', '',
              'At 150-300 ordinary kills per hour the expected raw yield is about 75-150 units, or roughly five to '
              'nine stacks spread across local resources. The fixed 1,500-goblin simulation produced materials on '
              '347 kills (706 units) and essences on 488 kills.', '',
              '| Material id | Name | Source |', '| --- | --- | --- |']
    names = {item['id']: item['name'] for item in report['catalogue']}
    places = {'M_herb':'Woods, fungal places and shores','M_mushroom':'Woods and fungal places','M_wood':'Woods',
              'M_ore':'Caves, mountains and frozen places','M_crystal':'Caves, mountains, frozen places and shores',
              'M_gem':'Caves, mountains, deserts and shores','M_bone':'Deserts, undead and dark places',
              'M_hide':'Beasts in any habitat','M_dust':'Deserts, undead and dark places',
              'M_seed':'Rare in all gathering pools, more often from gods and bosses',
              'M_fragment':'Very rare in all gathering pools, more often from gods and bosses',
              'M_plank':'Refinery: 3 wood','M_ingot':'Refinery: 3 ore','M_prism':'Refinery: 2 crystal + 1 gem',
              'M_arcane':'Refinery: 4 dust','M_leather':'Refinery: 2 hide','M_moonpetal':'Greenhouse: 2 seed + 1 arcane'}
    for key in MATERIALS:
        if key.startswith('M_'):
            lines.append(f'| `{key}` | {names[key]} | {places.get(key, "Reserved for later raids; no current drop")} |')
    lines += ['', 'Every material tooltip derives its dim `Used in:` line from recipe input facilities and house tier '
              'or construction costs. Raid materials with no current recipe or cost say `Used in: No recipes yet`. '
              'Refined materials, Moonpetal, raid materials, pet food and house potions are never added to enemy drop pools.', '',
              'Pet Treat (`F_pet_treat`) and Pet Feast (`F_pet_feast`) use the consumable slot, stack to eight, '
              'and remain inactive food for the upcoming pet feeding system. They cannot currently be consumed or put '
              'in quickslots. They are produced by Cooking; Pet Treat is also an Alchemy ingredient.', '',
              '## House potions', '',
              'All seven brews stack to eight and are intended for double-click or quickslot use through the existing '
              'buff/elixir consumption path. None are sold or dropped. Existing canonical status timers handle duration, '
              'network mirroring and the icon/description strip. Fortune uses the existing loot chance hook. '
              'Might also supplies the existing temporary damage modifier used by actual enemy damage calculations. '
              'Pet XP is retained as a `pet_xp` status with amount 0.5 for the pet system to read.', '',
              '| Id | Name | Effect | Duration |', '| --- | --- | --- | --- |',
              '| `P_regen` | Potion of Mending | 50% faster HP regeneration | 10 min |',
              '| `P_focus` | Potion of Focus | 50% faster mana regeneration | 10 min |',
              '| `P_swift` | Potion of Swiftness | +5 Speed | 10 min |',
              '| `P_might` | Potion of Might | +15% damage | 10 min |',
              '| `P_ward` | Potion of Warding | +5 Defence | 10 min |',
              '| `P_fortune` | Potion of Fortune | 10% better existing eligible loot chances | 15 min |',
              '| `P_pet` | Pet Tonic | +50% pet XP status | 30 min |', '',
              'The existing fortune rules retain guaranteed drops, contribution thresholds and chance caps. '
              'Gathering remains shared and unaffected by a single player\'s luck. Stat and regeneration brews use '
              'existing status icons; Might reuses Attack and Pet XP reuses Loot Chance artwork.', '',
              '## Art and verification', '',
              '`python3 tools/items/make_fellowship_items.py` writes 97 8x8 PNGs and the review sheet at '
              '`/home/hugo/tmp/fellowship_items_sheet.png`. `python3 tools/make_item_pixelorama.py` writes matching '
              'lossless `.pxo` projects without replacing existing artwork. Lesser essences share one wisp-in-glass '
              'shape recoloured across 14 palettes. Each boss has its own manually drawn silhouette or core sigil.', '',
              'Run the engine import and the runtime checks:', '', '```sh',
              '/home/hugo/Godot/godot_voxel_editor --headless --path . --import',
              '/home/hugo/Godot/godot_voxel_editor --headless --path . res://tools/items/check_fellowship_items.tscn',
              '```', '',
              'The checker covers catalogue coverage, max stacks and overflow, invalid equipment, icons, every boss, '
              'stat/cost APIs, character and network round trips, ordinary Resource copies, bag transfers, equipped '
              'bonuses, tooltip sections, quickslot potion use and simulated gathering. It exports the actual boss '
              'stats and ordinary enemy families to `/home/hugo/tmp/fellowship_items_check.json`. Regenerate this '
              'reference with `python3 tools/items/document_soulforge.py` after rerunning the checker.', '']
    target = ROOT / 'docs/SOULFORGE.md'
    target.write_text('\n'.join(lines))
    print(target)


if __name__ == '__main__':
    main()
