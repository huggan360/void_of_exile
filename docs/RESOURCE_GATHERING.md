## 12. Resource Gathering & Materials

The Surface has seven small voxel gathering props. Hold the interact key within
3.5 m to Pick, Gather or Mine. Each harvest gives 1-3 items into the backpack,
a short particle burst and pickup sound, item-count toasts, and 3 account XP.

| Spot | Materials | Favoured ground |
| --- | --- | --- |
| Herb patch | Meadow Herb, occasional Rare Seed | Green regions, with small patches elsewhere |
| Mushroom ring | Glowcap | Jungle, Bluelay, Deep Dark and Moonmoor |
| Fallen log | Enchanted Wood | Woods, jungle, Emberleaf and Goldsteppe |
| Ore vein | Iron Ore, rare Rough Gem | Rocky, frozen and volcanic regions |
| Crystal cluster | Mana Crystal, rare Rough Gem | Rocky or magical regions |
| Bone pile | Bone Shard, sometimes Beast Hide near beasts | Wild pack territory |
| Glimmer stone | Magic Dust, rare Ancient Fragment in tier 2/outer regions | Higher tier and outer regions |

Common herbs, mushrooms, wood, ore and bones retain weight in every biome.
Higher tier and outer biomes favour larger harvests, crystals, glimmer stones
and rare bonuses. Bonus ingredients replace one normal item so a complete
harvest never exceeds three items. These are the existing `M_` material items
(stack 16); lower tier ingredients keep their house, construction, alchemy,
refinery, enchanting, research, pet progression and trading uses. Raid-only
silk, Whisperwood, Runeforged Steel, Ancient Bone Dust and Astral Shards remain
reserved for the later raid pass. Existing gray-bag material drops continue.

Placement uses the realm world seed and baked Surface map, with one site per
eligible 80 m cell and up to six deterministic attempts. Sites avoid towns,
beacons, roads, fields, water, cliffs, the Mother Mount, the Rootwell, features,
trunks and rocks. Low ground under the prop's footprint and shallow approaches
keep it reachable. Bone piles near planned beast packs may yield hides, even
after that pack has been killed.

The server validates realm, player state, distance and depletion and checks
capacity for the entire reward before changing anything. A full backpack gets
"Your backpack is full." and leaves the spot available. Each account has its
own 8-15 minute cooldown per site and realm seed, kept in server memory across
reconnects and character switches. Restarting the server clears these timers.
Other players can gather independently. The owner's resting props become dim
and lose their glowing details, then regrow. No shared depletion is broadcast.

`GatheringSpots` is a lazy data planner shared by client and server.
`GatheringView` streams at most 25 cells around the player, resolving one per
frame, using shared solid/glow meshes and materials with small interaction
targets. There are no gathering colliders, dynamic lights or persistent
particles. Headless servers instantiate no gathering view or art.

`GatheringServer` uses the existing reliable action/social channel:

```
action "gathering": ["sync", realm_id, ""] or ["take", realm_id, cell_id]
social: ["gathering", realm_id, seed, "sync", {cell_id: seconds_left}]
social: ["gathering", realm_id, seed, "taken", cell_id, seconds_left, {item_id: count}]
social: ["gathering", realm_id, seed, "error", cell_id, message, seconds_left]
social: ["gathering", realm_id, seed, "grown", cell_id]
```

Only the asking account receives state. Initial/re-entry sync contains active
cooldowns, not every spot. Regrowth sends one small event if the owner is in
that realm. No change to NetClient or InteractionTarget is needed. Account XP
uses `stats.xp_gained.emit(3)`, so the existing NetServer connection applies
account XP modifiers, Legacy points, account replication and save accounting,
without granting combat XP to the character.

Art uses the existing Surface `make_world_props.py` exporter with 1/16 m voxels,
native VOX axes, identical solid/glow frames and the VoxModel padding offset.
Rebuild only these assets:

```sh
PYTHONDONTWRITEBYTECODE=1 python3 tools/surface/make_gathering_props.py
~/Godot/godot_voxel_editor --headless --path . --import
```

Headless regression checks do not open the game, connect accounts or construct
terrain. They census placement and spacing, compare deterministic re-resolution,
exercise reward limits and rarity, reject full/partial-capacity harvests, test
server distance/realm/depletion/reconnect/regrowth, and load/mesh all 14 VOX files:

```sh
~/Godot/godot_voxel_editor --headless --path . tools/surface/check_gathering.tscn -- --dedicated
```
