class_name EnemyHealthBar
extends MeshInstance3D
## The small bar over an ordinary enemy's head (clients only; bosses have the
## big bar, BossBars). Hidden at full health; it fades in at the first hit, the
## pale trail of each hit catches up, and it fades away with the enemy.

const WIDTH := 1.1
const HEIGHT := 0.14
static var _mesh: QuadMesh
static var _material: ShaderMaterial

var enemy: Enemy
var _trail := 1.0
var _alpha := 0.0


static func attach(to: Enemy) -> void:
	if Net.is_server() or DisplayServer.get_name() == "headless": return
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = preload("res://shaders/enemy_hp_bar.gdshader")
		_material.set_shader_parameter("size", Vector2(WIDTH, HEIGHT))
		_material.render_priority = 10
		_mesh = QuadMesh.new()
		_mesh.size = Vector2(WIDTH, HEIGHT)
	var bar := EnemyHealthBar.new()
	bar.enemy = to
	bar.mesh = _mesh
	bar.material_override = _material
	bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bar.position.y = to.height() + 0.32
	bar.custom_aabb = AABB(Vector3(-WIDTH, -0.2, -WIDTH), Vector3(WIDTH * 2, 0.4, WIDTH * 2))
	to.add_child(bar)


func _ready() -> void:
	visible = false
	set_instance_shader_parameter("alpha", 0.0)


func _process(delta: float) -> void:
	if not is_instance_valid(enemy): return
	var share := clampf(float(enemy.hp) / maxf(1.0, float(enemy.max_hp)), 0.0, 1.0)
	var alive := enemy.is_alive() and enemy.hp > 0
	var want := 1.0 if alive and share < 0.999 else 0.0
	_alpha = move_toward(_alpha, want, delta * (6.0 if want > _alpha else 3.0))
	visible = _alpha > 0.01
	if not visible:
		_trail = share
		return
	_trail = maxf(share, _trail - delta * 0.6) if _trail > share else share
	set_instance_shader_parameter("fill", share)
	set_instance_shader_parameter("trail", _trail)
	set_instance_shader_parameter("alpha", _alpha)
