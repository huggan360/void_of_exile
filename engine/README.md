# Engine modules

C++ built into the game's custom Godot (4.7.2 + the voxel module), never loaded
by the project itself (`.gdignore`).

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
