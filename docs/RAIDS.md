# Raids (Alive World phase 7)

Five big places on the Surface you can raid alone or with your party. You don't need a key
to go in. The best loot is in the **hoards**, which take a **Hoard Key** (one key fits every
hoard in every place). Each place has its own **wards**, its version of an alarm. Unlocking
a hoard while a ward still burns wakes the place.

| Place | Biome, entrance | Rating | Wards (verb) | Keepers | Own material |
| --- | --- | ---: | --- | --- | --- |
| The Forsaken Manor | Woods (-196, -628), a ruined timber manor with a tower | 4.0 | Sentry Candles (Snuff) | lost souls, lantern moths, wraiths | Spectral Silk |
| The Whispering Maze | Jungle (224, 824), a hedge wall with a stone arch | 5.5 | Watcher Idols (Blindfold) | skinks, stranglers, jade guardians | Whisperwood |
| Ironhold Fortress | Fosen (152, -772), a gatehouse with two towers | 7.0 | Beacon Fires (Douse) | wights, rime hounds, huscarls | Runeforged Steel |
| The Hollow Catacombs | Pale Ruins (-1300, 872), a crypt whose stair goes down into the dark | 8.0 | Bone Chimes (Silence) | villagers, bats, ghouls, grave hounds | Ancient Bone Dust |
| The Astral Observatory | Moonmoor (-1108, -892), a domed tower | 9.0 | Star Seals (Break) | mites, wisps, prism golems, dervishes | Astral Shards |

Every place is on the map (a chest icon in the place's colour, with a hover label).

## Going in

The entrance (`RaidEntrance`) is a voxel building at the same spot in every realm, facing the
nearest town. It is built on clients when you come within 360 m (`RaidEntrances`). Trees, rocks,
gathering spots and wild packs keep clear of it (`RaidSites.keep_clear`, added to IslandWorld's
keep-clear points). Its large card shows the rating and says what the hoards and wards are.

`RaidServer.enter` opens a private instance (`dng_raid_<place>_<n>`, a `RaidWorld`) for the party,
or for a lone player. Party members within 30 m of the door come too; others can enter later and
join the same run. A run stays open for 40 minutes, even empty, so you can step out and back in.
A **new** run of the same place starts at most every 20 minutes per account (`RUN_LOCK`), so the
chests can't be farmed by leaving and coming back. The way out is the hole you arrive by; it
returns you to the door.

## Inside

The floor plans are authored (`scripts/raids/raid_plans.gd`, one character per 2 m cell, made by
`tools/make_raid_plans.py`). Each is 100 to 116 m across:

- Manor: an entrance hall, the great hall, two wings, bedrooms upstairs, the vault at the top.
- Maze: a hedge maze around a central clearing, a garden in each corner.
- Fortress: a courtyard, four towers, barracks, the keep with its treasury.
- Catacombs: long crypt corridors, tomb niches, the ossuary, the deep tomb.
- Observatory: rings round the great orrery, joined by spokes, research rooms in the corners.

Letters in a plan: `S` the way in, `H` the hoard, `h` a spot for a second hoard, `c` small chest
spots, `W` wards, `e` keepers' posts, `o` rooms (lamps and dressing). The run's seed decides the rest,
the same on the server and every client (`RaidWorld._roll`): one hoard always, a second one 35% of
runs, each small chest spot filled 55% of runs, each ward standing 80% (at least two).

The terrain is the fine dungeon generator with each place's own blocks (`Dungeons.THEMES.raid_*`),
dressed with an existing set (`dress`: manor = the Pyre's manor furniture, maze = jade temple,
fortress = ice barrow, catacombs = afterlife, observatory = glass labyrinth).

**Keepers** sleep at their posts and only wake when someone comes within 9 m, so you can slip past
them. When a hoard is unlocked while any ward burns, every keeper wakes (`RaidWorld.wake`) and the
place's guardians (`keepers` in the definition) appear by each hoard. The pill at the top of the
screen (`RaidStatus`) shows one mark per ward and how many still burn, or that the place is awake.

**Wards** (`RaidWard`) are put out with a held interaction. They are drawn per place: an iron
candelabra, an owl idol with glowing eyes, a stone brazier, a frame of hanging bone chimes, a
turning star over a pedestal.

## Chests

| Kind | Look | Items |
| --- | --- | --- |
| Worn Chest (62%) | brown wood, iron bands | 2 to 3 |
| Silver Chest (29%) | silver | 3 to 4 |
| Gilded Chest (9%) | deep red, gold | 4 to 5 |
| Hoard (62%) | dark iron and gold, story-chest size | 5 |
| Royal Hoard (29%) | violet and gold | 5 to 6 |
| Ancient Hoard (9%) | ivory and gold, a gold light column | 6, with a legendary now and then and a divine piece very rarely |

You can see a chest's kind before you open it. Hold the interact key to open; a hoard also takes a
Hoard Key from your backpack. A chest opens once per run and is shared by the party (it is a
public chest in the party's own instance, so nothing in it is soulbound to the opener). Its items are
**revealed one at a time** (`ChestReveal`) in a row of glass slots, each in its rarity's colour and with
its own sound (common, fine, rare, epic, legendary), with a held breath before epic and legendary
ones. Party members further than 20 m get a toast instead. Then the chest stays open and its items
wait in the bag panel.

Contents (`RaidLoot.roll`): mostly essences of the place's families, the place's own material from
silver up, boss essences in hoards, and sometimes gear (grade by the place), rare materials, pet
treats and feasts, brewed potions, pet eggs, stat elixirs (gilded and hoards) and Hoard Keys.

## Hoard Keys

`hoard_key` (slot "key", stacks to 8, gray bag): tradeable, sellable on the Market, kept through
campaign key purges. Every boss leaves one for each eligible player 10% of the time
(`Loot.HOARD_KEY_CHANCE`); chests find them too. NPC key traders and the Hunter sell and trade them
(docs/NPCS.md).

## Sounds

`python3 tools/build_raid_sounds.py` writes `assets/audio/raids/` and registers `raid.reveal_common`,
`raid.reveal_fine`, `raid.reveal_rare`, `raid.reveal_epic`, `raid.reveal_legendary`, `raid.unlock`,
`raid.ward_out` and `raid.wake` (sample-free, built on the fellowship sound helpers).

## Files and checks

`scripts/raids/` (sites, plans, world, server, loot, ward, entrance, chest target),
`scripts/ui/chest_reveal.gd`, `scripts/ui/raid_status.gd`; raid style in `DungeonLayout._raid`;
`DungeonWorld._populate` and `dress()` so a raid fills its own rooms. Checks:
`godot --headless --path . res://tools/raids/check_raids.tscn`. Entrance spots were picked with
`tools/raids/find_raid_sites.tscn` (flat, dry, 160 m from towns).

## Stealth

Keepers see in a cone in front of them (16 m, about 110 degrees) with a clear line across
the plan, and hear whoever is within 2.6 m (1.6 m crouched). While someone is seen or heard
their suspicion builds, faster close by and much slower crouched; out of sight it fades.
Full, the keeper wakes its pack (`RaidWorld.stealth_notices`, on the server; hits wake it at
once, as everywhere). Clients see a soft cone on the floor in front of each sleeping keeper
within 34 m, warm yellow turning red as it grows suspicious, and an eye over its head that
fills (`"sus"` events). The crouch key (Z, Controls) sneaks inside raid places only: half
speed, the character crouched low; the server is told (`crouch` action).

Not in this pass: extraction (loot is yours as soon as you take it).
