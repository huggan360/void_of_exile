@tool
class_name BinbunFX
## Binbun3D's effect packs (Battle FX, Elemental Magic FX, Stylized Hit FX,
## Stylized Status FX, Explosion FX; all CC0, in assets/BinbunVFX_Vol2):
## shields, casts, projectiles, areas, hits and impacts, statuses on
## characters, explosions. Each instance gets its own materials, so it can be
## recoloured per spell or item without touching any other.
##   make(path)                  an instance (path under the pack root)
##   tint(node, a, b, c)         primary / secondary / tertiary colours
##   hit(parent, pos, color)     a one-shot hit burst that frees itself
## Shields and statuses switch with `emitting` (open/close animations);
## hits and impacts play once (play()). Clients only.

const ROOT := "res://assets/BinbunVFX_Vol2/"
const HITS := ["StylizedHitFX/effects/hit/vfx_hit_0%d.tscn", 8]
const IMPACTS := ["StylizedHitFX/effects/impact/vfx_impact_0%d.tscn", 8]
const BIG_IMPACTS := ["StylizedHitFX/effects/big_impact/vfx_big_impact_0%d.tscn", 8]

static var _scenes := {}


static func shows() -> bool:
	return Engine.is_editor_hint() or (not Net.is_server() and DisplayServer.get_name() != "headless")


static func make(path: String) -> Node3D:
	if not shows(): return null
	if not _scenes.has(path):
		_scenes[path] = load(ROOT + path) if ResourceLoader.exists(ROOT + path) else null
	var packed: PackedScene = _scenes[path]
	if packed == null: return null
	var node := packed.instantiate() as Node3D
	for child in node.get_children():
		if child is GeometryInstance3D and (child as GeometryInstance3D).material_override:
			(child as GeometryInstance3D).material_override = (child as GeometryInstance3D).material_override.duplicate()
		if child is MeshInstance3D and (child as MeshInstance3D).mesh:
			(child as MeshInstance3D).mesh = (child as MeshInstance3D).mesh.duplicate()
		if child is GPUParticles3D and (child as GPUParticles3D).process_material:
			(child as GPUParticles3D).process_material = (child as GPUParticles3D).process_material.duplicate()
		if child is GPUParticles3D and (child as GPUParticles3D).draw_pass_1:
			(child as GPUParticles3D).draw_pass_1 = (child as GPUParticles3D).draw_pass_1.duplicate()
	if "materials" in node: node.set("materials", [] as Array[ShaderMaterial])
	return node


static func tint(node: Node, a: Color, b: Color, c: Variant = null) -> void:
	if node == null: return
	if "primary_color" in node: node.set("primary_color", a)
	if "secondary_color" in node: node.set("secondary_color", b)
	if c != null and "tertiary_color" in node: node.set("tertiary_color", c)
	if "light_color" in node: node.set("light_color", a.lerp(b, 0.5))


## A one-shot burst at `pos` from a family ([path pattern, count]); `pick`
## chooses which (-1: any).
static func burst(parent: Node, pos: Vector3, a: Color, b: Color, family: Array = HITS, pick := -1, size := 1.0) -> void:
	if not shows() or not is_instance_valid(parent) or not parent.is_inside_tree(): return
	var index := pick if pick >= 1 else randi_range(1, int(family[1]))
	var node := make(str(family[0]) % index)
	if node == null: return
	tint(node, a, b)
	parent.add_child(node)
	node.global_position = pos
	node.scale = Vector3.ONE * size
	if node.has_method("play"): node.call("play")
	node.get_tree().create_timer(2.5).timeout.connect(node.queue_free)


static func hit(parent: Node, pos: Vector3, color: Color, pick := -1, size := 1.0) -> void:
	burst(parent, pos, color.lerp(Color.WHITE, 0.45), color, HITS, pick, size)
