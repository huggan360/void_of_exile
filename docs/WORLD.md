# The world

Three places to play: the Tavern (home), the Surface (the realm everyone shares) and the Astral Reach
(open space with planets). Dungeons, including the Theory of Everything (`docs/dungeons/`), open from them.

## The Surface

A 4096 x 4096 m world in 0.25 m voxels, baked offline and streamed in (3072 m until 2026-12-07, 2048 m until
2026-11-25). It is a fixed, hand-shaped world: the same in every realm, built once by the baker and shipped
in `realm/surface/`. Only where the wild packs live is rolled per realm.

### The Mother Mount (2026-12-07)

The middle of the woods rises into the Mother Mount (`tools/surface/mother_mount.py`): wide grassy shelves on
stone risers from its foot (560 m out) to a summit plateau at about 198 m. A cobbled road with stone sidewalks
spirals up it (2 km at an 8% grade, `mount_road` in the baker), cutting the risers behind stone retaining
walls; four terrace villages on the shelves (Rootstep, Lumenrise, Petalfall, Highbough) join it by spurs.
Springs on the summit's rim feed rivers that fall down every riser as waterfalls. Its shelves grow cherry
blossom (`IslandGenerator.MOUNT_TREES`). The capital, Hearthwick, lies at its southern foot where the road starts.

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

### The far view

`FarTerrain` (scripts/world/surface/far_terrain.gd): the whole map as one 16 m mesh coloured by the world map,
sunk under the real voxels near the camera, so the land runs on to the horizon (from the summit you see it all).

### Towns

Fewer and bigger since 2026-12-07: the capital, three towns, a village or two per biome, a few farmsteads and
the terrace villages. Capital and towns have stone sidewalks along their streets, a fan-cobbled or tiled
market plaza ringed with stalls, and an inn; every village has an inn. In towns, river banks are sidewalks.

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
buttons: Load world, Save plan, Add prop at the Viewer, Rebake the terrain (opens a terminal, about 8 minutes).

### Enemies

Wild packs are planned once per realm (`IslandGenerator.plan_wild_packs`, from the record's `spawn_seed`): each
biome gets about 36 packs per km2 of its land, split among its species by their densities (that is each
species' cap), on walkable ground away from towns, roads, water and features. They never respawn: kills are
saved (`cleared_packs`, `pack_survivors`), so a realm can be cleared; a new realm rolls new spots. Packs that
live at features (lords, ruins, tide rocks) work as before.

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
| Flora | `scripts/world/surface/surface_flora.gd` | Instanced trees (coarse copy beyond 75 m), ground cover on clients only; leans away from players and creatures |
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
five metres past the water and lie on the ground at their ends.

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
