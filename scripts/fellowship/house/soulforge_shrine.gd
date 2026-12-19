class_name SoulforgeShrine
extends Node3D
## The Soulforge in the yard: the forge itself a size up, standing on a low
## octagonal stone platform, four rune pillars round it with green runes, and
## two soul-fire braziers at the front. Faces +z (towards the plot's gate).

const SCALE := 1.35
const STONE := Color("8d9093")
const STONE_DARK := Color("6b6e72")
const RUNE := Color("7dffa8")

var asset := ""


func _init(p_asset: String) -> void:
	asset = p_asset
	name = "SoulforgeShrine"


func _ready() -> void:
	var stone := _material(STONE)
	var dark := _material(STONE_DARK)
	var glow := StandardMaterial3D.new()
	glow.albedo_color = RUNE
	glow.emission_enabled = true
	glow.emission = RUNE
	glow.emission_energy_multiplier = 2.2
	# The platform: a wide step and a smaller one on it.
	_disc(2.45, 0.16, 0.08, stone)
	_disc(1.95, 0.1, 0.21, dark)
	# Rune pillars at the back corners and the sides.
	for at: Vector3 in [Vector3(-2.0, 0, -1.8), Vector3(2.0, 0, -1.8), Vector3(-2.35, 0, 0.35), Vector3(2.35, 0, 0.35)]:
		var pillar := Node3D.new()
		pillar.position = at
		add_child(pillar)
		_box(pillar, Vector3(0, 0.95, 0), Vector3(0.36, 1.9, 0.36), stone)
		_box(pillar, Vector3(0, 1.95, 0), Vector3(0.48, 0.14, 0.48), dark)
		_box(pillar, Vector3(0, 0.06, 0), Vector3(0.5, 0.12, 0.5), dark)
		for y: float in [0.7, 1.15, 1.6]:
			_box(pillar, Vector3(0, y, 0.0), Vector3(0.38, 0.06, 0.38), glow)
	# Soul fire at the front.
	if BinbunFX.shows():
		for x: float in [-1.95, 1.95]:
			var fire := WorldProps.fire_pole("ghost", 1.45, false, true)
			fire.position = Vector3(x, 0.08, 1.95)
			add_child(fire)
	# The forge itself, a size up.
	if asset != "":
		var forge := VillageHouse.new().setup({asset = asset, pos = Vector3(0, 0.26, 0), yaw = 0.0, solid_size = Vector3.ZERO, scale = SCALE})
		add_child(forge)
	var light := OmniLight3D.new()
	light.light_color = RUNE
	light.light_energy = 0.8
	light.omni_range = 4.5
	light.position = Vector3(0, 1.2, 0.6)
	light.distance_fade_enabled = true
	light.distance_fade_begin = 40.0
	light.distance_fade_length = 15.0
	add_child(light)


func _material(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.95
	return m


func _disc(radius: float, height: float, y: float, material: Material) -> void:
	var mesh := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = height
	c.radial_segments = 8
	c.rings = 1
	mesh.mesh = c
	mesh.position.y = y
	mesh.rotation.y = PI / 8.0
	mesh.material_override = material
	mesh.visibility_range_end = 160.0
	add_child(mesh)


func _box(parent: Node3D, at: Vector3, size: Vector3, material: Material) -> void:
	var mesh := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mesh.mesh = b
	mesh.position = at
	mesh.material_override = material
	mesh.visibility_range_end = 160.0
	parent.add_child(mesh)
