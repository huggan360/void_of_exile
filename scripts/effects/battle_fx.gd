class_name BattleFX
## Binbun's Electric, Explosion, Dark Magic and Retro Digital packs in combat.
## Cosmetic only. The hazard/pet systems still own damage, timing and targeting.
const ZAP := "ElectricFX/effects/zap/vfx_zap_lightning_01.tscn"
const DARK := "DarkMagicFX/effects/area/vfx_void_area_01.tscn"
const SCANNER := "RetroDigitalFX/effects/scanner/retro_scanner_01.tscn"
const CORE := "RetroDigitalFX/effects/digi_core/retro_digi_core_01.tscn"
const EXPLOSIONS := ["ExplosionFX/effects/ground/vfx_ground_explosion_0%d.tscn", 4]
const MAX_TRANSIENTS := 32
static var _alive := 0


static func theme(boss_id: String) -> String:
	if boss_id in ["stormeye_tyrant", "abyssal_siren", "drowned_cantor"]: return "electric"
	if boss_id in ["hollow_crown", "void_empress", "veil_herald", "selenarch", "oblivara", "nhul"]: return "dark"
	if boss_id in ["rimeheart_prism", "runic_archivist"]: return "digital"
	if boss_id in ["vharok", "magma_warden", "pyre_ent", "blue_dragon", "amber_colossus"]: return "explosion"
	return ""


static func _reserve(node: Node) -> bool:
	if _alive >= MAX_TRANSIENTS:
		node.queue_free()
		return false
	_alive += 1
	node.tree_exiting.connect(func() -> void: _alive -= 1, CONNECT_ONE_SHOT)
	return true


## Pack lights are disabled: the existing combat light budget owns illumination.
static func _dress(node: Node3D, color: Color) -> void:
	BinbunFX.tint(node, color.lerp(Color.WHITE, 0.55), color, color.darkened(0.65))
	if "light_energy" in node: node.set("light_energy", 0.0)
	for child in node.find_children("*", "Light3D", true, false): (child as Light3D).visible = false
	for child in node.find_children("*", "GeometryInstance3D", true, false):
		(child as GeometryInstance3D).visibility_range_end = 65.0
		(child as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## The zap mesh is built along +Y. Orient it between the actual two hit points.
static func bolt(parent: Node3D, start: Vector3, end: Vector3, color: Color) -> void:
	if not BinbunFX.shows() or not parent.is_inside_tree() or start.distance_squared_to(end) < 0.001: return
	var node := BinbunFX.make(ZAP)
	if node == null: return
	parent.add_child(node)
	if not _reserve(node): return
	_dress(node, color)
	node.set("one_shot", true)
	node.set("height", start.distance_to(end))
	node.set("emission", 2.0)
	node.global_position = start
	var y := start.direction_to(end)
	var guide := Vector3.RIGHT if absf(y.dot(Vector3.UP)) > 0.95 else Vector3.UP
	var x := guide.cross(y).normalized()
	node.global_basis = Basis(x, y, x.cross(y).normalized())
	# Ground decals on a horizontal chain bolt would become vertical floating discs.
	for name: String in ["ZapImpact", "ZapSphere", "ZapGlow", "ZapStreaks"]:
		var child := node.get_node_or_null(name)
		if child is VisualInstance3D: (child as VisualInstance3D).hide()
	node.call("play")
	node.get_tree().create_timer(1.2).timeout.connect(node.queue_free)


## Kept below the original warning sigil. The outer boundary and progress
## remain HazardLook's, and the node disappears with the warning on activation/reset.
static func warning(parent: Node3D, radius: float, color: Color, style: String) -> void:
	if not BinbunFX.shows() or style not in ["dark", "digital"]: return
	var node := BinbunFX.make(DARK if style == "dark" else SCANNER)
	if node == null: return
	parent.add_child(node)
	if not _reserve(node): return
	_dress(node, color)
	if style == "dark":
		var mist := node.get_node_or_null("Mist") as MeshInstance3D
		if mist: (mist.material_override as ShaderMaterial).shader = preload("res://shaders/boss_dark_area.gdshader")
		node.set("area_radius", 1.0)
		node.scale = Vector3(radius * 0.45, 0.12, radius * 0.45)
		node.set("emission", 0.7)
	else:
		var scanner := node.get_node_or_null("Scanner") as MeshInstance3D
		if scanner: (scanner.material_override as ShaderMaterial).shader = preload("res://shaders/boss_digital_scanner.gdshader")
		node.set("effect_radius", 1.0)
		node.scale = Vector3(radius * 0.8, 0.18, radius * 0.8)
		node.set("emission", 1.0)
	node.position.y = -0.025
	node.set("emitting", true)


static func erupt(parent: Node3D, pos: Vector3, radius: float, color: Color, style: String) -> void:
	if style == "electric":
		bolt(parent, pos + Vector3.UP * 8.0, pos + Vector3.UP * 0.1, color)
	elif style == "explosion" and BinbunFX.shows() and _alive < MAX_TRANSIENTS:
		var node := BinbunFX.make(str(EXPLOSIONS[0]) % randi_range(1, 4))
		if node == null: return
		parent.add_child(node)
		if not _reserve(node): return
		_dress(node, color)
		BinbunFX.tint(node, color, color.darkened(0.35))
		node.set("emission", 1.4)
		node.global_position = pos
		node.scale = Vector3.ONE * clampf(radius * 0.45, 0.5, 3.0)
		node.set("one_shot", true)
		node.call("play")
		node.get_tree().create_timer(2.5).timeout.connect(node.queue_free)
		SpaceWarp.shockwave(parent, pos + Vector3.UP * 0.08, radius * 1.4, 0.5, true, 0.55)
		SpaceWarp.shockwave(parent, pos + Vector3.UP * 1.0, radius, 0.4, false, 0.4)
	elif style == "digital":
		var node := digital_core(parent, color, minf(radius * 0.4, 1.0))
		if node == null: return
		if not _reserve(node): return
		node.global_position = pos + Vector3.UP * 0.8
		node.get_tree().create_timer(0.7).timeout.connect(func() -> void:
			if is_instance_valid(node): node.set("emitting", false))
		node.get_tree().create_timer(1.5).timeout.connect(node.queue_free)


static func digital_item(item: Item) -> bool:
	return item != null and ("ofprism" in item.id or "goldslinger" in item.id)


static func digital_core(parent: Node3D, color: Color, radius: float) -> Node3D:
	var node := BinbunFX.make(CORE)
	if node == null: return null
	parent.add_child(node)
	_dress(node, color)
	node.set("effect_radius", 0.75)
	node.scale = Vector3.ONE * radius / 0.75
	node.set("emission", 1.5)
	node.set("emitting", true)
	return node


## An elemental Battle FX cast at the centre of our existing warped ring.
static func charge(parent: Node3D, pos: Vector3, color: Color, family: String, size := 1.0) -> void:
	if not BinbunFX.shows() or _alive >= MAX_TRANSIENTS: return
	var pack: String = {"dark": "dark", "frost": "ice", "fire": "fire", "nature": "nature", "metal": "data", "tech": "data", "storm": "wind"}.get(family, "")
	if pack == "": return
	var node := BinbunFX.make("BattleFX/effects/charge/vfx_%s_charge.tscn" % pack)
	if node == null: return
	parent.add_child(node)
	if not _reserve(node): return
	_dress(node, color)
	node.global_position = pos
	node.scale = Vector3.ONE * size
	node.set("one_shot", true)
	node.set("emission", 1.6)
	node.call("play")
	node.get_tree().create_timer(2.0).timeout.connect(node.queue_free)


## The pack's slash lies in XZ, with its bright edge at +X. Centre the edge in
## the camera plane so the blade reads across the core from either shoulder.
static func fire_slash(parent: Node3D, at: Vector3, camera: Basis, angle: float, size: float) -> void:
	if not BinbunFX.shows() or _alive >= MAX_TRANSIENTS: return
	var node := BinbunFX.make("BattleFX/effects/slash/vfx_fire_slash.tscn")
	if node == null: return
	parent.add_child(node)
	if not _reserve(node): return
	_dress(node,Color("ff732b"))
	var plane := camera*Basis(Vector3.BACK,angle)*Basis(Vector3.RIGHT,PI/2)
	node.global_transform = Transform3D(plane.scaled(Vector3.ONE*size),at-plane.x*size*0.52+camera.z*0.24)
	node.set("emission",1.7)
	var animation := node.get_node("AnimationPlayer") as AnimationPlayer
	animation.speed_scale = 6.0
	node.set("emitting",true)
	var tw := node.create_tween()
	tw.tween_interval(0.13)
	tw.tween_callback(func() -> void: node.set("emitting",false))
	tw.tween_interval(0.22)
	tw.tween_callback(node.queue_free)
