@tool
class_name WorldMaterials
extends RefCounted
## Real materials for the built world's meshes (temple, lanterns, arches,
## monuments...), from the bought packs at 1024 px
## (tools/materials/import_materials.py -> assets/materials/props/). Each is
## one cached StandardMaterial3D: albedo, normal, and an ORM map (AO, roughness,
## metallic). Triplanar ones need no UVs (boxes, cylinders, spheres); `tiling`
## is metres per repeat.

const DIR := "res://assets/materials/props/"
## name: [metres per repeat, metallic scale, tint, triplanar]
const LOOKS := {
	"bark": [2.5, 0.0, Color(1, 1, 1), false],
	"rock": [3.0, 0.0, Color(1, 1, 1), true],
	"stone_wall": [2.5, 0.0, Color(1, 1, 1), true],
	"bricks": [2.0, 0.0, Color(1, 1, 1), true],
	"planks": [2.0, 0.0, Color(1, 1, 1), true],
	"wood_dark": [2.0, 0.0, Color(1, 1, 1), true],
	"wood_boards": [2.0, 0.0, Color(1, 1, 1), true],
	"bronze": [1.5, 1.0, Color(1, 1, 1), true],
	"bronze_grid": [1.0, 1.0, Color(1, 1, 1), true],
	"iron_grid": [1.0, 1.0, Color(0.55, 0.55, 0.6), true],
	"metal_tiles": [1.2, 1.0, Color(0.7, 0.7, 0.75), true],
	"gold": [1.0, 1.0, Color(1.0, 0.92, 0.7), true],
	"engraved": [2.0, 0.0, Color(1, 1, 1), true],
	"marble": [2.5, 0.0, Color(1, 1, 1), true],
	"stone_tiles": [2.5, 0.0, Color(1, 1, 1), true],
	"star_tiles": [2.0, 0.0, Color(1, 1, 1), true],
	"cobble": [2.0, 0.0, Color(1, 1, 1), true],
	"fan_cobble": [2.5, 0.0, Color(1, 1, 1), true],
}

static var _cache := {}


## The material `name` (LOOKS), optionally tinted; uv_scale overrides tiling for UV-mapped meshes.
static func get_material(name: String, tint := Color.WHITE, uv_scale := Vector2.ZERO) -> StandardMaterial3D:
	var key := "%s|%s|%s" % [name, tint.to_html(), uv_scale]
	if _cache.has(key): return _cache[key]
	var look: Array = LOOKS.get(name, LOOKS.rock)
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(DIR + name + "_albedo.jpg")
	m.albedo_color = (look[2] as Color) * tint
	m.normal_enabled = true
	m.normal_texture = load(DIR + name + "_normal.jpg")
	m.normal_scale = 1.0
	var orm: Texture2D = load(DIR + name + "_orm.jpg")
	m.ao_enabled = true
	m.ao_texture = orm
	m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.ao_light_affect = 0.6
	m.roughness_texture = orm
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.metallic = float(look[1])
	if float(look[1]) > 0.0:
		m.metallic_texture = orm
		m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
		m.metallic_specular = 0.6
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if uv_scale != Vector2.ZERO:
		m.uv1_scale = Vector3(uv_scale.x, uv_scale.y, 1.0)
	elif look[3]:
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_scale = Vector3.ONE / float(look[0])
	_cache[key] = m
	return m


## A plain box of a material at `pos` (centre) under `parent`; size in metres.
static func box(parent: Node3D, name: String, pos: Vector3, size: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _place(parent, mesh, name, pos, rot)


static func cylinder(parent: Node3D, name: String, pos: Vector3, radius: float, height: float, top := -1.0, sides := 20) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = radius
	mesh.top_radius = radius if top < 0.0 else top
	mesh.height = height
	mesh.radial_segments = sides
	mesh.rings = 1
	return _place(parent, mesh, name, pos)


static func sphere(parent: Node3D, name: String, pos: Vector3, radius: float) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 20
	mesh.rings = 10
	return _place(parent, mesh, name, pos)


static func _place(parent: Node3D, mesh: Mesh, name: String, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = get_material(name)
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi
