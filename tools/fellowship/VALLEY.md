# Fellowship Valley

The valley is a deterministic residential world in the Surface's 0.25 m voxels.
Its green floor is roughly 260 x 260 m; the complete mountain terrain occupies
352 x 352 m, rising roughly 40 to 80 m around the perimeter. The server constructs
only shared layout arrays, tree sites and collision boxes. It adds no scene nodes.

This guide is kept in `tools/fellowship` to respect the task's file ownership
restriction. It is the requested VALLEY.md handoff document.

## Layout

North is negative Z. The valley is an island in a calm sea (coast about 143 m out,
sandy beaches; `FellowshipValleyWorld.coast_depth`), with far mountain ranges across
the water as scenery only. A river runs from Willow Pond west of the Valley Green and
north between the northern plots out to the sea. Four timber bridges cross the river: the north loop
road and the north, west and south footpaths. All decks are real suspended terrain
voxels with an open riverbed beneath them; rails use the same layout boxes on the
server and client.

The loop road runs about five metres outside the plots' front edges. Its bends
and elevations follow `ROAD`. Four footpaths meet the round cobbled Valley Green.
The Green has an old oak, three benches, four flower beds, a notice board and the
travel waygate. Arrival is `(0, 0.75, 9)`. The gate stands at `(10, 0.75, 9)`, faces
north (`GATE_YAW = PI`) and currently sends players to `hall`.

Trees use Surface oaks, maples, blossom, birch and pine prefabs, with simple trunk
collision. Forests, flower meadows, bushes and mossy rocks fill the spaces between
plots. Tree placement reserves extra room for their crowns. Four existing duck
models wander within the pond and 28 small instanced fireflies drift in two groups.
The biome supplies warm afternoon lighting and fog to the normal Atmosphere and
VolumetricLight systems. The world does not install a competing environment.

## Plots

Indices are zero based. Each plot's origin is its ground-level centre, with local
+Z pointing toward the road. Every pad is exactly 48 x 48 m and level at its
declared Y coordinate. Its only terrain detail is a six-metre gravel driveway,
entering at local `(0, 0, 24)` and bending to `(-8, 0, 4)`. It extends to local
Z = 29 to join the road. Stone borders and lit corner posts stand outside the
pad; the front border leaves a seven-metre opening. Trees, rocks, flowers and
lantern props are excluded from the pad.

| Index | Centre X, Y, Z in metres | Yaw radians | Front |
| --- | --- | --- | --- |
| 0 | -62, 2, -94 | 0 | South |
| 1 | 0, 1.5, -94 | 0 | South |
| 2 | 62, 2.5, -94 | 0 | South |
| 3 | 94, 1.75, -31 | -PI/2 | West |
| 4 | 94, 1, 31 | -PI/2 | West |
| 5 | 62, 1.25, 94 | PI | North |
| 6 | 0, 0.75, 94 | PI | North |
| 7 | -62, 1.5, 94 | PI | North |
| 8 | -94, 2, 31 | PI/2 | East |
| 9 | -94, 2.75, -31 | PI/2 | East |

## Integration

- `FellowshipValleyWorld.is_valley(id)` accepts `fellowship_valley` and `fvl_` ids.
- `id_for(n)` returns `fvl_<n>`.
- WorldLoader selects kind `fellowship_valley` for these ids or `{valley = true}`.
- `plot_transform(i)` supplies the house's local-to-world frame.
- `plot_at(world_position)` returns a horizontal pad index, or -1 outside.
- `plot_root(i)` returns an empty client Node3D, directly under the world, at that
  frame. It returns null for an invalid index or a server-only layout.
- `waygate` is the client Portal. `GATE_YAW` rotates local +Z, just like plot yaw.
- Set `server_build = true` before adding the world to the tree on a dedicated
  server. Spawn, height, road, water and collision queries still work.
- `first_person_at()` returns false. House integration can override it later.
- `set_ambient_events(river_event, birds_event)` accepts GameAudio event ids after
  client ready. TODO: authored river and bird loop assets are absent from the
  current manifest; both hooks default to silence and stop their handles on exit.

The world owns no fellowship membership, house assignment or persistence logic.
Those systems can attach their houses and props to the plot roots. The valley
does not create houses, NPC interactions, enemies or ownership state.

## Editing and performance

`scripts/world/fellowship_valley_world.gd` owns all layout constants, the shared
one-metre sampled grid, material selection and deterministic scenery positions.
Edit `PLOTS`, `ROAD`, `FOOTPATHS`, `DRIVE`, `RIVER`, `BRIDGES`, arrival and gate
constants there. Move road anchors and drives together when moving a plot. The
current plot transforms are cardinal rotations; spacing, flattening and the
overlap check assume cardinal square pads. Heights should remain on 0.25 m steps.

`fellowship_valley_terrain.gd` follows the Pet Yard's SurfaceBlocks generator and
TerrainCache pattern. The cache key includes both the terrain and world scripts,
so layout edits invalidate cached chunks automatically. Dedicated layout data
is sampled once per process and reused by instances.

`fellowship_valley_dressing.gd` batches repeated stone, wood and lit post details
into MultiMeshes. `fellowship_valley_nature.gd` batches trees by prefab with near
and far meshes. Ground cover streams in 24 m chunks around the camera, with
bounded per-frame work and unloading outside the nearby ring. A single coarse
mountain mesh preserves the skyline beyond the quarter-metre terrain's range.
`fellowship_valley_life.gd` owns cheap wildlife animation and the audio hooks.
These builders use GameWorld's load-step queue to spread initial scenery work.

## Checks and still preview

From the repository root:

```sh
XDG_DATA_HOME=/tmp/voe_valley_check /home/hugo/Godot/godot_voxel_editor --headless --path . --import
XDG_DATA_HOME=/tmp/voe_valley_check /home/hugo/Godot/godot_voxel_editor --headless --path . res://tools/fellowship/check_valley.tscn -- --output=res://tools/fellowship/check_output.txt
XDG_DATA_HOME=/tmp/voe_valley_check /home/hugo/Godot/godot_voxel_editor --headless --path . res://tools/fellowship/check_valley.tscn -- --client --output=res://tools/fellowship/check_output.txt
```

The default check uses server_build, samples all ten pads including their edges,
tests plot lookup and overlap, runs a height-aware grid BFS from arrival to every
drive and bridge, and checks the full loop, mountain boundary, water and generated
deck voxels. `--client` also builds scenery headlessly, streams actual terrain,
checks plot roots and portal, and simulates pond wildlife. Failures return exit 1.

The still tool is provided for the user to run with a display. No windows are
needed for the checks, and none were opened during implementation:

```sh
/home/hugo/Godot/godot_voxel_editor --path . res://tools/fellowship/valley_preview.tscn -- /tmp/valley_overview.png 205 155 205 0 0 0
/home/hugo/Godot/godot_voxel_editor --path . res://tools/fellowship/valley_preview.tscn -- /tmp/valley_green.png -16 7 20 0 4 -3
```

Arguments are exactly `out.png x y z look_x look_y look_z`. The tool creates the
normal Atmosphere, loads visible terrain and scenery, waits for readiness, saves
one frame and quits. It reports a timeout or image-save failure with exit 1.
