# Player character art

All five classes are playable (see `scripts/game/player_classes.gd`): Archer (Bow, Cloak), Wizard (Wand, Robe), Priest (Wand, Robe), Alchemist (Wand, Cloak), Merrow (Trident, Cloak). Local and remote players, portraits and the character preview all use `HeroModel` (`scripts/characters/hero_model.gd`) with the same `animate(move_ratio, delta)`, `hold`, `play_shot()`, `set_equipment(weapon, armor)` and `class_id` API.

Each class folder holds one MagicaVoxel `.vox` per rig part (`body`, `body_shoulder`, `head`, `upper_arm`, `forearm`, `hand`, `thigh`, `shin`; the Wizard's `hat`/`hat_tip`, the Archer's `quiver`), a `_glow.vox` beside a part for its lit voxels, `rig.json` (part frames, pivots, parents, mesh scales and the shifts of hand-edited parts), `palette.json`, and the mantles' pixel images (`cape.png` for the back mantle, `shoulder_cape.png` for the Archer's one-shoulder mantle). `reference/` keeps the generator's last copy of every part.

Edit the parts in a voxel editor (Goxel or MagicaVoxel). A Goxel save (GOX format, even named `.vox`) is converted by `tools/character_preview/gox_to_vox.py`; the preview runs it and also stores the shift that puts a moved part back in place. Open `tools/character_preview/preview.tscn` to see all five with live reload, every animation, angles and mantles.

`python3 tools/character_preview/make_characters_next.py [--only=archer,...]` regenerates the art. It keeps every part that no longer matches its `reference/` copy (a hand edit); `--force` replaces them.

Coordinates use Godot's +Y up and **-Z forward**, on the face side; anatomical right is +X. 0.1125 m voxels, hips at Y 6, shoulders at X +-3.9 / Y 10.9, head pivot at the neck (Y 11). Positive X pitch swings a hanging limb toward -Z (forward). The hierarchy is `Rig/ArmR/ForearmR/RightHand` and `Rig/ArmL/ForearmL/LeftHand`, legs `Rig/LegL/ShinL`; the weapon socket (`Bow` or `Staff`) lives below `RightHand`.

Parts are meshed with the terrain's rounded voxel edges (`HeroMesher`), the mantles are Verlet cloth (`HeroCape`) lying on box colliders. The walk keeps step with the move speed; after 5 s standing still the long idle fades in; `run_blend` (films, the preview) turns the walk into a run. `hold` draws or winds up, `play_shot()` releases (`SHOT_TIME` 0.3 s). Armours recolour the cloth roles of every part and both mantle images (`EquipmentAppearance`). In space the jetpack replaces the mantle and the quiver.
