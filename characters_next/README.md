# Next player characters (preview only)

Made by `tools/character_preview/make_characters_next.py` and viewed in
`tools/character_preview/preview.tscn`. The game does not load these models.

Launch from the project directory:

```sh
/home/hugo/godot/engine/godot_voxel_editor --path . res://tools/character_preview/preview.tscn
```

The panel selects characters, front/three-quarter/side/back/game views, long
idle, look around, look down, walk, run, attack, and back or shoulder capes.
Drag the scene to orbit; scroll to zoom. Playback includes pause, restart,
a time slider (scrubbing pauses), and 0.25x, 0.5x, 1x or 1.5x speed.
Keyboard: 0 all, 1-5 character, I idle, W walk, R run, A attack, C cape,
left/right rotate, Space pause.

Legs have knee joints with a lifted return step. Archer draws and releases
an arrow on a one-second cycle; Merrow lowers the trident and stabs on a
0.85-second cycle; the other classes cast on a 0.8-second cycle.
Wizard and Priest have narrower split robes. Cape silhouettes use the simple
drape and restrained trim in the gate intro image as their reference. Capes
are cloth drapes only, with no solid shoulder pieces; heads retain their
full bottom voxel layer. The Wizard’s black head is one layer shorter at the
top and its hat sits one voxel lower. The Alchemist has no backpack. Cloth
lengths fit above the floor, with clearance around hoods and bodies.

Render a still without the panel (add `--ui` to include it):

```sh
/home/hugo/godot/engine/godot_voxel_editor --path . res://tools/character_preview/preview.tscn -- --shot=/tmp/characters.png --only=archer --mode=attack --time=0.5 --view=side
```

`--frames=DIR --seconds=3 --fps=30` exports animation frames. `--sheet=DIR`
exports each character from three angles. `--cape=shoulder` chooses the
shoulder drape on launch.
