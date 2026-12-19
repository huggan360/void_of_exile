class_name HouseTorches
extends RefCounted
## Torches on the inside walls of a fellowship house: an iron bracket and a
## wooden torch with a small live flame (VoxelFire, which brings its own
## flickering light) on each timber post of the back and side walls, every
## storey. The posts sit between the windows, so a torch never covers one
## (tools/fellowship_art/make_fellowship_houses.py lays them out the same way:
## every 24 voxels, symmetric about the door on the long walls and about the
## middle on the sides).

const U := 0.125
const HEIGHT := 2.0  # above the storey's floor
static var _wood: StandardMaterial3D
static var _iron: StandardMaterial3D


## The torches for layout `lay`, under `parent` (the house shell, lifted).
static func build(lay: Dictionary, parent: Node3D) -> void:
	if Net.is_server(): return
	var door := roundi(float((lay.get("door", [-8, 0, 1]) as Array)[0]) / U)
	# Each storey's whole floor (upper floors come in pieces round the stairwell).
	var floors := {}
	for r: Array in lay.get("inside", []):
		var y := float(r[4])
		var box := Rect2(Vector2(float(r[0]), float(r[1])), Vector2(float(r[2]) - float(r[0]), float(r[3]) - float(r[1])))
		floors[y] = (floors[y] as Rect2).merge(box) if floors.has(y) else box
	var stairs: Array[Rect2] = []
	for st: Variant in lay.get("stairs", []):
		var a: Array = st
		stairs.append(Rect2(Vector2(float(a[0]), float(a[1])), Vector2(float(a[2]) - float(a[0]), float(a[3]) - float(a[1]))).abs().grow(0.4))
	for y: float in floors:
		var f: Rect2 = floors[y]
		var x0 := roundi(f.position.x / U) - 3
		var z0 := roundi(f.position.y / U) - 3
		var x1 := roundi(f.end.x / U) + 3
		var z1 := roundi(f.end.y / U) + 3
		var h := y + HEIGHT
		for k: int in _posts(x0, x1, door):
			_torch(parent, Vector3((k + 1) * U, h, (z0 + 3) * U), 0.0, stairs)
		for p: int in _posts(z0, z1, (z0 + z1) / 2):
			_torch(parent, Vector3((x0 + 3) * U, h, (p + 1) * U), PI * 0.5, stairs)
			_torch(parent, Vector3((x1 - 3) * U, h, (p + 1) * U), -PI * 0.5, stairs)


static func _posts(lo: int, hi: int, centre: int) -> Array[int]:
	var out: Array[int] = []
	var k := centre - 12
	while k > lo + 2:
		out.append(k)
		k -= 24
	k = centre + 12
	while k < hi - 3:
		out.append(k)
		k += 24
	return out


## One torch on the wall face at `at`; `yaw` turns it to face into the room
## (0: the back wall, facing +z).
static func _torch(parent: Node3D, at: Vector3, yaw: float, stairs: Array[Rect2]) -> void:
	# Not over a staircase, where a climber's head would meet it.
	for s: Rect2 in stairs:
		if s.has_point(Vector2(at.x, at.z)): return
	if _wood == null:
		_wood = StandardMaterial3D.new()
		_wood.albedo_color = Color("5a3a22")
		_wood.roughness = 1.0
		_iron = StandardMaterial3D.new()
		_iron.albedo_color = Color("2a2624")
		_iron.metallic = 0.5
		_iron.roughness = 0.55
	var root := Node3D.new()
	root.position = at
	root.rotation.y = yaw
	parent.add_child(root)
	_box(root, Vector3(0, 0, 0.04), Vector3(0.12, 0.22, 0.06), _iron)  # wall plate
	_box(root, Vector3(0, -0.02, 0.15), Vector3(0.05, 0.05, 0.2), _iron)  # arm
	var handle := Node3D.new()
	handle.position = Vector3(0, 0.02, 0.24)
	handle.rotation.x = -0.28  # leaning out from the wall
	root.add_child(handle)
	_box(handle, Vector3(0, 0.0, 0), Vector3(0.07, 0.4, 0.07), _wood)
	_box(handle, Vector3(0, 0.2, 0), Vector3(0.11, 0.07, 0.11), _iron)  # the cup
	var fire := VoxelFire.new(0.16)
	fire.contact_burn = false
	fire.draw_distance = 40.0
	fire.set_meta("burning_character", true)  # no smoke or heat haze indoors
	fire.position = Vector3(0, 0.24, 0)
	handle.add_child(fire)


static func _box(parent: Node3D, at: Vector3, size: Vector3, material: Material) -> void:
	var mesh := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mesh.mesh = b
	mesh.position = at
	mesh.material_override = material
	mesh.visibility_range_end = 40.0
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mesh)
