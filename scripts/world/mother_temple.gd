class_name MotherTemple
extends Node3D
## The Mother's Sanctum on the summit (surface.json mother_tree.temple, a child
## of MotherTree): a round open shrine facing the road. Four marble step tiers,
## ten marble columns on engraved bases with gold capitals, an engraved ring beam,
## a lattice dome of gold ribs with a gold crown, and in the middle an engraved
## altar under a floating frosted-glass orb with a glowing heart. Purple banners
## on bronze poles and holy-fire braziers mark the way in. Real materials
## (WorldMaterials); everything you could walk into collides.

const COLUMNS := 10
const RING := 8.6
const FLOOR := 2.0      # top of the last step
const SHAFT := 9.0

var info := {}
var tree_at := Vector3.ZERO
var _orb: Node3D
var _time := 0.0
var _body := StaticBody3D.new()


func _ready() -> void:
	var at := Vector3(float(info.at[0]), float(info.y), float(info.at[1]))
	position = at - tree_at
	rotation.y = float(info.yaw)
	add_child(_body)
	# Steps: four tiers, the lowest sunk into the slope.
	for k in 4:
		var r := 13.0 - k * 1.0
		var top := 0.5 * (k + 1)
		var bottom := -2.5 if k == 0 else top - 0.5
		WorldMaterials.cylinder(self, "marble" if k > 0 else "engraved", Vector3(0, (top + bottom) * 0.5, 0), r, top - bottom, -1.0, 40)
		_collide_cylinder(Vector3(0, (top + bottom) * 0.5, 0), r, top - bottom)
	# Columns.
	for i in COLUMNS:
		var a := (i + 0.5) * TAU / COLUMNS + PI * 0.5
		var p := Vector3(cos(a) * RING, 0, sin(a) * RING)
		WorldMaterials.box(self, "engraved", p + Vector3(0, FLOOR + 0.35, 0), Vector3(1.9, 0.7, 1.9), Vector3(0, a, 0))
		WorldMaterials.cylinder(self, "marble", p + Vector3(0, FLOOR + 0.7 + SHAFT * 0.5, 0), 0.72, SHAFT, 0.62, 18)
		WorldMaterials.cylinder(self, "gold", p + Vector3(0, FLOOR + 0.7 + SHAFT + 0.3, 0), 0.95, 0.6, 0.8, 18)
		_collide_cylinder(p + Vector3(0, FLOOR + 5.0, 0), 0.8, 10.0)
	# The ring beam on the capitals.
	var beam_y := FLOOR + 0.7 + SHAFT + 0.6 + 0.6
	for i in 20:
		var a := i * TAU / 20.0
		WorldMaterials.box(self, "engraved", Vector3(cos(a) * RING, beam_y, sin(a) * RING), Vector3(1.7, 1.2, 2.95), Vector3(0, -a, 0))
	# Gold lattice dome and its crown.
	var ribs := SurfaceTool.new()
	ribs.begin(Mesh.PRIMITIVE_TRIANGLES)
	var crown := Vector3(0, beam_y + 9.5, 0)
	for i in COLUMNS:
		var a := (i + 0.5) * TAU / COLUMNS + PI * 0.5
		var out := Vector3(cos(a), 0, sin(a))
		var from := out * RING + Vector3(0, beam_y + 0.6, 0)
		_rib(ribs, from, from + out * 0.6 + Vector3(0, 5.0, 0), crown + out * 4.0, crown, 0.26)
	var dome := MeshInstance3D.new()
	dome.mesh = ribs.commit()
	dome.material_override = WorldMaterials.get_material("gold")
	add_child(dome)
	WorldMaterials.sphere(self, "gold", crown + Vector3(0, 0.5, 0), 1.0)
	WorldMaterials.cylinder(self, "gold", crown + Vector3(0, 2.0, 0), 0.08, 2.6, 0.02, 8)
	# The altar and its orb.
	WorldMaterials.box(self, "engraved", Vector3(0, FLOOR + 0.6, 0), Vector3(2.6, 1.2, 2.6))
	WorldMaterials.box(self, "gold", Vector3(0, FLOOR + 1.25, 0), Vector3(2.75, 0.12, 2.75))
	var altar := BoxShape3D.new()
	altar.size = Vector3(2.7, 1.3, 2.7)
	var ac := CollisionShape3D.new()
	ac.shape = altar
	ac.position = Vector3(0, FLOOR + 0.65, 0)
	_body.add_child(ac)
	_orb = WizardOrb.make(1.15, Color(0.75, 0.55, 1.0), Color(1.0, 0.8, 0.4))
	_orb.position = Vector3(0, FLOOR + 3.2, 0)
	add_child(_orb)
	var shrine := CrystalShrine.attach(self, Vector3(0, FLOOR, 0))
	shrine.mage_offset = Vector3(3.0, 0, 1.0)
	# The way in: banners and braziers either side of the entrance (+Z faces the road).
	for side in [-1.0, 1.0]:
		var pole := Vector3(side * 4.2, 0.0, 14.6)
		WorldMaterials.cylinder(self, "bronze", pole + Vector3(0, 3.75, 0), 0.14, 10.5, 0.11, 10)
		WorldMaterials.box(self, "bronze", pole + Vector3(-side * 0.9, 8.6, 0), Vector3(2.2, 0.12, 0.12))
		WorldMaterials.sphere(self, "gold", pole + Vector3(0, 9.1, 0), 0.22)
		var banner := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(1.8, 5.4)
		quad.center_offset = Vector3(0, -2.7, 0)
		banner.mesh = quad
		var cloth := ShaderMaterial.new()
		cloth.shader = preload("res://shaders/banner_cloth.gdshader")
		banner.material_override = cloth
		banner.position = pole + Vector3(-side * 0.9, 8.5, 0.0)
		add_child(banner)
		_collide_cylinder(pole + Vector3(0, 4.5, 0), 0.25, 9.0)
		var stand := Vector3(side * 7.0, 0.0, 15.5)
		WorldMaterials.box(self, "engraved", stand + Vector3(0, 0.0, 0), Vector3(1.1, 2.4, 1.1))
		WorldMaterials.cylinder(self, "bronze", stand + Vector3(0, 1.45, 0), 0.75, 0.5, 0.45, 16)
		_collide_cylinder(stand + Vector3(0, 0.8, 0), 0.75, 1.6)
		var fire := FireFX.flame(0.75, {palette = "holy", smoke = false, coals = false})
		fire.position = stand + Vector3(0, 1.7, 0)
		add_child(fire)
	_draw_limit()


## The temple is seen from its road below; past this the Mother Tree's far copy stands for the summit.
const DRAW := 700.0


func _draw_limit() -> void:
	for g in find_children("*", "GeometryInstance3D", true, false):
		var geo := g as GeometryInstance3D
		if geo.visibility_range_end == 0.0: geo.visibility_range_end = DRAW


func _process(delta: float) -> void:
	_time += delta
	if is_instance_valid(_orb):
		_orb.position.y = FLOOR + 3.2 + sin(_time * 0.9) * 0.25
		_orb.rotation.y += delta * 0.3


func _collide_cylinder(at: Vector3, radius: float, height: float) -> void:
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	var c := CollisionShape3D.new()
	c.shape = shape
	c.position = at
	_body.add_child(c)


func _rib(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, radius: float) -> void:
	var pts: Array[Vector3] = []
	for i in 17:
		var t := i / 16.0
		var u := 1.0 - t
		pts.append(a * u * u * u + b * 3.0 * u * u * t + c * 3.0 * u * t * t + d * t * t * t)
	var sides := 8
	for i in pts.size() - 1:
		var t := (pts[i + 1] - pts[i]).normalized()
		var n := t.cross(Vector3.UP if absf(t.y) < 0.95 else Vector3.RIGHT).normalized()
		var bn := t.cross(n)
		for k in sides:
			var a0 := k * TAU / sides
			var a1 := (k + 1) * TAU / sides
			var o00 := (n * cos(a0) + bn * sin(a0)) * radius
			var o01 := (n * cos(a1) + bn * sin(a1)) * radius
			for v: Vector3 in [pts[i] + o00, pts[i + 1] + o00, pts[i + 1] + o01, pts[i] + o00, pts[i + 1] + o01, pts[i] + o01]:
				st.set_normal((v - pts[i]).normalized())
				st.add_vertex(v)
