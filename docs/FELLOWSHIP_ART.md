# Fellowship voxel art

Generated art for Void Realms, authored on the same grid and with the same VOX axis
mapping as the Vesperis houses and Pet Store. Nothing is committed or published.

## Rebuild and review

Run from the repository root with Python 3, NumPy and Pillow installed:

```sh
PYTHONDONTWRITEBYTECODE=1 python3 tools/fellowship_art/make_fellowship_houses.py
PYTHONDONTWRITEBYTECODE=1 python3 tools/fellowship_art/make_fellowship_props.py
PYTHONDONTWRITEBYTECODE=1 python3 tools/fellowship_art/make_fellowship_hall.py
PYTHONDONTWRITEBYTECODE=1 python3 tools/fellowship_art/make_fellowship_npcs.py
PYTHONDONTWRITEBYTECODE=1 python3 tools/fellowship_art/validate_art.py
PYTHONDONTWRITEBYTECODE=1 python3 tools/fellowship_art/render_previews.py
PYTHONDONTWRITEBYTECODE=1 python3 tools/fellowship_art/render_plot_layouts.py
/home/hugo/Godot/godot_voxel_editor --headless --path . --import
PYTHONDONTWRITEBYTECODE=1 python3 tools/fellowship_art/bake_hall.py
/home/hugo/Godot/godot_voxel_editor --headless --path . --script res://tools/fellowship_art/check_vox.gd --log-file /home/hugo/tmp/fellowship_art/check_vox_engine.log
```

The bake wrapper runs the existing `tools/bake_vesperis_houses.tscn`, preserves
all existing catalogue entries and retains unrelated baked mesh bytes when their
catalogue metadata is unchanged. The two Hall entries have full detail with
separate glow, plus the standard 2x and 4x coarse meshes.

The deterministic renderer reads the exported files, applies the default cosmetic
tints and draws exposed voxel faces with simple lighting. It writes individual
PNGs and contact sheets to `/home/hugo/tmp/fellowship_art/`. There is an exterior
view and a labelled ground-floor cut-away for each house, an upper-floor cut-away
for T3 through T5, every construction stage, the four border/fence props, Hall
exterior and interior views, and both assembled NPCs. Slot dots include footprint
boxes and facing arrows; pink is S, cyan M, green L, gold XL and ivory the bench.
The cut-away walls are cropped only for review; the exported models have full walls.
`plots_contact.png` and the individual `house_tN_plot.png` diagrams show the yard
anchors, entry approach and full fenced Pet Yard rectangle for each tier.

## Houses

`props/fellowship/house_t1/` through `house_t5/` use 0.125 m voxels. All parts of
one tier have exactly the same SIZE chunk, `frame_min` and origin. Place every
part at `Vector3(frame_min) * 0.125` relative to the plot origin, scale the voxel
mesh by 0.125 and never centre individual parts independently. The top-level
`rig.json` contains `voxel_size`, `frame_min`, `frame_size`, and an explicit part
map with matching origins and glow flags.

The door faces +Z, its centre is x = -8 m and the front wall is z = 1 m.
All geometry, including the eaves and projecting bay, fits x in [-22, 6] and
z in [-22, 6]. No detail projects past z = 1.875 m. The floor surface is just
below y = 0. The second floor occupies y = 3.375 to 3.5 m.

| Tier | Main walls, width x depth | Storeys | Silhouette and detail |
|---|---|---|---|
| 1 | 9 x 8 m | 1 | Wizard's Cottage, round windows, crooked chimney, open blue doors |
| 2 | 12 x 9 m | 1 | Enchanted Cottage, projecting glazed bay, roof dormer, tower stub, vines |
| 3 | 15 x 11 m | 2 | Wizard's Residence, internal stairs, pointed turret, twin dormers |
| 4 | 19 x 13 m | 2 | Arcane Manor, paired turrets, accessible balcony, glowing rune band |
| 5 | 24 x 16 m | 2 | Grand Wizard Estate, three dormers, tall crystal-topped observatory tower |

Every tier contains these cosmetic and fixed parts:

| File | Contents | Material and tint |
|---|---|---|
| `body.vox` | Stone footing, fixed planks, chimney, hearth, stair treads, built-in shelves, flowers and lantern hardware | Fixed palette |
| `body_glow.vox` | Hearth fire, lantern cores and other fixed magical lights | Glow material, fixed colours |
| `walls.vox` | Exterior plaster and wall cores | Wall tint |
| `wallpaper.vox` | One voxel inner wall skin | Wallpaper tint |
| `floor.vox` | Ground floor surface | Floor tint |
| `trim.vox` | Structural timbers, braces, window frames, balcony balusters | Trim tint |
| `door.vox` | Folded-open door leaves | Door tint |
| `windows_glow.vox` | Window panes | Glow material, window tint |
| `roof.vox` | Shingles, ridge caps, dormer caps, turret cones and chimney cap | Roof tint |
| `banner.vox` | Two hanging doorway pennants | Banner tint |

Tintable parts contain only neutral RGB 235, 220, 200 and 180. Multiply by a
cosmetic colour to retain the crafted texture. `body_glow` is an additional
fixed-colour emissive part so fire, spirit runes and observatory motes actually
use the glow material, without colouring the neutral window panes.

T3, T4 and T5 also contain `body_upper.vox`, `body_glow_upper.vox`,
`walls_upper.vox`, `wallpaper_upper.vox`, `floor_upper.vox`, `trim_upper.vox`
and `windows_glow_upper.vox`. Geometry beginning at y = 3.5 m is split into
these parts; the upper floor slab is the intentional exception, beginning at
3.375 m. The roof remains independent. Hide `roof` indoors; hide the roof and
all `_upper` parts when editing the ground storey. The observatory crystal and
its motes belong to `body_glow_upper`.

The stair flight is 1.375 m wide, rises in 0.125 m steps and has a clear opening
in the upper slab. Its landing joins the upper floor on its right and rear.
The observatory turret is architectural roof art; the furnished walkable floors
are the ground and upper storeys described in the layout.

## Layout contract

`scripts/fellowship/house_layouts.json` is indexed by string tier ids `"1"` to
`"5"`. All numbers are plot-local metres, except yaw in radians. House origin
and plot origin are identical.

- `footprint`: `[x0, z0, x1, z1]`, including every projecting art detail.
- `door`: `[x, y, z]`, the centre at ground level in the open front doorway.
- `storeys`: `[0.0]` or `[0.0, 3.5]`.
- `roof_y`: eave height in metres. Dormers, turrets and crystals extend above it.
- `inside`: `[x0, z0, x1, z1, floor_y]` entries defining walkable indoor rectangles.
  The ground storey has one room rectangle. The upper storey has three
  rectangles that exclude the stairwell opening, matching the slab colliders.
- `colliders`: `[cx, cy, cz, sx, sy, sz]` boxes for walls, floors, hearth,
  treads and balcony. The entrance and balcony doorway are open.
- `stairs`: `[x0, z0, x1, z1]` flight rectangles. `ramp` is null for T1 and T2,
  otherwise `[3.5, 0.0, "z"]`, interpolating from the minimum Z edge to maximum
  Z edge. Use it for smooth movement over the shallow voxel treads.
- `slots`: every catalogue slot unlocked at that tier or earlier, each
  `[x, y, z, yaw]`. `bench` reserves 1.8 x 1 m; S reserves 1.2 m square,
  M 2 m, L 3 m and XL 4 m. The prop's local -Z faces into the room.
- `pet_yard`: a slot value `[15, 0, 6, 0, 14, 24]`, giving the entire fenced
  rectangle x = 8 to 22 m, z = -6 to 18 m. It is not a single 2 m prop anchor.
- `y1` through `y6`: lawn anchors in the front of the plot; they leave the
  entrance approach and the Pet Yard clear.
- `camera`: `inside` and `outside` position triples for camera presets.

`validate_art.py` compares accumulated slots with the current catalogue and
checks reserved footprints against room boundaries, each other, fixed obstacle
colliders and stairwells. It also checks common frames, neutral palettes,
upper-storey separation and construction-stage coverage.

## Constructions and plot props

`make_fellowship_props.py` reads catalogue construction ids, sizes and level counts.
Outputs are `props/fellowship/<construction>_<stage>/` with `rig.json`,
`building.json`, `body.vox` and `body_glow.vox`, matching VillageHouse's standard
small-prop contract. The detail grid is normally 0.05 m; the bench is fitted to
1.8 x 1 m, and fence segments are exactly 2 m wide. Each model is centred on its
X/Z footprint to the nearest grid point, faces -Z and has its lowest voxel at
Y = 0. Solid and glow always share the same frame and never overlap.

`props/fellowship/construction_stages.json` records the actual asset paths and
level mapping: level 1 uses stage 1, levels 2 and 3 use stage 2, levels 4 and 5
use stage 3. There are 37 catalogue stages across all 21 construction ids.
The present catalogue's chest has only three levels, so its iron-bound runic top
appearance is stage 2. Research, greenhouse and cooking likewise stop at stage 2;
refinery, alchemy and Soulforge have stage 3. No unreachable stage is substituted
for the specified level mapping.

The management bench has a ledger, quill and crystal ball. Facilities contain
modelled books, bottles, crucibles, pans, machinery and small emissive glyphs.
The largest Soulforge is a 1.85 m-wide, 3.35 m-high altar with anvil horn,
obsidian pillars, two brass rings, detached green flame and spirit motes. Its
height gives the top upgrade a stronger silhouette while retaining its M slot
and clearing the 3.375 m ceiling slab.
Display cases have deliberately empty shelves and open-looking glass edge lines.
Greenhouses use a sparse glass lattice to keep the growing plants visible.

The Pet Yard stages are upgraded fence reference modules, rather than a solid
model covering the whole yard. The game assembles the rectangle using
`props/fellowship/pet_fence/` and `props/fellowship/pet_yard_gate/`; put posts at
segment joins and leave the gate approach clear. `plot_sign/` is an empty wooden
board with no generated lettering. `plot_marker/` is a stone corner post with
a warm lantern. These four utility assets use the same prop format.

## Fellowship Hall and NPCs

`make_fellowship_hall.py` builds `props/vesperis/fellowship_hall_house/` and
`props/vesperis/fellowship_hall_roof/` with the existing Vesperis `House`, window,
roof, export and downsampling helpers. The main walls are about 16 x 12 m,
front is -Z and the plank floor top is Y = 0. The hall has an open double door,
a large civic clock, silver tree crest and lime crystal, FELLOWSHIP letters,
multicoloured fellowship banners, glowing windows, lanterns and flower boxes.
Inside are a long reception counter, bookshelves, banner wall, benches, woven
rug and a relief map table with glowing routes.

The Registrar stands at **`[0.0, 0.0, 4.875]`** in Hall-local metres, facing -Z.
This exact position is in `fellowship_hall_house/building.json` as `registrar`
and is retained in the baked catalogue entry. The counter ends at Z = 4.25 m,
leaving the Registrar's feet clear behind it, and the back wall is beyond Z = 5.6 m.

`make_fellowship_npcs.py` creates `creatures/npc_registrar/` and
`creatures/npc_market_clerk/`. Their four articulated parts are `body`, `arm_l`,
`arm_r` and shared `leg`, each with a matching glow file and local `frame_min`.
Rigs use the caretaker limb schema; assembled `model.vox`/`model_glow.vox` files
are supplied for art inspection. Each `portrait.png` is a 128 x 128 voxel-derived
bust in the city NPC portrait format.

The Registrar is an older wizard with pale hair, brass spectacles, a tall bent
hat, ledger and quill. The Market Clerk wears an apron and cap and carries a
brass balance scale. `TownNPC` derives `npc_<role>` when `model` is absent, so
roles `registrar` and `market_clerk` resolve to these folders directly.

## Verification and output summary

The generated geometry has been reviewed in the preview stills and iterated for
roof silhouettes, bays, stair landings and construction upgrade detail. The
layout validator passes every tier's reserved slots. The Hall bake adds exactly
two entries to the existing Vesperis catalogue and preserves the 21 earlier
entries without semantic changes. Unrelated mesh rewrites from the full-town
baker were removed.

The headless editor completed the VOX import pass, including import descriptors
for all art assets. The wider project currently reports travel-map GDScript
inference errors in `scripts/fellowship/ui/world_travel_map.gd` at lines 53 and
214, with downstream compilation errors. The sandbox also prevents the editor's
local debugger socket and saving `/home/hugo/Godot/editor_data/editor_settings-4.7.tres`;
an escalation request failed. The native `check_vox.gd` checks load and mesh
content directly without depending on gameplay classes; its final totals and
logs are recorded in `/home/hugo/tmp/fellowship_art/OUTPUT.md`.

The output folder also holds `houses_outside_contact.png`,
`houses_inside_contact.png`, `props_contact_1.png` through `props_contact_3.png`,
individual full-size stills, both NPC previews, Hall previews and validation logs.

## Fellowship Pet Yard paddock

Regenerate the fitted fence and its furnishings after the general prop generator:

```sh
PYTHONDONTWRITEBYTECODE=1 python3 tools/fellowship_art/make_pet_yard.py --preview
```

This only writes `pet_fence/`, `pet_yard_gate/` and seven `yard_*/` folders.
Python stills of the exported VOX models and all five assembled yards go to
`/tmp/voxel_pet_yard/`. No game launch or Godot screenshots are needed.
The older general prop generator overwrites the two `pet_*` modules; always
run this yard generator last. Yard models preserve their authored pivots,
including the elevated rails, rather than individually centring each mesh.

Posts have 0.2 m square cores, teal caps and one shared post at each corner.
`pet_fence` and `yard_rail_b` have 1.8 m rails, varied pickets, nail heads and
rear braces. `yard_post` owns the joins; `yard_corner` adds a small lime crystal.
The 2 m gate owns both of its lantern posts, an arched lintel and a latched leaf.
Client assembly uses exact post centres with panels fitted between post faces.
The +Z gate is centred even when its two flanking runs need shorter panels.
Levels use 6 x 12, 8 x 14, 10 x 18, 12 x 20 and 14 x 24 m of the standard
14 x 24 m anchor. Shared parts draw in MultiMesh batches without point lights.

Every level has the existing pet food bowl and a feathered dirt ribbon at
Y = 0.02 m. Level 2 adds `yard_trough`, level 3 `yard_pet_house` facing into
the paddock, level 4 `yard_scratcher`, and level 5 `yard_ball`. Their fixed
palette uses house timber, cream plaster, teal roofing and silver hardware.
Solid and glow voxels share a frame and never occupy the same cell.

`ValleyHousing.plot_wire` includes compact `pets` records with `id`, `owner_id`,
`owner_name`, `species`, `rarity`, `name` and `level`. Snapshots come from loaded
online account pets, are retained per fellowship during this server session,
and disappear when a member leaves. Equipped pets come first within each
account, then owners share the capacity in round robin order. The catalogue's
`pets` values cap both the wire and the client at 2, 3, 4, 6 and 8 residents.
A five-second server check sends a new plot wire only when the displayed pets
change. Unknown offline accounts need to log in here once before pets can be
shown; there is no account-service request or new persistent pet ownership.

`PetYardPets` reuses `PetFollower` rigs, species gaits and rarity effects with
its follow loop disabled. Residents wander, rest, sit, sniff and visit the bowl;
straight routes avoid inflated furnishing footprints and stay clear of the
fence. Animation updates slow with camera distance and stop beyond 150 m.
The dedicated server builds no fence, furnishing or resident visuals.

House integration, in `FellowshipHouse._place_constructions`:

```gdscript
holder.add_child(PetYardFence.new(lvl, a, wire.get("pets", [])))
```

The constructor's third argument is optional. The fence also reads its owning
house's initial wire and listens for later plot wires, so unchanged constructions
keep their residents moving through ordinary house updates.
