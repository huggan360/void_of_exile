# The world

Three places to play: the Tavern (home), the Surface (the realm everyone shares) and the Astral Reach
(open space with planets). Dungeons, including the Theory of Everything (`docs/dungeons/`), open from them.

## The Surface

A 4096 x 4096 m world in 0.25 m voxels, baked offline and streamed in (3072 m until 2026-12-07, 2048 m until
2026-11-25). It is a fixed, hand-shaped world: the same in every realm, built once by the baker and shipped
in `realm/surface/`. Only where the wild packs live is rolled per realm.

### The Mother Mount (2026-12-07)

The middle of the woods rises into the Mother Mount (`tools/surface/mother_mount.py`): wide grassy shelves on
stone risers from its foot (560 m out) to a summit plateau at about 198 m. No road climbs it (the user,
2026-12-07): you climb on foot. Four cobblestone stairways climb along the first cliff face in two flights to a
cobbled ring road on the first shelf. Above them every higher wall has a stone flight at each stairway's bearing,
cut into the wall and running along it with a landing halfway, switching back the other way on each shelf and
joined to the next by a gravel walk across the shelf; a little stone stair winds about 160 degrees round the
summit cone in its wall, with a landing at each third and the Mother Tree's root arches over it. The baker
slides a flight along its wall until it truly climbs, keeps it off rivers and terrace villages and never lets
two stairways share a stretch of wall. The stairs' parapets are terrain voxels that step with them
(`SurfaceMap._stair_parapets`: a mortared stone body under pale capstones, standing on the step beside it, a pier every 3 m, on the open
side only; the cut wall is the other rail). Four terrace villages on the shelves (Rootstep, Lumenrise,
Petalfall, Highbough) join the nearest flight on their shelf by gravel spurs. Springs on the summit's rim feed
rivers that cascade straight down the mountain, falling over every riser as waterfalls, clear of the stairways
and cave mouths; paths that meet them cross on bridges. Natural steep ground blends into fine 0.25 m slopes
(`SurfaceMap.SMOOTH`, also in the C++ generator); built ground and real cliffs (over 8 m a step) stay sheer.
Its shelves grow cherry blossom (`IslandGenerator.MOUNT_TREES`). The capital, Hearthwick, stands on a level
riverside site at (664, 600), connected to the foothill roads.

On the summit stand the Mother Tree and its temple:
- `MotherTree` (scripts/world/mother_tree.gd): the tree in 1 m voxels (`tools/surface/make_mother_tree.py`,
  run by the baker into `realm/surface/mother_tree/`): silver-lilac bark, a self-lit violet crown with glowing
  flowers, a 2 m copy past 380 m, and root arches (0.5 m voxels) over the road's upper turns. Its magic is
  ghostly golden light (`shaders/spirit_stream.gdshader`) seeping out of the ground at the root tips and
  spiralling up the trunk into the crown, a golden mist at its foot, rising motes and falling petals.
  It collides with capsules from `tree.json`.
- `MotherTemple` (scripts/world/mother_temple.gd): a round open shrine in marble, engraved stone and gold, a
  frosted-glass orb (`WizardOrb`) over its altar, banners and holy-fire braziers at the way in.
- `MountRoad` (scripts/world/surface/mount_road.gd): lantern posts, parapets along drops, banner archways.

### The Rootwell

`MountainCavern` carves a natural chamber beneath the mountain using the same column segments in the native
and script generators. Its irregular vault slopes down towards rocky lake shores, with stalactites and
massive stone pillars. Four mouths open in the face of the mountain's first riser, apart from the exterior
stairways: the baker slides each along the foothill to a true cliff (13 m over the foothill, and as high all the
way in, so no roofless trench is ever cut) and cuts a flat gravel yard at its foot (`portal` in surface.json); a
gravel road leads along the foothill from each stairway to its yard. Inside, an arched passage (about 9.5 m high
at the mouth, rising inward) runs level with the timber walkway on a rock floor just under the planks, and breaks
off as a ledge where the chamber opens. The roof keeps at least 4 m of rock under the ground above everywhere.
Inside, the camera goes over the shoulder (`IslandWorld.shoulder_view_at`). The player is held on the walkways
(`IslandWorld.cave_deck`) even before their collision has streamed in.
Suspended, gently sagging wooden bridges meet at a central hub 22 m above the underground lake. Rest platforms
have perimeter guards and clear openings aligned with the bridge arms; decks and rails are collision voxels.

`CavernHub` adds ceiling ropes, timber braces, warm lanterns, waterfalls, crystal and mushroom gardens, and
seating around map, tea, repair and supply stations. The Mother Tree's roots break through the vault and reach
down into the lake (0.75 m voxels, built once and cached), golden spirit light climbing each from the water;
crystal clusters hang from the vault; lanterns hang on ropes along every bridge; the lake glows with drifting
caustic veins under a low mist (`shaders/cave_water_glow.gdshader`); shafts of daylight fall through cracks in
the vault (`shaders/light_shaft.gdshader`); fireflies drift over the water. Besides its main pillars the
chamber has natural columns wherever the bridges leave room, and a second, finer field of stalactites. The furniture is voxel art generated by
`tools/surface/make_world_props.py`. Structural beams and cave plants use instancing. Matching distant cave
and bridge meshes retain the whole chamber beyond the native terrain's range. Outdoor terrain and forest
rendering pause while the player is deep inside; the surface above remains intact.

### The far view

Native quarter-metre terrain blends into `MidTerrain` tiles at 1 m and 2 m resolution, then the whole-map
16 m `FarTerrain` mesh. Coverage follows completed tiles, so streaming does not expose holes or warp the
landscape. Middle tiles use the actual terrain material, road details and finished ground heights.

`FarForest` uses the real tree sites and species: full trees transition to half-resolution voxel models,
then to directional impostors beyond 320 m. Their atlases are baked from the actual voxel models by
`tools/surface/bake_forest_impostors.py`, with eight bearings and three elevations. No generic box trees.

### Towns

Fewer and bigger since 2026-12-07: the capital, three towns, a village or two per biome, a few farmsteads and
the terrace villages. Capital and towns have stone sidewalks along their streets, a fan-cobbled or tiled
market plaza ringed with stalls, and an inn; every village has an inn. In towns, river banks are sidewalks.

Trades (2026-12-11, `VillageFeature.from_baked`): the barkeep stands behind the counter inside the walk-in bar
(`indoors`: TownNPC never snaps them to the street grid), which has three beer taps, stools and counter spots
for mugs on every peer (`VillageHouse._bar_service`); the smith works behind the anvil inside the open forge
(`SMITH_AT_ANVIL`). Market stalls with shopkeepers (`MARKET_SHOPS`: four in the capital, two per town by its
land, one in about half the villages) stand on the plaza's inner rim; buying needs no server-side keeper. The
Crystal Blessing and its magician stand on the plaza's edge between the streets, the magician behind the orb
(and the library behind him) facing the square (`CrystalShrine.town_site`). Seats and taps only drawn on
clients (street, river and Rootwell benches, bars) use portable keys that carry their spot
(`LeisureFurniture.portable_key`), so the server can seat you there. Check: `tools/surface/town_census.tscn`
(headless list) and `tools/surface/town_review.tscn -- --shots=<dir> --views` (overheads and eye-level views).

### Real materials

`tools/materials/import_materials.py` imports the bought material packs (Desktop zips) at game sizes:
`assets/materials/terrain/` (24 layers, a Texture2DArray each for albedo+roughness and normals) and
`assets/materials/props/` (1024 px albedo, normal, AO/roughness/metal). Blocks listed in
`SurfaceBlocks.SURFACE_TEX` draw with a layer (realness 0 keeps the palette's colours with the texture's light
and shade, 1 shows the texture's own); grass keeps its painted voxels on purpose. Meshes use
`WorldMaterials` (scripts/world/world_materials.gd); the prop kit is `WorldProps` (lantern posts, fire poles,
stone posts and walls, banner archways, orb pedestals, obelisks, cherry trees).

### The world editor and plan.json

`realm/surface/plan.json` is the hand-made part of the world (`WorldPlan`): placed props, moves of the tree and
temple, and town positions the baker uses on its next bake. Open `tools/world_editor/world_editor.tscn` in the
Godot editor: it shows the far map, streams real voxel terrain round the editor camera, builds the tree, temple
and road, and makes every prop a `PlanProp` you can move, turn and set up in the Inspector. Its Inspector
buttons include Load world, Save plan, Add prop, Add Road, Copy baked roads and Rebake the terrain (opens a
terminal, about 8 minutes). Roads are editable Path3D curves saved into the plan; rebaking saves the plan first.

Sculpt and paint (the Inspector's "Sculpt and paint" group, with the World Painter plugin in
`addons/world_painter`): pick a brush (raise, lower, smooth, flatten, paint), its radius and strength and a
ground material, then left-drag on the land in the 3D view (the right button still turns the camera; a gold
ring shows the brush). Edits change the baked map columns and the terrain regenerates where you worked; Undo
last stroke takes a stroke back. Save terrain edits writes `realm/surface/edits.bin.gz` (the baker re-applies it
after every bake, `apply_edits`) and patches the live height, ground, shape and tile layers, so the game shows
the change without a rebake (the map picture and far view catch up on the next bake). `TerrainBrush`
(tools/world_editor/terrain_brush.gd) does the work.

### Enemies

Wild packs are planned once per realm (`IslandGenerator.plan_wild_packs`, from the record's `spawn_seed`): each
biome gets about 110 packs per km2 of its land (36 until 2026-12-09, when the user barely met enemies), split
among its species by their densities (that is each species' cap), on walkable ground away from towns, roads,
water and features, at least 30 m apart. Spots are drawn from the biome's own land, so small biomes (Shores, Deep
Desert) fill up too. That is about 1,000 wild packs and 3,000 enemies per realm, plus about 180 at features.
They never respawn: kills are saved (`cleared_packs`, `pack_survivors`; site ids `wild2_<n>`), so a realm can be
cleared; a new realm rolls new spots. Packs that live at features (lords, ruins, tide rocks) work as before.

No-go zones (`IslandGenerator.enemies_allowed`, for wild and feature packs alike): the Mother Mount and the
Rootwell beneath it (everything within `MOUNT_NO_ENEMIES` = 450 m of its centre, past the first riser and the
cave mouths' yards; the foothills are open), towns (`TOWN_PACK_MARGIN`) and travel beacons
(`BEACON_PACK_CLEAR` = 45 m).

### Gathering materials

`GatheringSpots` resolves one seeded site per eligible 80 m cell on demand. It
reuses the Surface's pack exclusions and tree/rock sites, avoiding towns,
beacons, the Mother Mount/Rootwell, roads, water and steep ground. Herbs,
mushrooms, logs, ore, crystals, bones and glimmer stones vary by biome; common
ingredients remain everywhere and outer biomes give richer, rarer yields.
`GatheringView` streams a five-cell-wide ring, one cell per frame, with shared
solid/glow VOX meshes and held InteractionTargets. Servers build no gathering art.

The `gathering` action checks realm, distance, cooldown and full backpack capacity
before giving 1-3 items and 3 account XP through the existing XP signal path.
Cooldowns last 8-15 minutes per account/site/realm seed in server memory, survive
reconnects, and only replicate to that account. The client dims resting props and
hides their glow; successful gathers play a small burst, pickup sound and toasts.
Assets: `props/surface/gathering/`, rebuilt by
`PYTHONDONTWRITEBYTECODE=1 python3 tools/surface/make_gathering_props.py` using the
Surface VOX exporter. Data/authority/art checks: `tools/surface/check_gathering.tscn`.
See `docs/RESOURCE_GATHERING.md` for the section 12 design and wire format.

### Credits

Terrain and prop textures: PBR Texture Pack (Tiles_02) by Julio Sillet (https://www.artstation.com/juliovii),
CC BY 4.0; the other material packs bought by the developer. Magic effects: the Binbun3D packs (CC0).

The old island sits in the middle; an outer ring holds five more biomes (the inner biomes' pull fades past
~1000 m, `OUTER` in the baker): Moonmoor (moonlit heath, NW), the Shatterpeaks (crystal highlands, N), Emberleaf
(autumn forest, SE), Goldsteppe (savanna, S) and the Pale Ruins (marble ruins in pale dunes, W). Their ground
(SurfaceMap.Mat 36-45, SurfaceBlocks MOOR_GRASS_FINE..STRATA_MARBLE), trees and props (make_surface_models.py),
creatures (`OuterBiomeEnemies`) and BiomeDefs (ids 11-15) are new. Noise scales with the map (`SCALE`) so
features keep their size in metres. The C++ generator takes the size from `native_config.size`.

| Piece | Where | What it does |
| --- | --- | --- |
| Baker | `tools/surface/bake_surface.py` | numpy, about 8 minutes at 4096 m. Continent, the Mother Mount, islands, biomes, terraced hills, Fosen mountains, Doom volcanoes, rivers, lakes, waterfalls, settlements, roads, bridges, fields, glades, the launch pad. Writes `realm/surface/` |
| Models | `tools/surface/make_surface_models.py` | Trees, bushes, stones, Deep Dark swamp growth and Doom structures (`obstacles/surface/`), barns, tents, windmills, haunted houses (`props/surface/`). Run before the baker |
| Map reader | `scripts/world/surface/surface_map.gd` | Loads the baked layers once; voxel heights, stone walls, beams and fences |
| Generator | `scripts/world/island_generator.gd` | Fills voxel columns from the map; plans trees, obstacles, packs and lamps from the realm seed |
| Blocks | `scripts/world/surface/surface_blocks.gd`, `shaders/surface_terrain.gdshader` | Every block in one material, one draw call per chunk |
| Water | `scripts/world/surface/surface_water.gd` | River and lake sheets that slope downstream, waterfalls, mist |
| Flora | `scripts/world/surface/surface_flora.gd` | Instanced trees (half-resolution beyond 128 m), ground cover on clients only; leans away from players and creatures |
| Deep Dark glow | `scripts/world/surface/deep_dark_glow.gd`, `shaders/deep_dark_model.gdshader` | Client pink/lime ripple chatter through instanced plants and obstacles; four-second walking trails in the flora shader |
| Fog | `shaders/surface_fog.gdshader`, `scripts/fog_of_war.gd` | Volumetric fog over Doom, Bluelay and the Deep Dark |
| Towns | `VillageFeature.from_baked()` | Capital, towns, villages and farmsteads from the baker |

The terrain node is scaled by 1/4, so the voxel terrain works in voxels and the game in meters.

Voxels come from the engine's C++ `SurfaceVoxelGenerator` (engine/modules/voxel_surface, a port of
`IslandGenerator._generate_block`, configured by `IslandGenerator.native_config()`); an engine without it
falls back to the GDScript generator and its disk cache. Change both together and run
`tools/check_surface_generator.tscn` (every voxel must match). Grass, flowers and water chunks are gathered on
worker threads, and town walking grids are built ahead on workers; `tools/bench_surface_stream.tscn` times it.

To change the Surface: edit the baker (or the models tool, then run both), run
`python3 tools/surface/bake_surface.py` (`SURFACE_OUT=<dir>` bakes elsewhere, to compare with `realm/surface/` first;
the bake is deterministic, so an unchanged baker reproduces it byte for byte). `SEED` in the baker shapes the
land, `WorldServer.MAP_SEED` places trees, obstacles, packs and features. Campaign anchors can name
`{glade = "<town>"}` or `{glade = "<town>", along = 0.4}`.

Getting round (2026-11-25): each biome has a travel beacon (the baker's `beacons` pass: a few metres off a road,
level ground, near the biome's main anchor; IslandWorld draws a solid obelisk with a crystal and a pillar of
light). On the big map (M) everyone on the Surface shows as a gold dot (RealmTravel's roster, every 2 s); rest on
a beacon or a player to see the name, click to go there (server actions `beacon` / `map_tp`, one shared 10 s
cooldown). Town markers show only towns with a steward (where you can set home), and your home.

Paths: a road's cut or fill slopes back to the land at about 1:2 (`SLOPE_RUN`), never a wall beside it. Stairs
up stone walls are built out from the wall on the low side as a ramp that ends level with the plateau edge (the
plateau is never cut into), at most one flight per 22 m of wall. Stair rails and bridge decks are fitted to the
finished ground at the end of the bake (`stair_rails`, `deck_finish`), so nothing hangs in the air; decks reach
five metres past the water and lie on the ground at their ends. A bridge is never laid inside another: a path
whose crossing comes within reach of an existing bridge (two paths merging at a river) shares it.

On foot, V switches between overhead and over the shoulder (no first person outdoors); depth of field keeps
the area round the character sharp.

The Deep Dark is a black haunted swamp. Its ground is soft bog (`DEEP_STONE_FINE`: black peat and moss with
faint green glints, never rock-bumped). Black swamp willows hung with moss, broken snags with teal shelf
fungus, green glowing crystals, old graves and a few pink crystals and lantern trees stand in it. Glowing grass,
flowers and bells grow in patches (`SurfaceFlora.glow_region`, about 20 m across); between them the bog is dark
reeds and moss. The baker's `haunted_swamp` pass (its own seed, so nothing else moves) adds Gloamhollow, four
haunted houses round a dark cobbled yard, and The Drowned Chapel, and joins them to the fortress gate and the
nearest road with dark cobbled paths. Haunted hamlets (`"haunted": true`) have green lights and no residents;
`no_farms` takes up fields that spilled into the Deep Dark or Doom. Doom keeps fewer trees and rocks and
gains obsidian spikes, broken basalt pillars, a giant ribcage and fire braziers.
IslandWorld owns the client-only GlowRipples controller:
streamed batches register a few glow sources, nearby sources chatter every 1.8 to 3.6 seconds, and unloading
removes them. A 32-position ring tracks walking by the local player and one nearby player; only glow plants
read it, lighting their accents within 1.4 m and fading over four seconds. Emission supplies the light without
extra OmniLights.
Check the dressing, shader compilation and streaming cleanup headlessly with `tools/surface/check_deep_dark.tscn`.

## The Astral Reach

Open space with round planets, reached by ship from the Surface's Skyward Launch Pad or the Tavern.

- **Layout** (`SpaceLayout`): each planet's town (`TOWNS`), fortress (`FORTS`, near the top so realm combat
  works there), four story places and 3 to 11 scattered villages, all levelled into the terrain.
- **Planet art** (`tools/space/make_planet_models.py`): flora, houses, landmarks, landing pads, Nexus pieces.
  `SpacePlanet` builds a town or village only within 650 m of the camera and frees it past 850 m. Flora streams
  in 220 m patches with full models near (130 m) and coarse copies beyond; ground cover is tiled on worker
  threads. Water per planet: Tidewell's sea, lakes elsewhere.
- **Asteroids** (`SpaceLayout.asteroids()`, drawn by `SpaceBackdrop`): voxel rocks from `AsteroidModels`
  (3 rock, 2 crystal and 2 giant shapes, each at three voxel resolutions), batched per 3 km cell; each batch
  swaps to the LOD its nearest rock needs (full under 1.4 km, middle under 4.2 km, giants 2.5x further).
- **View distance** (Options -> Graphics, `GraphicsSettings.view_scale()`): Short / Medium / Far scales
  Surface flora, obstacles, the client's chunk ring and terrain, and planet flora, ground cover and towns.
- **Combat** on each planet's top (`SpaceLayout.COMBAT_CAP`) works like the realm. 32 planet creatures, 3 to 4
  per planet with a god each (`scripts/enemies/space_enemies.gd`); gods drop their planet's fortress key.
- **Fortresses** (`scripts/space/planet_strongholds.gd`): Rose Bastion (Queen Briarrose), Amber Ziggurat
  (Aurum), Shattered Observatory (Selenarch), Rotting Hive (Brood Matriarch), Stormeye Citadel (Vaelith), Veiled
  Shrine on Shardheart (the Veiled Herald; mission 6 finds its key at the heart shrine). Sealed
  until a key is turned, barred while the boss fights, not saved between loads. Bosses in
  `scripts/enemies/planet_bosses.gd` and `scripts/enemies/bosses/`: four stages each (100-75-50-25%), solo HP
  36k / 52k / 68k / 84k / 100k (Veiled Herald 50k), each with a status-effect shot in its last stage. Vaelith's
  second stage binds it to eight squid arms (`vaelith_arm` bodies, only hittable while down, hits pass to
  Vaelith). Their projectile models come from `tools/make_space_boss_projectiles.py`.
- **Ship netcode**: everyone sees a ship interpolated 0.15 s in the past (`SpaceShipView`), except its pilot, whose
  client flies it ahead on its own helm input and replays what the server hasn't flown yet on each snapshot
  (`ShipPrediction`; snapshots carry the last helm input number and the ticks flown on it).
- **Camera**: V toggles overhead and over the shoulder; first person only indoors (ship rooms, the diner, the
  Nexus's Lantern Bar, the Lantern City's shops).
- **Campaigns** (`scripts/campaign/`): the Reach tales run in private spaces. Mission 6, The Eye Behind the
  Stars, ends at the Veiled Herald on Shardheart and Vaelith on the Pale Eye; its films are shot in the real
  places (cutscene shots with `space = {planet, at, from, to, look}`, actors from `CutsceneActors`).

### Known gaps

- `reach_kill` and `reach_repair` (Lantern Road, Shardfield tales) haven't been replayed online since the brood
  rework.
- Ships vanish when the Reach unloads or the server restarts.
- Planet terrain is smooth, not block-stepped; flora and props are voxel.
- The voxel module prints harmless `!is_inside_tree` errors from `direct_static_body.cpp` on clients.

## Light

- **Ambient occlusion**: the voxel meshers bake corner shading into every block (free), and SSAO adds contact
  shadows under creatures and props (Options -> Graphics -> Ambient occlusion).
- **Volumetric light** (`scripts/effects/volumetric_light.gd`, owned by the Atmosphere; Options -> Graphics ->
  Volumetric light, Off / Low / Medium / High). Two layers: a thin sun haze round the player
  (`shaders/sun_haze.gdshader`, a FogVolume in the engine's volumetric fog) that the sun's shadows cut into
  beams and lamps glow in, on the Surface, in the Tavern and on planet ground; and `SunShafts`
  (`scripts/effects/sun_shafts.gd`, compute shaders `shaders/sun_shafts*.glsl`), rays from the sun past
  anything against the sky, at a quarter (High: half) of the screen, skipped when the camera faces away from
  the sun. SpaceBackdrop reports the Haven sun each frame. With the setting on, distance fog also takes the
  sky's colour and a glow toward the sun.

## Versions that matter here

`WorldServer.LAYOUT_VERSION` (9 since the 4096 m Surface with the Mother Mount) archives saved world progress
when coordinates change. `Net.VERSION` (0.15.0) must match between clients and servers.

### Sky and Tavern finish (2026-12-10)

Surface/Tavern planets use their relative angular sizes without the previous
threefold enlargement. Daylight strongly scatters their surface and hides the
dark hemisphere in the sky; night restores phase, clouds and surface detail.
Atmospheric rims are thin, and rings have much lower daytime contrast. Visual
reference: [Hello Games' No Man's Sky gallery](https://www.nomanssky.com/2017/08/your-atlas-rises-screenshots/).
`tools/sky_review/sky_review.tscn` renders fixed day/night compass views.

The Tavern has its own cached block mesher: stone-tile plazas, gray cobbled
lanes, dark stone coping and wooden pier blocks use albedo, normal and ORM
textures. Its grass retains the original voxel material. Benches retain their
voxel geometry and seating with muted wood material. Surface decorative
non-colliding wall overlays are removed from town, river and mountain-road
dressing; voxel terrain and structural barriers are retained.

Portal pillar geometry now measures both sides from voxel centres (`x + 0.5`),
matching the arch and runes. `tools/make_portal.py` regenerates the source model.
The opening is a dark animated well with fine violet filaments, smoke, a broken
orbiting sigil and a narrow rim. It uses one opaque shader without screen
reads or additional lights. `tools/tavern_finish_review.tscn` captures the real
courtyard, promenade and portal for material review.

### Shoulder aiming camera (2026-12-10)

Third person now uses a shared right-shoulder combat pose on ground worlds
and planets: 1.6 m to the side, 0.95 m above the eye anchor, 6.5 m back, with
a 62-degree FOV. The character sits left of the central aiming lane. Shots
still originate at the character and converge on the camera's crosshair hit;
near cover continues to block the projectile even when the camera sees past
it. Character-focused depth of field is disabled in this combat view so the
target stays sharp. A 0.2 m sphere sweep protects the camera near walls and
corners, replacing the centre-only collision ray. Existing follow smoothing,
overhead mode and first-person room transitions remain in use.

Checks: `tools/test_shoulder_aim.tscn` and
`tools/test_dungeon_camera_exploration.tscn`. The actual Tavern shoulder and
shooting framing can be rendered with `tools/preview_shoulder_aim.tscn`.
