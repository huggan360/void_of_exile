class_name GatheringView
extends Node3D
## A small ring of shared VOX meshes and held InteractionTargets, clients only.
## The regular Surface streaming call supplies the player position. At most one
## 80 m cell is resolved per frame; travelling frees the previous ring.
const RADIUS := 2
const ART := "res://props/surface/gathering/"
var world: IslandWorld
var _center := Vector2i(1 << 29, 0)
var _wanted := {}
var _queue: Array[Vector2i] = []
var _sites := {}
var _depleted := {}
var _pending := {}
var _synced := false
var _sync_sent := false
var _frames := {}
var _meshes := {}


func _ready() -> void:
	if Net.is_server() or world.server_build:
		queue_free()
		return
	_frames = JSON.parse_string(FileAccess.get_file_as_string(ART + "gathering_props.json"))
	# Tiny models, shared by every streamed instance, loaded during world arrival.
	for kind: String in GatheringSpots.KINDS:
		_meshes[kind] = [VoxModel.load_mesh(ART + kind + ".vox"), VoxModel.load_mesh(ART + kind + "_glow.vox")]
	if Net.client: Net.client.social_event.connect(_receive)


func update(pos: Vector3) -> void:
	if not Net.client or Net.client.world != world: return
	if not _sync_sent:
		_sync_sent = true
		Net.client.send_action("gathering", ["sync", world.realm_id, ""])
	var center := GatheringSpots.cell_at(pos)
	if center != _center:
		_center = center
		_wanted.clear()
		_queue.clear()
		for dz in range(-RADIUS, RADIUS + 1):
			for dx in range(-RADIUS, RADIUS + 1):
				var cell := center + Vector2i(dx, dz)
				_wanted[cell] = true
				if not _sites.has(cell): _queue.append(cell)
		_queue.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.distance_squared_to(center) < b.distance_squared_to(center))
		for cell: Vector2i in _sites.keys():
			if _wanted.has(cell): continue
			var entry: Dictionary = _sites[cell]
			if entry.has("root"): entry.root.queue_free()
			_sites.erase(cell)
	if not _queue.is_empty(): _build(_queue.pop_front())
	for id: String in _depleted.keys():
		if float(_depleted[id]) <= Net.now():
			_depleted.erase(id)
			_refresh(id)
	for id: String in _pending.keys():
		if float(_pending[id]) <= Net.now():
			_pending.erase(id)
			_refresh(id)


func _build(cell: Vector2i) -> void:
	var site := world.gathering_spots.in_cell(cell)
	_sites[cell] = {}  # Empty cells are also remembered until they stream out.
	if site.is_empty(): return
	var kind: String = site.kind
	var frame: Dictionary = _frames[kind]
	var root := Node3D.new()
	root.position = site.pos
	root.rotation.y = float(site.yaw)
	add_child(root)
	var parts: Array[MeshInstance3D] = []
	for i in 2:
		var mesh := MeshInstance3D.new()
		mesh.mesh = _meshes[kind][i]
		mesh.material_override = VoxModel.material() if i == 0 else VoxModel.glow_material()
		var voxel := float(frame.voxel)
		mesh.scale = Vector3.ONE * voxel
		mesh.position = Vector3(frame.lo[0], frame.lo[1], frame.lo[2]) - Vector3.ONE * voxel
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mesh)
		parts.append(mesh)
	var target := InteractionTarget.new()
	target.title = str(GatheringSpots.DEFS[kind].title)
	target.action_text = str(GatheringSpots.DEFS[kind].action)
	target.reach = GatheringSpots.REACH
	target.hold = true
	target.instant = true
	root.add_child(target)
	target.activated.connect(func(_player: Node3D) -> void: _take(str(site.id)))
	_sites[cell] = {root = root, target = target, parts = parts, site = site}
	_refresh(str(site.id))


func _take(id: String) -> void:
	if not _synced or _pending.has(id) or _depleted.has(id): return
	_pending[id] = Net.now() + 4.0
	_refresh(id)
	Net.client.send_action("gathering", ["take", world.realm_id, id])


func _refresh(id: String) -> void:
	for entry: Dictionary in _sites.values():
		if entry.is_empty() or str(entry.site.id) != id: continue
		var resting := _depleted.has(id)
		entry.target.enabled = _synced and not resting and not _pending.has(id)
		(entry.parts[0] as MeshInstance3D).set_instance_shader_parameter("tint", Color(0.38, 0.4, 0.36) if resting else Color.WHITE)
		(entry.parts[1] as MeshInstance3D).visible = not resting


func _receive(ev: Array) -> void:
	if ev.size() < 5 or str(ev[0]) != "gathering" or str(ev[1]) != world.realm_id or int(ev[2]) != world.generator.realm_seed: return
	match str(ev[3]):
		"sync":
			_depleted.clear()
			for id: String in ev[4]: _depleted[id] = Net.now() + float(ev[4][id])
			_synced = true
			for entry: Dictionary in _sites.values():
				if not entry.is_empty(): _refresh(str(entry.site.id))
		"taken":
			if ev.size() != 7: return
			var id := str(ev[4])
			_pending.erase(id)
			_depleted[id] = Net.now() + float(ev[5])
			_refresh(id)
			for item_id: String in ev[6]:
				_say("+%d %s" % [int(ev[6][item_id]), GatheringSpots.TOAST_NAMES.get(item_id, "Materials")], UIStyle.GOOD)
			var site := world.gathering_spots.resolve(id)
			if not site.is_empty(): _burst(site.pos)
		"grown":
			_depleted.erase(str(ev[4]))
			_refresh(str(ev[4]))
		"error":
			if ev.size() != 7: return
			var id := str(ev[4])
			_pending.erase(id)
			if float(ev[6]) > 0.0: _depleted[id] = Net.now() + float(ev[6])
			_refresh(id)
			_say(str(ev[5]), UIStyle.TEXT)


func _say(message: String, color: Color) -> void:
	var main := get_tree().current_scene
	if main and "hud" in main and main.hud: main.hud.toasts.push(message, color, 2.5)


func _burst(at: Vector3) -> void:
	GameAudio.play("item.equip", at, {volume_db = -10.0, cooldown = 0.15})
	var particles := CPUParticles3D.new()
	particles.position = at + Vector3.UP * 0.35
	particles.amount = 10
	particles.lifetime = 0.5
	particles.one_shot = true
	particles.explosiveness = 1.0
	particles.direction = Vector3.UP
	particles.spread = 65.0
	particles.initial_velocity_min = 0.8
	particles.initial_velocity_max = 1.8
	particles.gravity = Vector3(0, -3, 0)
	particles.scale_amount_min = 0.5
	particles.scale_amount_max = 1.0
	var cube := BoxMesh.new()
	cube.size = Vector3.ONE * 0.065
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(0.7, 0.9, 0.42)
	cube.material = material
	particles.mesh = cube
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(particles)
	particles.emitting = true
	get_tree().create_timer(0.8).timeout.connect(particles.queue_free)
