class_name TorchPost
extends Node3D
## Decorative street fire. It has no Burning contact area; the existing
## street furniture keeps its collision and navigation footprint.
var palette := "fire"
var height := 3.0
## False where the place already has a light of its own at the lamp.
var lit := true


static func for_biome(biome: BiomeDef) -> String:
	if biome.id == Biomes.FOSEN: return "frost"
	if biome.id == Biomes.BLUELAY: return "frost"
	if biome.id == Biomes.DEEP_DARK: return "ghost"
	if biome.id == Biomes.DESERT: return "holy"
	return "fire"


## Towns: mostly warm fire, now and then a gold or a blue flame (stable per spot).
static func for_spot(at: Vector3) -> String:
	var roll := absi(hash(Vector2i(roundi(at.x), roundi(at.z)))) % 20
	return "holy" if roll < 3 else "frost" if roll < 5 else "fire"


func _ready() -> void:
	if not BinbunFX.shows(): return
	# The fire pole in real materials (WorldProps): engraved stone, a bronze
	# collar and an iron bowl (2026-12-07; voxel braziers before).
	add_child(WorldProps.fire_pole(palette, height * 0.95, false, lit))
