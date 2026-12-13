# Progression checks

Run from the game root with `~/Godot/godot_voxel_editor` (Godot 4.7.2 with voxel support).

```sh
~/Godot/godot_voxel_editor --headless --path . --import
~/Godot/godot_voxel_editor --headless --path . tools/legacy/check.tscn
~/Godot/godot_voxel_editor --headless --path . tools/legacy/world_check.tscn
~/Godot/godot_voxel_editor --headless --path . tools/legacy/preview.tscn
python3 tools/legacy/run_online.py
```

- `check`: milestone/cost/leaf rules, conditional stats, active effects, temporary-source replication, blessing budgets, grade protection and deterministic equipment/egg ownership isolation.
- `world_check`: capsule/wall/barrier checks, dash movement bounds, every Surface plaza's crystal/magician footprint, and Astral authority anchors.
- `preview`: real Character / Legacy / Map widgets, inventory capacity, locked and changeable choices, minimap restoration, compact square cooldown cells, circular loaders, active red overlays, separation from resource bars and the Blessed badge.
- `run_online.py`: creates a temporary account database with a low-level account granted 25 points and a local HTTP service, starts a dedicated game server and client as fixture account `p2`, exercises actual purchases, swaps, cooldowns, physical Shift dashing while walking, 100 MP payment and the absence of an account dash cooldown, activation sounds and red HUD overlays, proximity checks and blessing persistence across character switches, verifies the database, and cleans up only its own child processes. It never uses the production service. Logs are in `~/tmp/legacy-online-latest`.

Rendered UI previews:

```sh
~/Godot/godot_voxel_editor --path . tools/legacy/preview.tscn -- --tab=0 --shot=/absolute/character.png
~/Godot/godot_voxel_editor --path . tools/legacy/preview.tscn -- --tab=1 --empty --shot=/absolute/tree.png
~/Godot/godot_voxel_editor --path . tools/legacy/preview.tscn -- --tab=1 --picker --shot=/absolute/abilities.png
~/Godot/godot_voxel_editor --path . tools/legacy/preview.tscn -- --tab=2 --shot=/absolute/map.png
~/Godot/godot_voxel_editor --path . tools/legacy/preview.tscn -- --cooldowns --shot=/absolute/cooldowns.png
~/Godot/godot_voxel_editor --path . tools/legacy/preview.tscn -- --blessing --shot=/absolute/blessing.png
```

The account repo's tests are separate:

```sh
cd ../void_of_exile_account
python3 -B -m unittest discover -s server -p 'test_*.py'
```

`build_catalog.py` is the content authoring source and regenerates both JSON copies. `make_library.py` regenerates the native voxel bookcase. The catalogue review and future-system proposals are in `docs/legacy/README.md`.
