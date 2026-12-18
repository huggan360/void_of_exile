class_name ConstructionScaffold
extends Node3D
## Where a construction is being built: a timber scaffold sized to its slot,
## a crate of materials and a few sawdust motes, until it is claimed.

const SIZES := {S = 1.2, M = 2.0, L = 3.0, XL = 4.0, spot = 2.0, vault = 3.2, wall = 2.0, bench = 1.8, yard = 3.0}

var construction := ""


func _init(p_construction: String) -> void:
	construction = p_construction


func _ready() -> void:
	if Net.is_server(): return
	var w := float(SIZES.get(str(FellowshipCatalog.construction(construction).get("size", "S")), 1.5))
	var h := clampf(w * 0.9, 1.2, 2.6)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color("9a6a40")
	wood.roughness = 0.9
	var pale := StandardMaterial3D.new()
	pale.albedo_color = Color("d8b07a")
	pale.roughness = 0.9
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			_beam(Vector3(x * w * 0.45, h * 0.5, z * w * 0.45), Vector3(0.09, h, 0.09), wood)
	for y in [h * 0.45, h]:
		for x in [-1.0, 1.0]:
			_beam(Vector3(x * w * 0.45, y, 0), Vector3(0.07, 0.07, w * 0.9), pale)
		for z in [-1.0, 1.0]:
			_beam(Vector3(0, y, z * w * 0.45), Vector3(w * 0.9, 0.07, 0.07), pale)
	var brace := _beam(Vector3(0, h * 0.5, w * 0.45), Vector3(0.06, h * 1.25, 0.06), wood)
	brace.rotation.z = atan2(w * 0.9, h)
	var crate := _beam(Vector3(w * 0.15, 0.2, -w * 0.1), Vector3(0.45, 0.4, 0.45), wood)
	crate.rotation.y = 0.4
	var sign := SignBoard.make("Under construction", "plank", "", Color(0, 0, 0, 0), 0.45)
	sign.position = Vector3(0, h * 0.45 + 0.25, w * 0.47)
	add_child(sign)


func _beam(at: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = size
	var m := MeshInstance3D.new()
	m.mesh = box
	m.material_override = mat
	m.position = at
	add_child(m)
	return m
