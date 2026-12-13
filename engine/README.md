# Engine modules

C++ built into the game's custom Godot (4.7.2 + the voxel module), never loaded
by the project itself (`.gdignore`).

- `modules/voxel_surface`: `CastleVoxelGenerator` (2026-12-11), the Hollow Castle's terrain: a port of
  `CastleTerrain._generate_block` that CastleTerrain configures with CastleMap's arrays
  (`terrain_generator`, `native_config`). Check: `godot --headless --path . res://tools/check_castle_generator.tscn`
  (45k blocks, 0 differ). In GDScript the castle's first area took ~4.5 s to stream in (debug), in C++ ~0.9 s
  (`tools/probe/castle_stream_probe.tscn`, `--gd` for the script one).
- `modules/voxel_surface`: `SurfaceVoxelGenerator`, the Surface's terrain
  generator. A port of `IslandGenerator._generate_block` (and the SurfaceMap
  lookups it uses); IslandGenerator configures it with the baked map and every
  feature-shaped column (`native_config`) and uses it when the engine has it
  (`terrain_generator`), else the GDScript generator. Both must make the same
  voxels: `godot --headless --path . res://tools/check_surface_generator.tscn`.
  Change the GDScript and the C++ together, then run that check. The map size comes from
  `native_config().size` (3072 since 2026-11-25), so a rebake to another size needs no rebuild.

Build (editor and templates, the commits pinned in .github/workflows/engine_templates.yml):
`tools/release/build_templates.sh editor linux windows`. The workflow builds the
Windows template with these modules too; bump its ENGINE_TAG when they change.

`patches/voxel_*.patch`: our fixes to the pinned voxel module, applied by the build script and the
workflow after the checkout (`git apply`, made with `git diff` inside `modules/voxel`).
- `voxel_meshing_dropped_update.patch`: a mesh block whose data was unloaded before its queued update
  ran kept its "pending update" flag, so it could never remesh, and the editor build logged
  `has_block(anchor_pos, 0)` and `unordered_remove_value(blocks_pending_update...)` every time. Now the
  update is dropped and the flag cleared (loading the data again schedules a new one).
- `voxel_collision_first.patch`: the main-thread queue that applies finished terrain blocks was first come
  first served, so blocks a player stands near (collision) waited behind thousands of far visual-only updates
  and unloads; past ~20 m/s the ground's collision fell behind the player (2026-12-09,
  `tools/probe/collision_lag_probe.tscn`). Blocks with collision viewers now go first; visual-only updates and
  block frees go to the low-priority queue, which still gets the first quarter of each frame's budget so it
  never starves. A collision block costs ~2 ms to apply (Jolt builds its mesh shape when the body takes it),
  so project.godot's voxel/threads/main/time_budget_ms went 2 -> 4: solid ground 40 m ahead at 24 m/s,
  12+ m at 30 m/s (headless, debug build).

- `voxel_edge_mask.patch` (2026-12-11): `VoxelMesherBlocky.edge_mask_enabled` (off by default). For each
  full-cube face it writes which of its four edges are convex (the voxel's own face across that edge is visible
  too) into the vertex colour's alpha: `(mask * 8 + 4) / 255`, bits in world axes (see the patch comment). Blocks
  and SurfaceBlocks turn it on; `shaders/include/voxel_bevel.gdshaderinc` rounds those edges in the lighting
  (surface_terrain, voxel_terrain). An engine without the patch leaves alpha at 1, which means "no bevels".
  Review: `tools/review_voxel_bevel.tscn -- --shots=<dir>` (off left, on right).

- `voxel_budgeted_results.patch`: generation/meshing result delivery and mesh/collision installation
  share the configured 4 ms main-thread budget. Results may use half; installation gets the remainder,
  with progress guaranteed for at least one installation task. Previously results used up to 8 ms
  before installation used another 4 ms. Checks now run after each result. A single indivisible
  engine/physics/upload operation can still exceed the cooperative budget.

- `voxel_threaded_collision.patch` (2026-12-11): the meshing task (a worker) builds the block's
  `ConcavePolygonShape3D`; the main thread only attaches it. Together with
  `godot_jolt_threaded_shape_build.patch` (Jolt builds a concave shape's BVH as its data is set when that
  happens off the main thread) the ~2 ms per collision block left the main thread: collision under a
  runner went from 0.5 m ahead at 18 m/s to 40 m (collision_lag_probe, debug).
- `voxel_uniform_blocks.patch` (2026-12-11): `VoxelGenerator::get_uniform_block_hint` lets a generator say a
  block is all one value (air above the ground, rock deep under it) without generating it. VoxelTerrain
  (without a stream) then fills it on the spot instead of sending a task, and a mesh block whose data and
  neighbours are all one value gets its empty result at once instead of a meshing task (the blocky mesher
  makes nothing from a uniform buffer). Like Minecraft skipping empty sections: most of the Surface's
  tall view is air or rock. SurfaceVoxelGenerator and CastleVoxelGenerator implement the hint with the
  same test generate_block uses. At 30 m/s the generation queue went from ~34k to 0 and the ground stayed
  under the feet (it was missing 56-71% of ticks).
- `voxel_viewer_spread.patch` (2026-12-13, applied after voxel_uniform_blocks): a viewer crossing a block border
  brought ~2000 uniform blocks and ~600 mesh block views each way into one frame (12-20 ms stalls while walking).
  Uniform blocks are applied nearest first within a budget growing with the backlog (1-3 ms); mesh requests are sent
  within a budget; a visual-only viewer's mesh box changes go to a queue applied in order within a budget (collision
  viewers stay immediate); unloading a mesh block no longer scans the pending update list. `time_data_box_changes`,
  `time_mesh_box_changes` and `time_uniform_blocks` in get_statistics() (tools/probe/walk_frame_probe.tscn).
- `godot_*.patch`: fixes to Godot itself, applied at the engine root (build script and workflow).
