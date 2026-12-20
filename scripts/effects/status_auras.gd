class_name StatusAuras
extends Node3D
## Buffs and debuffs on a character, drawn with Binbun's Stylized Status FX
## (BinbunFX): each status raises its own aura round the body, and the
## strongest one also gives the body a glowing rim in its colour
## (status_rim.gdshader; the pack's own overlays blotch voxel bodies). Up to
## MAX_SHOWN auras at once. Clients only.
##   effects  the character's StatusEffects;  height  the character's height
##   body     the model whose meshes get the overlay (found from the parent's
##            `model` when not set)

const MAX_SHOWN := 2
## status id -> [look when helpful, look when harmful] ("" = none).
const LOOKS := {
	"regeneration": ["heal", ""], "mana_regeneration": ["magic", ""], "defense": ["gem", "shatter"],
	"attack": ["purple", "rot"], "speed": ["nature", "water"], "dexterity": ["green", "poison"], "magic": ["magic", "void"],
	"static": ["", "ice"], "quiet": ["", "dark"], "armour_broken": ["", "shatter"], "invincible": ["divine", ""],
	"immune": ["glow", ""], "drunk": ["", "sleep"],
}
## Harmful whatever their amount.
const ALWAYS_BAD := ["static", "quiet", "armour_broken", "drunk"]
## Which look wins the body overlay (earlier wins).
const PRIORITY := ["ice", "dark", "divine", "shatter", "poison", "void", "rot", "water", "sleep", "heal", "gem", "purple",
	"magic", "nature", "green", "glow"]

## look -> [colour, fill, band speed]: how the body glows under it.
const RIMS := {
	"ice": [Color(0.6, 0.9, 1.0), 0.32, 0.2], "dark": [Color(0.25, 0.08, 0.4), 0.3, -0.5], "divine": [Color(1.0, 0.88, 0.45), 0.08, 1.0],
	"shatter": [Color(1.0, 0.45, 0.3), 0.05, -0.6], "poison": [Color(0.55, 1.0, 0.2), 0.12, -0.4], "void": [Color(0.6, 0.3, 1.0), 0.1, -0.5],
	"rot": [Color(0.55, 0.5, 0.2), 0.12, -0.4], "water": [Color(0.3, 0.6, 1.0), 0.1, -0.5], "sleep": [Color(0.75, 0.65, 1.0), 0.08, -0.3],
	"heal": [Color(0.45, 1.0, 0.55), 0.0, 0.9], "gem": [Color(0.5, 0.85, 1.0), 0.0, 0.6], "purple": [Color(0.85, 0.45, 1.0), 0.0, 0.8],
	"magic": [Color(0.5, 0.6, 1.0), 0.0, 0.8], "nature": [Color(0.5, 1.0, 0.5), 0.0, 1.1], "green": [Color(0.6, 1.0, 0.4), 0.0, 0.8],
	"glow": [Color(1.0, 0.95, 0.75), 0.0, 0.8],
}
const RIM := preload("res://shaders/status_rim.gdshader")

var effects: StatusEffects
var height := 1.8
var body: Node3D
var _shown := {}  # look -> node
var _overlay := ""


func _ready() -> void:
	if Net.is_server() or DisplayServer.get_name() == "headless": set_process(false)


func _process(_delta: float) -> void:
	if effects == null: return
	# Boss cinematics have their own lighting. Stacking both shield auras
	# at boss scale otherwise hides the character and the exposed core.
	var boss := get_parent() as Boss
	var cinematic := boss != null and (boss.downed or boss.state in [Enemy.State.INTRO,Enemy.State.DYING])
	var want: Array[String] = []
	for e: Dictionary in effects.active():
		if cinematic: break
		var looks: Array = LOOKS.get(str(e.id), [])
		if looks.is_empty(): continue
		var bad: bool = str(e.id) in ALWAYS_BAD or ((e.amount is float or e.amount is int) and float(e.amount) < 0.0)
		var look: String = looks[1] if bad else looks[0]
		if look != "" and not look in want: want.append(look)
	want.sort_custom(func(a: String, b: String) -> bool: return PRIORITY.find(a) < PRIORITY.find(b))
	want = want.slice(0, MAX_SHOWN)
	for look in want:
		if _shown.has(look): continue
		var node := BinbunFX.make("StatusFX/effects/status/vfx_status_%s.tscn" % look)
		if node == null: continue
		node.scale = Vector3.ONE * height / 1.8
		add_child(node)
		node.set("emitting", true)
		_shown[look] = node
	for look: String in _shown.keys():
		if look in want: continue
		var node: Node3D = _shown[look]
		_shown.erase(look)
		if is_instance_valid(node):
			node.set("emitting", false)
			get_tree().create_timer(1.5).timeout.connect(node.queue_free)
	_set_overlay(want[0] if not want.is_empty() else "")


func _set_overlay(look: String) -> void:
	if look == _overlay: return
	_overlay = look
	if body == null and get_parent() and "model" in get_parent(): body = get_parent().get("model")
	if not is_instance_valid(body): return
	var material: ShaderMaterial
	if RIMS.has(look):
		var spec: Array = RIMS[look]
		material = ShaderMaterial.new()
		material.shader = RIM
		material.set_shader_parameter("tint", spec[0])
		material.set_shader_parameter("fill", spec[1])
		material.set_shader_parameter("band_speed", spec[2])
	for part in body.find_children("*", "GeometryInstance3D", true, false):
		# Not our own aura effects (they live under the body too) nor other effects.
		if part is GPUParticles3D or is_ancestor_of(part) or part.get_parent() is MagicShield: continue
		(part as GeometryInstance3D).material_overlay = material
