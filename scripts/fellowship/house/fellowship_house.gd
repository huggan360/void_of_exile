class_name FellowshipHouse
extends Node3D
## A fellowship's house on its valley plot (client side), built from the plot
## wire (ValleyHousing.plot_wire): the tier's walk-in voxel house in parts
## (props/fellowship/house_tN, docs/FELLOWSHIP_ART.md) tinted with the
## fellowship's cosmetics, its colliders and inside rooms
## (scripts/fellowship/house_layouts.json), and every construction standing on
## its slot with something to talk to. Members use them; visitors look.
## A new wire rebuilds only what changed.

const ART := "res://props/fellowship/"
const LAYOUTS := "res://scripts/fellowship/house_layouts.json"
const STAGES := "res://props/fellowship/construction_stages.json"
const TINTS := {walls = "wall", roof = "roof", trim = "trim", door = "door", windows_glow = "window", banner = "banner",
		floor = "floor", wallpaper = "wallpaper", walls_upper = "wall", trim_upper = "trim", windows_glow_upper = "window",
		floor_upper = "floor", wallpaper_upper = "wallpaper"}
const PARTS := ["body", "walls", "wallpaper", "floor", "trim", "door", "windows_glow", "roof", "banner",
		"body_upper", "walls_upper", "wallpaper_upper", "floor_upper", "trim_upper", "windows_glow_upper"]

static var active: Array[FellowshipHouse] = []
static var _layouts := {}
static var _stages := {}

var plot := -1
var wire := {}
var mine := false
## part name -> [MeshInstance3D]
var parts := {}
## slot id -> Node3D (the construction standing there)
var props := {}
var _shell := Node3D.new()
var _things := Node3D.new()
var _body := StaticBody3D.new()
var _built_tier := 0
var _built_look := ""
var _built_slots := {}
var _sign: Node3D
## Edit mode hides these (HouseEditMode).
var roof_hidden := false
var upper_hidden := false


static func layouts() -> Dictionary:
	if _layouts.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(LAYOUTS))
		_layouts = parsed if parsed is Dictionary else {}
	return _layouts


static func layout(tier: int) -> Dictionary:
	return layouts().get(str(clampi(tier, 1, 5)), {})


static func stage_asset(construction: String, level: int) -> String:
	if _stages.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(STAGES))
		_stages = parsed if parsed is Dictionary else {}
	var assets: Dictionary = _stages.get("assets", {}).get(construction, {})
	var stage := int(_stages.get("level_to_stage", {}).get(str(maxi(1, level)), 1))
	while stage > 1 and not assets.has(str(stage)): stage -= 1
	return str(assets.get(str(stage), ""))


## Inside any house in this world (first person, like the other walk-ins).
static func inside_any(pos: Vector3) -> bool:
	for h: FellowshipHouse in active:
		if is_instance_valid(h) and h.is_inside(pos): return true
	return false


static func house_at(pos: Vector3) -> FellowshipHouse:
	for h: FellowshipHouse in active:
		if is_instance_valid(h) and h.on_plot(pos): return h
	return null


func _init(p_plot: int) -> void:
	plot = p_plot
	name = "FellowshipHouse%d" % plot


func _ready() -> void:
	active.append(self)
	add_child(_shell)
	add_child(_things)
	_body.collision_layer = Player.OBSTACLE_LAYER
	_body.collision_mask = 0
	add_child(_body)


func _exit_tree() -> void:
	active.erase(self)


func tier() -> int: return int(wire.get("tier", 1))


func is_inside(pos: Vector3) -> bool:
	var local := to_local(pos)
	for r: Array in layout(tier()).get("inside", []):
		if local.x >= float(r[0]) and local.x <= float(r[2]) and local.z >= float(r[1]) and local.z <= float(r[3]) \
				and local.y > float(r[4]) - 0.6 and local.y < float(r[4]) + 3.3:
			return true
	return false


func on_plot(pos: Vector3) -> bool:
	var local := to_local(pos)
	return absf(local.x) <= 24.0 and absf(local.z) <= 24.0


## A new picture of the plot from the server (or null: the plot was freed).
func apply(p_wire: Dictionary) -> void:
	wire = p_wire
	mine = int(wire.get("fellowship_id", 0)) == int(FellowshipClient.view.get("id", -1))
	var look := JSON.stringify(wire.get("cosmetics", {}))
	if _built_tier != tier():
		_build_shell()
		_built_slots = {}
	elif look != _built_look:
		_tint()
	_built_look = look
	_place_constructions()
	_plot_sign()


# --- The house itself ------------------------------------------------------------------

func _build_shell() -> void:
	for c in _shell.get_children(): c.queue_free()
	for c in _body.get_children(): c.queue_free()
	parts.clear()
	_built_tier = tier()
	var folder := ART + "house_t%d/" % tier()
	var rig: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder + "rig.json")) if FileAccess.file_exists(folder + "rig.json") else {}
	var unit := float(rig.get("voxel_size", 0.125))
	for part: String in PARTS:
		var path := folder + part + ".vox"
		if not ResourceLoader.exists(path) and not FileAccess.file_exists(path): continue
		var frame: Array = rig.get("parts", {}).get(part, {}).get("frame_min", rig.get("frame_min", [0, 0, 0]))
		var mesh := MeshInstance3D.new()
		mesh.mesh = VoxModel.load_mesh(path)
		mesh.position = Vector3(frame[0], frame[1], frame[2]) * unit
		mesh.scale = Vector3.ONE * unit
		mesh.material_override = VoxModel.glow_material() if part.begins_with("windows_glow") else VoxModel.material()
		mesh.visibility_range_end = 360.0
		_shell.add_child(mesh)
		if not parts.has(part): parts[part] = []
		parts[part].append(mesh)
	_tint()
	_set_visibility()
	var lay := layout(tier())
	for c: Array in lay.get("colliders", []):
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(float(c[3]), float(c[4]), float(c[5]))
		shape.shape = box
		shape.position = Vector3(float(c[0]), float(c[1]), float(c[2]))
		_body.add_child(shape)
	# A floor under every room (the valley's grass lies just under the planks).
	for r: Array in lay.get("inside", []):
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(float(r[2]) - float(r[0]), 0.2, float(r[3]) - float(r[1]))
		shape.shape = box
		shape.position = Vector3((float(r[0]) + float(r[2])) * 0.5, float(r[4]) - 0.1, (float(r[1]) + float(r[3])) * 0.5)
		_body.add_child(shape)
	# Warm lights in the rooms.
	for r: Array in lay.get("inside", []):
		var light := OmniLight3D.new()
		light.light_color = FellowshipCatalog.cosmetic_color({cosmetics = wire.get("cosmetics", {})}, "lights")
		light.light_energy = 1.0
		light.omni_range = maxf(float(r[2]) - float(r[0]), float(r[3]) - float(r[1])) * 0.7
		light.position = Vector3((float(r[0]) + float(r[2])) * 0.5, float(r[4]) + 2.4, (float(r[1]) + float(r[3])) * 0.5)
		light.shadow_enabled = false
		light.distance_fade_enabled = true
		light.distance_fade_begin = 40.0
		light.distance_fade_length = 15.0
		_shell.add_child(light)


## Tries other colours on without changing anything (edit mode's swatches).
func preview_look(cosmetics: Dictionary) -> void:
	_tint(cosmetics)


func _tint(cosmetics: Variant = null) -> void:
	var look := {cosmetics = cosmetics if cosmetics is Dictionary else wire.get("cosmetics", {})}
	for part: String in parts:
		var key := str(TINTS.get(part, ""))
		var color := FellowshipCatalog.cosmetic_color(look, key) if key != "" else Color.WHITE
		if key == "banner" and color.a < 0.05:
			for m: MeshInstance3D in parts[part]: m.visible = false
			continue
		for m: MeshInstance3D in parts[part]:
			m.set_instance_shader_parameter("tint", color)
			if key == "banner": m.visible = true


## Edit mode: the roof and/or the upper storey out of the way.
func set_cutaway(hide_roof: bool, hide_upper: bool) -> void:
	roof_hidden = hide_roof
	upper_hidden = hide_upper
	_set_visibility()


func _set_visibility() -> void:
	for part: String in parts:
		var hide := (part == "roof" and roof_hidden) or (part.ends_with("_upper") and upper_hidden)
		for m: MeshInstance3D in parts[part]: m.visible = not hide
	for slot_id: String in props:
		var node: Node3D = props[slot_id]
		if is_instance_valid(node): node.visible = not (upper_hidden and str(FellowshipCatalog.slot(slot_id).get("floor", 0)) == "1")


# --- Constructions -----------------------------------------------------------------

func _place_constructions() -> void:
	var lay := layout(tier())
	var anchors: Dictionary = lay.get("slots", {})
	var slots: Dictionary = wire.get("slots", {})
	for slot_id: String in props.keys():
		var s: Dictionary = slots.get(slot_id, {})
		var key := "%s:%d:%s" % [s.get("c", ""), int(s.get("lvl", 0)), mine]
		if not slots.has(slot_id) or _built_slots.get(slot_id, "") != key:
			if is_instance_valid(props[slot_id]): props[slot_id].queue_free()
			props.erase(slot_id)
			_built_slots.erase(slot_id)
	for slot_id: String in slots:
		if props.has(slot_id) or not anchors.has(slot_id): continue
		var s: Dictionary = slots[slot_id]
		var c := str(s.get("c", ""))
		if c == "": continue
		var a: Array = anchors[slot_id]
		var at := Vector3(float(a[0]), float(a[1]), float(a[2]))
		var yaw := float(a[3]) if a.size() > 3 else 0.0
		var holder := Node3D.new()
		holder.position = at
		holder.rotation.y = yaw
		_things.add_child(holder)
		props[slot_id] = holder
		_built_slots[slot_id] = "%s:%d:%s" % [c, int(s.get("lvl", 0)), mine]
		var lvl := int(s.get("lvl", 0))
		if lvl <= 0:
			holder.add_child(ConstructionScaffold.new(c))
		elif c == "pet_yard":
			holder.add_child(PetYardFence.new(lvl, a))
		else:
			var asset := stage_asset(c, lvl)
			if asset != "":
				holder.add_child(VillageHouse.new().setup({asset = asset, pos = Vector3.ZERO, yaw = 0.0, solid_size = Vector3.ZERO}))
		holder.add_child(_target(slot_id, c, lvl))
	_set_visibility()


func _target(slot_id: String, c: String, lvl: int) -> InteractionTarget:
	var def := FellowshipCatalog.construction(c)
	var t := InteractionTarget.new()
	t.position = Vector3(0, 0, -0.9)
	t.title = str(def.get("name", c))
	t.reach = 2.6 if str(def.get("size", "S")) in ["S", "M", "bench"] else 3.6
	t.instant = true
	if lvl <= 0:
		t.description = "Being built"
		t.action_text = "Look"
		t.activated.connect(func(_p: Node3D) -> void:
			if mine: _open_bench(t)
			else: _say("Builders are at work here."))
		return t
	t.description = "Level %d" % lvl
	if not mine:
		t.action_text = "Look"
		t.activated.connect(func(_p: Node3D) -> void: _say("[%s]'s %s, level %d." % [wire.get("name", ""), def.get("name", c), lvl]))
		return t
	match str(def.get("kind", "")):
		"bench":
			t.action_text = "Manage house"
			t.activated.connect(func(_p: Node3D) -> void: _open_bench(t))
		"crafter":
			t.action_text = FacilityPanel.VERBS.get(str(def.get("facility", "")), "Use")
			t.activated.connect(func(_p: Node3D) -> void: FacilityPanel.open(_host(), _stats(), slot_id, t))
		"soulforge":
			t.action_text = "Infuse"
			t.activated.connect(func(_p: Node3D) -> void: SoulforgePanel.open(_host(), _stats(), lvl, t))
		"storage":
			t.action_text = "Open"
			t.activated.connect(func(_p: Node3D) -> void: get_tree().call_group("fellowship_storage", "open_chest", slot_id, t))
		"research":
			t.action_text = "Research"
			t.activated.connect(func(_p: Node3D) -> void:
				var p := _open_bench(t)
				if p: p._select("research"))
		_:
			t.action_text = "Look"
			t.activated.connect(func(_p: Node3D) -> void: _say(str(def.get("blurb", def.get("name", c)))))
	return t


func _open_bench(anchor: Node3D) -> HouseBenchPanel:
	var panel := HouseBenchPanel.open(_host(), _stats(), anchor)
	panel.edit_requested.connect(func() -> void: HouseEditMode.start(self))
	return panel


func _host() -> Node:
	return get_tree().root.get_node_or_null("Main") if get_tree().root.has_node("Main") else get_tree().root


func _stats() -> PlayerStats:
	var player := get_tree().get_first_node_in_group("local_player")
	return player.get("stats") if player else null


func _say(text: String) -> void:
	var main := _host()
	if main and "hud" in main and main.hud: main.hud.toasts.push(text, UIStyle.TEXT, 2.5)


func _plot_sign() -> void:
	var title := "[%s]" % str(wire.get("name", ""))
	if is_instance_valid(_sign):
		if _sign.get_meta("title", "") == title: return
		_sign.queue_free()
	_sign = Node3D.new()
	_sign.set_meta("title", title)
	_sign.position = Vector3(4.5, 0, 22.5)
	add_child(_sign)
	if ResourceLoader.exists(ART + "plot_sign/rig.json") or FileAccess.file_exists(ART + "plot_sign/rig.json"):
		_sign.add_child(VillageHouse.new().setup({asset = ART + "plot_sign", pos = Vector3.ZERO, yaw = 0.0, solid_size = Vector3.ZERO}))
	var board := SignBoard.make(title, "plank", "", Color(0, 0, 0, 0), 0.9)
	board.position = Vector3(0, 1.9, 0.12)
	_sign.add_child(board)
