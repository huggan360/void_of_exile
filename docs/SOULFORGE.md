# Soulforge items

Materials, essences and house brews share the fellowship catalogue. This document covers the item, drop, stat and presentation layer. The house construction and infusion transaction belong to the fellowship system.

## Infusion contract

An equipped weapon, armor, spell or bonus item can carry one `Item.infusion` essence id. Reinfusion replaces it. Story items, keys, food, materials, essences and other consumables cannot be infused. The binding is saved as `inf` in character, vault/bag and network item records. Missing `inf` means no binding. Unknown or ineligible bindings are discarded on decode. Resource copies retain the binding and stack count. Stacks with different bindings never merge.

Only equipped gear adds infusion stats through `PlayerStats.gear_bonus`. The tooltip shows a green infusion footer immediately above the Divine set footer; inventory slots show a crisp 16px essence sigil at the lower right of the 48px item icon. Ingredients have no gear grade badge and cannot be equipped.

Lesser infusions cost 6 essences, reduced by research savings to a minimum of two. Boss infusions cost 1 boss essence. The public API in `Essences` supplies validation, grades, counts, costs, colours, ids and stats. Costs remain catalogue-driven:

| Soulforge grade | Dots |
| --- | --- |
| 1 | 500 |
| 2 | 1,500 |
| 3 | 4,000 |
| 4 | 10,000 |
| 5 | 25,000 |

## Lesser families

Normal reward-bearing enemies drop 1-3 lesser essences on approximately one third of kills, as one public stack in a gray bag. They stack to 16. Bosses drop their unique boss essence instead. Encounter helpers with no XP or no loot do not create gathering rewards.

| Essence id | Infusion stats | Grade |
| --- | --- | --- |
| `E_fungal` | +15 HP, +2 Regeneration | 1 |
| `E_verdant` | +15 HP, +1 Speed | 1 |
| `E_ember` | +2 Attack | 1 |
| `E_frost` | +2 Defence, +1 Speed | 1 |
| `E_tide` | +1 Magic, +15 MP | 1 |
| `E_sand` | +2 Dexterity | 1 |
| `E_shadow` | +1 Dexterity, +1 Speed | 1 |
| `E_storm` | +1 Dexterity, +2 Magic | 2 |
| `E_stone` | +2 Defence, +10 HP | 1 |
| `E_holy` | +10 MP, +2 Regeneration | 2 |
| `E_void` | +2 Magic, +10 MP | 2 |
| `E_astral` | +2 Magic, +1 Speed | 2 |
| `E_bone` | +1 Defence, +15 HP | 1 |
| `E_beast` | +1 Attack, +1 Speed | 1 |

Dungeon membership takes precedence over individual creature appearance, including each dungeon's ordinary minibosses and the four Hollow Heart wings. Every ordinary enemy definition has one family. Woods uses fungal for Sporeback and verdant for its other fauna. Verdance uses fungal for Capling and Moss Glimmer, and verdant for its other creatures. Wandering spirits and their genies use astral. Shared enemy definitions keep the same family when summoned or encountered elsewhere.

| Dungeon | Family |
| --- | --- | --- |
| Theory of Everything | Void |
| Goblins Cave | Verdant |
| The Sunken Court | Sand |
| Cinder Depths and Encore | Ember |
| The Azure Grotto and Drowned Spire | Tide |
| The Sporewomb | Fungal |
| Saltbone Wreck | Tide |
| The Jade Ziggurat | Verdant |
| Afterlife | Shadow |
| Rimewake Barrow | Frost |
| The Glass Labyrinth | Astral |
| The Unlit Cathedral | Holy |
| The Starless Sepulchre | Void |
| The Reliquary | Shadow |
| The Hollow Heart (all wings) | Holy |
| Nocturne | Shadow |
| The Pyre | Ember |
| The Fracture | Stone |
| Drowned Sun | Sand |
| The Undercroft | Void |

### Exact ordinary enemy drop list

This list includes gods and ordinary minibosses. Zero-reward encounter summons are excluded.

**Fungal**: Sporeback (`sporeback`), Spore Puffling (`spore_puffling`), Mycelid Crawler (`mycelid_crawler`), Glowcap Sprite (`glowcap_sprite`), Shroom Brute (`shroom_brute`), Spore Witch (`spore_witch`), Bracket Warden (`bracket_warden`), Moss Glimmer (`moss_glimmer`), Capling (`capling`), Spore Drone (`spore_drone`), Hive Tender (`hive_tender`), Fungal Brute (`fungal_brute`), The Hive Mother (`hive_mother`).

**Verdant**: Goblin (`goblin`), Goblin Master (`goblin_master`), Green Dragon (`green_dragon`), Thorn Hopper (`thorn_hopper`), Cinder Beetle (`cinder_beetle`), Red Dragonling (`dragonling_red`), Gold Dragonling (`dragonling_gold`), Purple Dragonling (`dragonling_purple`), Pink Dragonling (`dragonling_pink`), Cyan Dragonling (`dragonling_cyan`), Blue Dragonling (`dragonling_blue`), Cave Goblin Slinger (`cave_slinger`), Moss Bat (`moss_bat`), Mushroom Crawler (`mushroom_crawler`), Goblin Brute (`goblin_brute`), Cave Shaman (`cave_shaman`), Goblin Warlord (`goblin_warlord`), Goblin Treasure Cache (`goblin_treasure`), Bramble Fox (`bramble_fox`), Moss Tortoise (`moss_tortoise`), Vine Mantis (`vine_mantis`), Temple Skink (`temple_skink`), Vine Strangler (`vine_strangler`), Plume Wisp (`plume_wisp`), Jade Guardian (`jade_guardian`), Serpent Priest (`serpent_priest`), The Obsidian Jaguar (`obsidian_jaguar`), Bark Warden (`bark_warden`), Elder Thornheart (`elder_thornheart`), Petal Sprite (`petal_sprite`), Quartz Hopper (`quartz_hopper`), Rose Golem (`rose_golem`), Queen Lumeria (`queen_lumeria`).

**Ember**: Basalt Bulwark (`basalt_bulwark`), Furnace Maw (`furnace_maw`), Cinder Oracle (`cinder_oracle`), Ember Mite (`ember_mite`), Slag Seraph (`slag_seraph`), Obsidian Ram (`obsidian_ram`), Ember Lich (`ember_lich`), Magma Imp (`magma_imp`), Ash Crawler (`ash_crawler`), Ember Bat (`ember_bat`), Lava Golem (`lava_golem`), Cinder Cultist (`cinder_cultist`), Obsidian Brute (`obsidian_brute`), Cinder Sapling (`cinder_sapling`), Flame Dryad (`flame_dryad`), Ash Footman (`ash_footman`), Ember Archer (`ember_archer`), Cinder Hound (`cinder_hound`), March Standard (`march_standard`), Ember Fox (`ember_fox`), Acorn Knight (`acorn_knight`), Leafling (`leafling`), Bramble Boar (`bramble_boar`), Harvest Scarecrow (`harvest_scarecrow`), Harvest Cultist (`harvest_cultist`), Crow Familiar (`crow_familiar`), Candle Acolyte (`candle_acolyte`), Straw Golem (`straw_golem`), Wicker Hound (`wicker_hound`), The Butler (`the_butler`).

**Frost**: Frost Moth (`frost_moth`), Rime Stag (`rime_stag`), Glacier Hermit (`glacier_hermit`), Hail Harrier (`hail_harrier`), Rime Skitter (`rime_skitter`), Snow Wisp (`snow_wisp`), Aurora Sentinel (`aurora_sentinel`), Hoarfrost Owl (`hoarfrost_owl`), Icebound Colossus (`icebound_colossus`), Barrow Wight (`barrow_wight`), Rime Hound (`rime_hound`), Cairn Crow (`cairn_crow`), Draugr Huscarl (`draugr_huscarl`), Rune Seer (`rune_seer`), Sigrun (`frostbound_shieldmaiden`).

**Tide**: Blue Genie (`blue_genie`), Ruin Watcher (`ruin_watcher`), Prism Ray (`prism_ray`), Runic Archivist (`runic_archivist`), Azure Medusa (`azure_medusa`), Tide Snail (`tide_snail`), Grotto Crab (`grotto_crab`), Tide Wisp (`tide_wisp`), Coral Skitter (`coral_skitter`), Deep Angler (`deep_angler`), Reef Guardian (`reef_guardian`), Brine Matron (`brine_matron`), Drowned Acolyte (`drowned_acolyte`), Spire Eel (`spire_eel`), Bubble Jelly (`bubble_jelly`), Tide Knight (`tide_knight`), Choir Wraith (`choir_wraith`), Bell Warden (`bell_warden`), The Spire Keeper (`spire_keeper`), Bilge Rat (`bilge_rat`), Barnacle Crab (`barnacle_crab`), Drowned Deckhand (`drowned_deckhand`), Kelp Shambler (`kelp_shambler`), Cannon Gunner (`cannon_gunner`), Grisk (`first_mate_grisk`), Surf Crab (`surf_crab`), Tide Siren (`tide_siren`), Kelp Horror (`kelp_horror`), The Leviathan Herald (`leviathan_herald`).

**Sand**: Sand Scorpion (`sand_scorpion`), Black Scorpion (`black_scorpion`), Sun Jackal (`sun_jackal`), Dune Monolith (`dune_monolith`), Glass Scorpion (`glass_scorpion`), Dune Crawler (`dune_crawler`), Tomb Scarab (`tomb_scarab`), Sand Imp (`sand_imp`), Dust Wisp (`dust_wisp`), Mummy Guard (`mummy_guard`), Sun Priest (`sun_priest`), Gilded Sentinel (`gilded_sentinel`), Honey Mite (`honey_mite`), Amber Scarab (`amber_scarab`), Dune Drake (`dune_drake`), The Amber Sphinx (`amber_sphinx`), Temple Cat (`temple_cat`), Sand Cobra (`sand_cobra`), Scarab Swarm (`scarab_swarm`), Jackal Priest (`jackal_priest`), Gilded Lioness (`gilded_lioness`), The Temple Guardian (`the_temple_guardian`).

**Shadow**: Umbral Reaper (`umbral_reaper`), Amethyst Widow (`amethyst_widow`), Nightbell Idol (`nightbell_idol`), Gloam Bat (`gloam_bat`), Bile Bandit (`bile_bandit`), Lost Soul (`lost_soul`), Lantern Moth (`lantern_moth`), Grave Creeper (`grave_creeper`), Mourning Wraith (`mourning_wraith`), Soul Warden (`soul_warden`), The Willow Matron (`willow_matron`), Lantern Ghost (`lantern_ghost`), Bone Crawler (`bone_crawler`), Grave Watcher (`grave_watcher`), The Pale Astronomer (`pale_astronomer`), Cask Mimic (`cask_mimic`), Wine Wraith (`wine_wraith`), Tasting Steward (`tasting_steward`), Vintner (`vintner`), Reliquary Knight (`reliquary_knight`), Hollow Villager (`hollow_villager`), Belfry Bat (`belfry_bat`), Moon Moth (`moon_moth`), Lantern Ghoul (`lantern_ghoul`), Grave Hound (`grave_hound`), The Night Watch (`the_night_watch`).

**Storm**: Storm Shard (`storm_shard`), Obsidian Knight (`obsidian_knight`), Eye Watcher (`eye_watcher`), The Storm Warden (`storm_warden`).

**Stone**: Shatter Bat (`shatter_bat`), Crystal Ram (`crystal_ram`), Prism Drake (`prism_drake`), Shard Golem (`shard_golem`), Sundered Knight (`sundered_knight`), Shattered Squire (`shattered_squire`), Prism Eye (`prism_eye`), Crystal Wraith (`crystal_wraith`), Shard Sentinel (`shard_sentinel`), Slate Wyrm (`slate_wyrm`), The Twin Gargoyle (`the_twin_gargoyle`).

**Holy**: Candle Wraith (`candle_wraith`), Bell Imp (`bell_imp`), Censer Bearer (`censer_bearer`), Glass Knight (`glass_knight`), Hymn Abbess (`hymn_abbess`), The Bellringer (`bellringer`), Heart Scribe (`heart_scribe`), Heart Envoy (`heart_envoy`), Heart Magistrate (`heart_magistrate`), Heart Noble (`heart_noble`), Heart Coinkeeper (`heart_coinkeeper`), Heart Patrician (`heart_patrician`), Heart Deacon (`heart_deacon`), Heart Cleric (`heart_cleric`), Heart Cardinal (`heart_cardinal`), Heart Officer (`heart_officer`), Heart Sergeant (`heart_sergeant`), Heart Major (`heart_major`).

**Void**: Hull Skitter (`hull_skitter`), Void Lamprey (`void_lamprey`), Gloom Spitter (`gloom_spitter`), Vent Stalker (`vent_stalker`), Crest Brute (`crest_brute`), Star Eater (`star_eater`), Kintsugi Shade (`kintsugi_shade`), Astral Reaver (`astral_reaver`), Unmade Herald (`unmade_herald`), Vault Cultist (`vault_cultist`), Void Crawler (`void_crawler`), Void Eye (`void_eye`), Marble Knight (`marble_knight`), Choir Shade (`choir_shade`), The Vault Keeper (`the_vault_keeper`).

**Astral**: Brown Spirit (`spirit_brown`), Brown Coilguard (`genie_brown`), Blue Spirit (`spirit_blue`), Blue Coilguard (`genie_blue`), Purple Spirit (`spirit_purple`), Purple Coilguard (`genie_purple`), Spirit Spark (`star`), Glass Mite (`glass_mite`), Mirror Wisp (`mirror_wisp`), Lens Crawler (`lens_crawler`), Prism Golem (`prism_golem`), Mirror Dervish (`mirror_dervish`), The Refractor (`the_refractor`), Shard Wisp (`shard_wisp`), Prism Crawler (`prism_crawler`), Resonance Sentinel (`resonance_sentinel`), The Heart Choir (`heart_choir`), Moor Wolf (`moor_wolf`), Moon Wisp (`moon_wisp`), Moon Hare (`moon_hare`), Menhir Golem (`menhir_golem`), Heath Stalker (`heath_stalker`).

**Bone**: Bone Jackal (`bone_jackal`), Mosaic Crawler (`mosaic_crawler`), Dust Shade (`dust_shade`), Pale Cultist (`pale_cultist`), Marble Sentinel (`marble_sentinel`).

**Beast**: Shore Crab (`crab`), Kopje Lizard (`kopje_lizard`), Dust Vulture (`dust_vulture`), Hyena Raider (`hyena_raider`), Steppe Rhino (`steppe_rhino`), Mane Lion (`mane_lion`).

## Every boss essence

All 52 registered `BossDef` ids below always drop exactly one `EB_<id>` in shared public gray loot, even when equipment and permanent stat potions roll privately for multiple contributors. The two castle guardians count even though their original loot tables were empty. There is one shared essence per kill, rather than one per contributor. Each stacks to 16.

Difficulty uses `Loot.BOSS_GRADES` when present. Otherwise solo HP maps to a rating of 4, 5, 6, 7, 8, 9 or 10 at the 18k, 28k, 40k, 60k, 80k and 120k boundaries. Soulforge grade is the rating divided by two, rounded up and clamped to 1-5. Infusion stats favour the two strongest cumulative Divine set stats (HP counted in units of eight, MP in units of five). Ties use the stat key for stable ordering. Bosses without a Divine set use the encounter roles listed below.

Primary points are `min(4, grade + 1)`; secondary points are `max(1, floor(grade / 2))`. Attack is capped at three points. HP points are worth eight HP; MP points five MP. This keeps the top infusions near half a G8 bonus item, with physical sets retaining physical stats and magical sets retaining magical stats. The smallest bosses still improve their family's principal stats.

| Boss | Essence id | Grade | Infusion stats | Reason |
| --- | --- | --- | --- | --- |
| Blue Dragon | `EB_blue_dragon` | 4 | +2 Magic, +20 MP | The Blue Divine set priorities |
| Thornmaw Bloom | `EB_thornmaw_bloom` | 2 | +3 Dexterity, +1 Speed | Cindrella Divine set priorities |
| Mad Farmer | `EB_mad_farmer` | 2 | +1 Dexterity, +3 Speed | No Divine set: speed and dexterity encounter role |
| Rimeheart Prism | `EB_rimeheart_prism` | 4 | +4 Magic, +10 MP | Frost Divine set priorities |
| Vharok | `EB_vharok` | 4 | +3 Attack, +2 Magic | Satan Divine set priorities |
| Aureate Scarab Regent | `EB_scarab_regent` | 4 | +32 HP, +2 Magic | Holy Divine Divine set priorities |
| The Hollow Crown | `EB_hollow_crown` | 4 | +2 Magic, +20 MP | Void Divine set priorities |
| Oathsworn Knight | `EB_castle_knight` | 2 | +3 Defence, +8 HP | No Divine set: defence and hp encounter role |
| Ashen Champion | `EB_castle_champion` | 3 | +3 Attack, +1 Defence | No Divine set: attack and defence encounter role |
| Morgrave | `EB_hollow_king` | 4 | +3 Attack, +2 Speed | Iron Divine set priorities |
| Goblin King | `EB_goblin_king` | 2 | +24 HP, +1 Speed | Fallenwood Divine set priorities |
| Gilded Vizier | `EB_gilded_vizier` | 3 | +1 Magic, +20 MP | Silver Divine set priorities |
| Magma Warden | `EB_magma_warden` | 3 | +4 Magic, +5 MP | Dragon Fire Divine set priorities |
| Pyre Ent | `EB_pyre_ent` | 4 | +4 Magic, +10 MP | Dragon Fire Divine set priorities |
| Abyssal Siren | `EB_abyssal_siren` | 3 | +1 Magic, +20 MP | Storm Divine set priorities |
| Drowned Cantor | `EB_drowned_cantor` | 4 | +2 Magic, +20 MP | Storm Divine set priorities |
| The Hollow Empress | `EB_void_empress` | 4 | +2 Magic, +20 MP | Void Divine set priorities |
| Mother Mycora | `EB_mother_mycora` | 2 | +8 HP, +15 MP | Mycelium Divine set priorities |
| Captain Saltmourn | `EB_captain_saltmourn` | 3 | +3 Attack, +1 Defence | Saltmourn Divine set priorities |
| Ixalith | `EB_ixalith` | 3 | +4 Magic, +5 MP | Jade Divine set priorities |
| Elegy | `EB_lantern_shepherd` | 3 | +1 Dexterity, +20 MP | Afterlife Divine set priorities |
| Jarl Hrimvald | `EB_jarl_hrimvald` | 4 | +2 Defence, +32 HP | Barrow Divine set priorities |
| Solenne | `EB_solenne` | 4 | +2 Dexterity, +4 Magic | Prism Divine set priorities |
| The Choirless Seraph | `EB_choirless_seraph` | 5 | +2 Magic, +20 MP | Requiem Divine set priorities |
| Oblivara | `EB_oblivara` | 5 | +2 Dexterity, +4 Magic | Unmade Divine set priorities |
| Queen Briarrose | `EB_queen_briarrose` | 3 | +1 Attack, +32 HP | Blood Divine set priorities |
| Aurum | `EB_amber_colossus` | 4 | +2 Attack, +4 Dexterity | Goldslinger Divine set priorities |
| Selenarch | `EB_selenarch` | 4 | +2 Magic, +20 MP | Eclipse Divine set priorities |
| The Brood Matriarch | `EB_brood_matriarch` | 4 | +2 Attack, +4 Dexterity | Venom Divine set priorities |
| Vaelith | `EB_stormeye_tyrant` | 4 | +2 Dexterity, +4 Magic | Stormeye Divine set priorities |
| The Veiled Herald | `EB_veil_herald` | 4 | +3 Attack, +2 Magic | Madness Divine set priorities |
| Ysolde | `EB_ysolde` | 5 | +32 HP, +2 Regeneration | No Divine set: hp and regeneration encounter role |
| Orsolt | `EB_orsolt` | 5 | +4 Magic, +10 MP | No Divine set: magic and mp encounter role |
| Aurik | `EB_aurik` | 5 | +2 Attack, +4 Dexterity | No Divine set: dexterity and attack encounter role |
| Ilvane | `EB_ilvane` | 5 | +4 Magic, +10 MP | No Divine set: magic and mp encounter role |
| Brannoc | `EB_brannoc` | 5 | +2 Attack, +4 Defence | No Divine set: defence and attack encounter role |
| Veyl | `EB_veyl` | 5 | +16 HP, +4 Magic | No Divine set: magic and hp encounter role |
| Azuryth | `EB_azuryth` | 4 | +4 Magic, +10 MP | No Divine set: magic and mp encounter role |
| Hrimgard | `EB_hrimgard` | 4 | +4 Defence, +16 HP | No Divine set: defence and hp encounter role |
| Morthax | `EB_morthax` | 4 | +3 Attack, +2 Defence | No Divine set: attack and defence encounter role |
| Sekhara | `EB_sekhara` | 4 | +4 Defence, +16 HP | No Divine set: defence and hp encounter role |
| Noctra | `EB_noctra` | 4 | +4 Dexterity, +2 Speed | No Divine set: dexterity and speed encounter role |
| Howlmother | `EB_howlmother` | 4 | +2 Attack, +4 Speed | No Divine set: speed and attack encounter role |
| Wickerfell | `EB_wickerfell` | 4 | +3 Attack, +2 Regeneration | No Divine set: attack and regeneration encounter role |
| Kaldrith | `EB_kaldrith` | 4 | +4 Defence, +16 HP | No Divine set: defence and hp encounter role |
| Asharu | `EB_asharu` | 4 | +3 Attack, +2 Speed | No Divine set: attack and speed encounter role |
| Aldamar | `EB_aldamar` | 4 | +2 Defence, +4 Magic | No Divine set: magic and defence encounter role |
| Vesperine | `EB_vesperine` | 4 | +4 Magic, +10 MP | No Divine set: magic and mp encounter role |
| Malverne | `EB_malverne` | 5 | +3 Attack, +2 Regeneration | No Divine set: attack and regeneration encounter role |
| Ostrael | `EB_ostrael` | 5 | +4 Defence, +16 HP | No Divine set: defence and hp encounter role |
| Ankhara | `EB_ankhara` | 5 | +4 Dexterity, +2 Speed | No Divine set: dexterity and speed encounter role |
| Nhul | `EB_nhul` | 5 | +4 Magic, +10 MP | No Divine set: magic and mp encounter role |

`EB_mother_mycora` is named **Sporeheart Essence**. Other boss essence names use the actual bestiary display name followed by Essence (for example Morgrave, Aurum, Elegy and Vaelith). Each boss has an individually drawn sigil coloured after its encounter, with a bright core and sparkle. Future BossDefs automatically enter the essence catalogue; the runtime checker catches missing artwork.

## Materials and gathering

Materials use the new `material` slot, stack to 16, cannot be used or equipped and appear in gray loot. A gathering roll succeeds on 25% of reward-bearing kills and yields 1-3 units. It is independent of gear, egg and potion RNG, preserving existing loot streams. If public gray potion loot already exists, ingredients join it; otherwise they get their own shared gray bag beside the existing loot.

| Habitat or family | Relative common weights |
| --- | --- |
| Woods / verdant | Enchanted Wood 5, Meadow Herb 4, Glowcap 2 |
| Mountains, caves, ember, stone, storm, astral | Iron Ore 5, Mana Crystal 3, Rough Gem 1 |
| Desert / sand | Rough Gem 3, Bone Shard 4, Magic Dust 3 |
| Frozen / frost | Mana Crystal 5, Iron Ore 4 |
| Swamp / fungal | Glowcap 5, Meadow Herb 4 |
| Undead, dark, shadow, holy, void, bone | Bone Shard 5, Magic Dust 5 |
| Shore / tide | Meadow Herb 3, Mana Crystal 3, Rough Gem 1 |

Beast-like fauna add Beast Hide at weight 7 to their habitat pool, independently of essence family. Moonmoor uses swamp materials, Goldsteppe desert materials, and the Shatterpeaks cave materials. Goblins Cave uses cave materials even though its essence family is verdant. Rare Seed and Ancient Fragment have weights 0.06 and 0.02 in normal pools, rising to 1.0 and 0.5 for bosses and gods. These weights apply after the 25% gathering gate.

At 150-300 ordinary kills per hour the expected raw yield is about 75-150 units, or roughly five to nine stacks spread across local resources. The fixed 1,500-goblin simulation produced materials on 347 kills (706 units) and essences on 488 kills.

| Material id | Name | Source |
| --- | --- | --- |
| `M_herb` | Meadow Herb | Woods, fungal places and shores |
| `M_mushroom` | Glowcap | Woods and fungal places |
| `M_wood` | Enchanted Wood | Woods |
| `M_ore` | Iron Ore | Caves, mountains and frozen places |
| `M_crystal` | Mana Crystal | Caves, mountains, frozen places and shores |
| `M_gem` | Rough Gem | Caves, mountains, deserts and shores |
| `M_bone` | Bone Shard | Deserts, undead and dark places |
| `M_hide` | Beast Hide | Beasts in any habitat |
| `M_dust` | Magic Dust | Deserts, undead and dark places |
| `M_seed` | Rare Seed | Rare in all gathering pools, more often from gods and bosses |
| `M_fragment` | Ancient Fragment | Very rare in all gathering pools, more often from gods and bosses |
| `M_plank` | Lacquered Plank | Refinery: 3 wood |
| `M_ingot` | Iron Ingot | Refinery: 3 ore |
| `M_prism` | Cut Prism | Refinery: 2 crystal + 1 gem |
| `M_arcane` | Arcane Dust | Refinery: 4 dust |
| `M_leather` | Tanned Leather | Refinery: 2 hide |
| `M_moonpetal` | Moonpetal | Greenhouse: 2 seed + 1 arcane |
| `M_spectral_silk` | Spectral Silk | Reserved for later raids; no current drop |
| `M_whisperwood` | Whisperwood | Reserved for later raids; no current drop |
| `M_runeforged_steel` | Runeforged Steel | Reserved for later raids; no current drop |
| `M_ancient_bone` | Ancient Bone Dust | Reserved for later raids; no current drop |
| `M_astral_shard` | Astral Shard | Reserved for later raids; no current drop |

Every material tooltip derives its dim `Used in:` line from recipe input facilities and house tier or construction costs. Raid materials with no current recipe or cost say `Used in: No recipes yet`. Refined materials, Moonpetal, raid materials, pet food and house potions are never added to enemy drop pools.

Pet Treat (`F_pet_treat`) and Pet Feast (`F_pet_feast`) use the consumable slot, stack to eight, and remain inactive food for the upcoming pet feeding system. They cannot currently be consumed or put in quickslots. They are produced by Cooking; Pet Treat is also an Alchemy ingredient.

## House potions

All seven brews stack to eight and are intended for double-click or quickslot use through the existing buff/elixir consumption path. None are sold or dropped. Existing canonical status timers handle duration, network mirroring and the icon/description strip. Fortune uses the existing loot chance hook. Might also supplies the existing temporary damage modifier used by actual enemy damage calculations. Pet XP is retained as a `pet_xp` status with amount 0.5 for the pet system to read.

| Id | Name | Effect | Duration |
| --- | --- | --- | --- |
| `P_regen` | Potion of Mending | 50% faster HP regeneration | 10 min |
| `P_focus` | Potion of Focus | 50% faster mana regeneration | 10 min |
| `P_swift` | Potion of Swiftness | +5 Speed | 10 min |
| `P_might` | Potion of Might | +15% damage | 10 min |
| `P_ward` | Potion of Warding | +5 Defence | 10 min |
| `P_fortune` | Potion of Fortune | 10% better existing eligible loot chances | 15 min |
| `P_pet` | Pet Tonic | +50% pet XP status | 30 min |

The existing fortune rules retain guaranteed drops, contribution thresholds and chance caps. Gathering remains shared and unaffected by a single player's luck. Stat and regeneration brews use existing status icons; Might reuses Attack and Pet XP reuses Loot Chance artwork.

## Art and verification

`python3 tools/items/make_fellowship_items.py` writes 97 8x8 PNGs and the review sheet at `/home/hugo/tmp/fellowship_items_sheet.png`. `python3 tools/make_item_pixelorama.py` writes matching lossless `.pxo` projects without replacing existing artwork. Lesser essences share one wisp-in-glass shape recoloured across 14 palettes. Each boss has its own manually drawn silhouette or core sigil.

Run the engine import and the runtime checks:

```sh
/home/hugo/Godot/godot_voxel_editor --headless --path . --import
/home/hugo/Godot/godot_voxel_editor --headless --path . res://tools/items/check_fellowship_items.tscn
```

The checker covers catalogue coverage, max stacks and overflow, invalid equipment, icons, every boss, stat/cost APIs, character and network round trips, ordinary Resource copies, bag transfers, equipped bonuses, tooltip sections, quickslot potion use and simulated gathering. It exports the actual boss stats and ordinary enemy families to `/home/hugo/tmp/fellowship_items_check.json`. Regenerate this reference with `python3 tools/items/document_soulforge.py` after rerunning the checker.
