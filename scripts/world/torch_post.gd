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
	var path := "res://props/world/rune_brazier.vox" if palette in ["frost", "ghost", "holy"] else "res://props/world/timber_brazier.vox"
	var mesh := MeshInstance3D.new()
	mesh.mesh = VoxModel.load_mesh(path)
	mesh.material_override = VoxModel.material()
	var box := mesh.mesh.get_aabb()
	var voxel := height / box.size.y
	mesh.scale = Vector3.ONE * voxel
	mesh.position = Vector3(-box.get_center().x * voxel, -box.position.y * voxel, -box.get_center().z * voxel)
	mesh.visibility_range_end = 90.0 * GraphicsSettings.view_scale()
	add_child(mesh)
	var flame := FireFX.flame(0.7, {smoke = false, haze = false, coals = false, embers = true, palette = palette, light = lit})
	add_child(flame)
	flame.position.y = height * 0.84
	if lit and is_instance_valid(flame.light):
		flame.light.omni_range = 9.0
		flame.light.light_energy = 1.8
		flame.light.shadow_enabled = false
