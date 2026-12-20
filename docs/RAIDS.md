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

The fine terrain supplies the floor. RaidInterior supplies built walls, window openings,
roofs and each place's furniture; raids no longer borrow another dungeon's dressing.
The authored plan still owns navigation, wall collision and every interaction spot.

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

## Roofs and overhead sections

`GameWorld.roofed` opts a world into a reusable overhead section. `roof_cut_offset` defaults
to 2.5 m above the player's feet; override `roof_cut_height(at)` for another rule.
`roof_cut_window` defaults to 3.2 times the existing see-through window. All raid worlds
opt in, including the maze so its small pavilion can be cut while its paths stay outdoors.

GroundView sends the cut height and window size through the `roof_cut` global alongside
`see_through`. The shared `shaders/include/roof_cut.gdshaderinc` opens the roof above that height.
The opening feathers between 81% and 116% of the window radius. Every layer uses
the same pixel threshold so overlapping roof boards fade together. In raids,
`raid_section_blur.gdshader` softens the transition with a nine-sample screen filter
before transparent effects and the HUD. The center stays sharp. Tall landmarks such as
the orrery use a smaller fade in front of the player. A narrow band marks the cut. Shadows retain the complete roof. Switching
to shoulder view or another camera disables the section; leaving GroundView clears it.
Holding an interaction keeps the overhead section open. The shoulder camera
fades scenery between the lens and player. Motes around return holes swirl below
shoulder height to keep the view clear at arrival. Each raid has its own unexplored
fog colour, with discovery distance and coverage unchanged.

Voxel models use the same section instead of their small dither window in roofed worlds.
Their `actor` flag exempts characters, creatures and held equipment; projectiles retain
their existing exemption. Fine terrain has a `roof_cut_enabled` material parameter, set on
the dungeon's private material copy, so other terrain is unaffected. New raid meshes use
`raid_interior.gdshader`, which calls the same include. Other mesh shaders can use that
include and call `cut_roof(world_position, FRAGCOORD.xy, -VERTEX.z)` outside shadow passes.
This is a rendering section, not a change to collision or the authored floor plan.

## Interiors

`RaidInterior` builds client visuals from the existing 2 m plan cells. Closed cells along
room edges become masonry courses or leafy hedges. Rooms have roof slabs, beams, framed
window openings and corridor arches; manor arches also have open timber doors. Roofs
retain their exterior thickness beyond the cut. Simple merged runs of wall boxes are
created on both authority and clients. FineDungeonGenerator's `floor_only` option leaves
wall presentation to the builder, and the original fine floor stays collidable.

- Manor: tall packed library shelves with brass ladder rails, bedrooms and trunks, set
  dining tables and a long great-hall table, candles, window ivy and a pivoting bookcase
  at the vault mouth.
- Maze: clipped leaf clusters with subtle shader movement, broken columns, vines and
  large-eyed owl statues, plus a roofed pavilion and scattered gold in the central clearing.
- Fortress: snow only in the open courtyard and on roofs, dry barracks with bunks,
  weapon racks, barrels, barred cell alcoves, tower decks with beacons and a raised
  treasury portcullis. Its winch turns as the gate rises further on alarm.
- Catacombs: dark masonry crypts, stacked skull niches, open sarcophagi, burial cloth,
  bone-sorting tables, urns and a gently swaying bone chandelier carried by a crossbeam.
- Observatory: a stepped dome silhouette, floor and wall gear trains, a four-arm orrery,
  swinging pendulums and counterweights, a rear maintenance catwalk with stairs, telescopes and diagram-only
  star charts. All gears share a 0.18 m module; pitch radii and inverse tooth-count speeds
  keep neighbours meshing, with alternating direction and half-tooth phases.

### Dressing and light

The builder reserves interaction spots, places the rolled chests' settings and room
landmarks first, then fills wall edges and open patches. Each real chest has a brass
border and rear lighting with the latch facing an open approach. Open boxes spilling
coins beside the main hoard are scenery. The loot roll, server positions and map are unchanged.
Candle, torch, window and fire lights share nearby pools, cast no extra shadows and
fade between 28 and 38 m. The existing room lights provide fill.

The opaque instance colour stores a finish index in its unused alpha channel.
The shader uses local face coordinates for timber grain, woven cloth, metal edges
and stone flecks, keeping patterns attached to moving mechanisms. Fine detail
fades with distance.

Shallow relief comes from offset masonry, uneven planks and slabs, recessed square
inlays and broken edges. These visual layers leave the collision plane level. The
guard cones sit above the paving. Each place has its own landmarks for orientation.

- Manor reading desks frame the entrance. A library nook faces the laid banquet table
  across the red runner. Brass chandeliers hang over the three main halls.
- Maze flower colours change by quadrant. Drifting fireflies, ivy, torchlit owl plinths
  and a broken sun wheel mark the route into the treasure court.
- Fortress supply stacks, palisades and plain burgundy standards surround the snowy
  compass yard. Tracks cross the courtyard between the raised braziers.
- Catacomb chimes hang from arches, with paired tombs and skull pillars in the ossuary.
- Observatory planets span 2 to 2.66 m. A raised semicircular gallery and two stairs
  flank the orrery. The floor train has 56, 28 and 44 teeth, the wall train 44, 28 and 40.

Static boxes are batched by 16 m tile and material into MultiMeshes. Each animated assembly
owns batched geometry; teeth, books, leaves and skull parts are never individual nodes.
Only assembly transforms change each frame. Furniture placements reserve all chest, ward,
post and exit aprons. Furniture and upper maintenance walks are scenic; the raid's playable
floor and navigation remain on the authored ground level. Dedicated servers skip the visual
builder entirely and retain only wall collision and guard navigation.

## Guards and stealth

`RaidGuards` runs only on authority. Its two AStarGrid2D grids follow open 2 m plan cells
without diagonal corner cutting. The patrol grid excludes each entry area, including
the exit portal. Investigation and pursuit can use the full grid. Guards cannot see
or hear a player in the entry area. Deliberately hitting a guard still raises the alarm.
Patrol leaders pause for two seconds to scan at waypoints. Uninterrupted sight of a
standing player 8 m away fills suspicion in 3.2 seconds. Hearing alone builds it more slowly. Each pack gets a `pack.patrol` adapter, using Enemy's
existing idle movement and facing. Groups loop between their post and nearby posts/rooms, following their living leader with spacing;
every fourth group remains at its post and slowly scans the approaches. Packs appear at
48 m, before their cones become visible, and the alarm expands that to the whole instance.

Guards progress through patrol, suspicious, investigate, alerted, search and back to patrol.
They stop and face a contact before approaching its last seen spot. Perception checks every
player, not just the nearest: 16 m sight, about 110 degrees across, with a clear line through
the plan, plus hearing within 2.6 m (1.6 m crouched). Suspicion builds more slowly against
crouched players and fades after losing contact. A full meter or a hit raises the shared
alarm through `EnemyPack.alert` and `RaidWorld.wake`, including packs that have not spawned.
A warded hoard uses that same alarm. Hoard guardians are called once per run.

A guard with sight fights using its normal attacks. Without sight it follows the shared
last known location along the plan, then searches for seven seconds before resuming its
route. Pursuit ends after eighteen seconds without a local sighting once the shared sighting has also expired. The place's `woken`
flag remains set for the HUD and late arrivals, but does not grant permanent sight through
walls. Sight checks run at 5 Hz; paths refresh at most once per second and advance by cursor.

Clients mirror Enemy position, facing and combat state. Existing `sus` events still drive
the yellow-to-red floor cones and filling eyes. Searching and patrolling guards can show
cones again after an alarm. The HUD pill keeps its ward marks and permanent awake state;
a guard alarm has its own message rather than claiming someone opened a hoard.
The crouch key (Z, Controls) still halves speed inside raids and uses the server's crouch state.

The raid checks also construct every visual interior headlessly, check batching and gear
ratios, verify chest approaches, entry protection and midrange suspicion, traverse every patrol loop, and exercise investigation, a cross-pack alarm, late
spawns, search and return to patrol. No display capture is required.

Not in this pass: extraction (loot is yours as soon as you take it).
