class_name ForgottenBloom
extends MultiMeshInstance3D
## Where a monument of The Forgotten fell: long black grass shooting up out of the mud
## behind the light ripple, ring by ring out to RANGE, a pale tip on each blade. It stays.
const RANGE := 15.0
const SPEED := 6.0  # m/s, with the ripple
const COUNT := 700

var _blades: Array = []  # [local position, height, delay, lean]
var _t := 0.0


func _ready() -> void:
	var world := get_parent() as DungeonWorld
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.05, 1.0, 0.05)
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.9
	mesh.material = material
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = mesh
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(position)
	for i in COUNT:
		var r := sqrt(rng.randf()) * RANGE
		var a := rng.randf() * TAU
		var p := Vector3(cos(a) * r, 0, sin(a) * r)
		var at := position + p
		if world and not world.layout.open(floori(at.x), floori(at.z)): continue
		_blades.append([Vector3(p.x, 1.0 - position.y, p.z), rng.randf_range(0.5, 1.5) * (1.2 - r / RANGE * 0.6), r / SPEED, rng.randf_range(-0.25, 0.25)])
	multimesh.instance_count = _blades.size()
	for i in _blades.size():
		multimesh.set_instance_color(i, Color(0.03, 0.03, 0.035).lerp(Color(0.8, 0.82, 0.86), 0.08 if i % 7 else 0.5))
		multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3(1, 0.001, 1)), _blades[i][0]))


func _process(delta: float) -> void:
	_t += delta
	if _t > RANGE / SPEED + 1.6:
		set_process(false)
	for i in _blades.size():
		var b: Array = _blades[i]
		var grow := clampf((_t - float(b[2])) / 0.9, 0.0, 1.0)
		if grow <= 0.0: continue
		var h := float(b[1]) * (1.0 - pow(1.0 - grow, 3.0))
		var basis := Basis(Vector3.FORWARD, float(b[3]) * grow).scaled(Vector3(1, maxf(0.001, h), 1))
		multimesh.set_instance_transform(i, Transform3D(basis, (b[0] as Vector3) + Vector3.UP * h * 0.5))
