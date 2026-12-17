# Soulforge implementation output

Implemented the materials, essence, infusion-data, gathering and item-art layer within the permitted files.

## Delivered

- 22 materials, two inactive stackable pet foods and seven Alchemy potion items registered in `Items.make`.
- 14 lesser essence families and 52 unique boss essence items, all stackable to 16.
- Independent gathering RNG: 25% raw-material chance and one-third lesser-essence chance, 1-3 units each. Bosses always add exactly one shared gray-bag boss essence.
- Infusion API, catalogue costs, Divine-set-aligned stats, equipped stat bonuses and `inf` persistence through character JSON, network item records, bags and Resource copies.
- Green infusion tooltip above the Divine set panel, catalogue-derived ingredient use lines, and crisp essence badges on infused slots.
- Seven timed potion effect definitions, the reusable application helper and canonical status support for damage and pet XP. Fortune reads the existing loot hook; Might grants the existing damage modifier.
- 97 native 8x8 PNGs with lossless Pixelorama projects, the reproducible Python generator and the contact sheet at `/home/hugo/tmp/fellowship_items_sheet.png`.
- `docs/SOULFORGE.md` lists every boss's stats and rationale, ordinary enemy families, material sources, potion effects and validation commands.

## Decisions

- Each boss kill drops one public essence total, even with multiple contributors. Gear/stat potion rolls retain existing personal loot rules.
- Empty-reward encounter summons do not yield ingredients. Castle Knight and Castle Champion still count as bosses.
- Dungeon membership takes precedence over appearance, including ordinary minibosses and all Hollow Heart wings. Such ordinary minibosses retain lesser essences; every registered BossDef gets its own boss essence.
- Bosses with no Divine set use explicit encounter roles. Primary stat points cap at four, Attack at three; secondary stats scale with grade. HP uses eight-unit points and MP five-unit points.
- Pet food is inactive until pet feeding exists. Pet Tonic retains a `pet_xp` status with amount 0.5 for the pet system.
- Refined materials, Moonpetal, raid materials, pet food and potions are never added to enemy drop pools or shops.
- Raid materials with no current catalogue use display `Used in: No recipes yet`.

## Validation and remaining work

The runtime checker executed 4,634 assertions: 4,622 passed and 12 failed. All failures are the unapplied potion-consumption integration hook and its dependent assertions. Direct potion-helper checks pass, including buff mirroring, actual damage, loot luck and temporary damage persistence.

`PlayerStats.use()` is outside the explicitly permitted PlayerStats sections. Permission was requested and remains pending. The exact three-line integration is prepared in `tools/items/potion_use_hook.patch`; `git apply --check` passes. Without it, brewed items can be consumed but do not grant their effect. This is required to finish potion use, so this task is not yet complete.

The required headless import was run. No new parse errors were reported in this task's scripts, but the concurrently edited `scripts/fellowship/ui/world_travel_map.gd` has type inference errors at lines 53 and 214, causing dependent compile errors. That file was not edited. Import also reports sandbox failures opening the editor socket and saving `/home/hugo/Godot/editor_data/editor_settings-4.7.tres`. An elevated import request could not be approved by the tool's approval system, which supplied no reason.

The 1,500-kill goblin simulation produced materials on 347 kills (706 units) and lesser essences on 488 kills. All 52 bosses were exercised four times with two contributors and yielded exactly one public gray essence each kill. Catalogue coverage, stack caps and overflow, copies, save/load, network round trips, gear bonuses, bag pickup and tooltip sections passed. All 97 new PNG/PXO pairs were verified lossless. The forbidden-character scan and scoped `git diff --check` passed.

After approval, apply the prepared potion hook and rerun `tools/items/check_fellowship_items.tscn`. Rerun the import once the owner of the concurrent fellowship UI fixes its parse errors. The full runtime report is `/home/hugo/tmp/fellowship_items_check.json`.

## Boss list

| Boss id | Display name |
| --- | --- |
| `blue_dragon` | Blue Dragon |
| `thornmaw_bloom` | Thornmaw Bloom |
| `mad_farmer` | Mad Farmer |
| `rimeheart_prism` | Rimeheart Prism |
| `vharok` | Vharok |
| `scarab_regent` | Aureate Scarab Regent |
| `hollow_crown` | The Hollow Crown |
| `castle_knight` | Oathsworn Knight |
| `castle_champion` | Ashen Champion |
| `hollow_king` | Morgrave |
| `goblin_king` | Goblin King |
| `gilded_vizier` | Gilded Vizier |
| `magma_warden` | Magma Warden |
| `pyre_ent` | Pyre Ent |
| `abyssal_siren` | Abyssal Siren |
| `drowned_cantor` | Drowned Cantor |
| `void_empress` | The Hollow Empress |
| `mother_mycora` | Mother Mycora |
| `captain_saltmourn` | Captain Saltmourn |
| `ixalith` | Ixalith |
| `lantern_shepherd` | Elegy |
| `jarl_hrimvald` | Jarl Hrimvald |
| `solenne` | Solenne |
| `choirless_seraph` | The Choirless Seraph |
| `oblivara` | Oblivara |
| `queen_briarrose` | Queen Briarrose |
| `amber_colossus` | Aurum |
| `selenarch` | Selenarch |
| `brood_matriarch` | The Brood Matriarch |
| `stormeye_tyrant` | Vaelith |
| `veil_herald` | The Veiled Herald |
| `ysolde` | Ysolde |
| `orsolt` | Orsolt |
| `aurik` | Aurik |
| `ilvane` | Ilvane |
| `brannoc` | Brannoc |
| `veyl` | Veyl |
| `azuryth` | Azuryth |
| `hrimgard` | Hrimgard |
| `morthax` | Morthax |
| `sekhara` | Sekhara |
| `noctra` | Noctra |
| `howlmother` | Howlmother |
| `wickerfell` | Wickerfell |
| `kaldrith` | Kaldrith |
| `asharu` | Asharu |
| `aldamar` | Aldamar |
| `vesperine` | Vesperine |
| `malverne` | Malverne |
| `ostrael` | Ostrael |
| `ankhara` | Ankhara |
| `nhul` | Nhul |

No commit, tag, publication or deployment was made.
