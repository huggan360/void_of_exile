class_name RaidWorld
extends DungeonWorld
## Inside a raid place (docs/RAIDS.md). The plan (RaidPlans) is fixed; the run's seed
## picks which chest spots hold a chest and of what kind, which wards stand and where
## the second hoard is. Server and clients roll the same from the record's seed, so
## only what happens (opened, put out, woken) crosses the wire.
##
## Guards patrol authored routes and share sightings across this instance.
## Unlocking a warded hoard or raising the alarm calls its guardians.
const WAKE_RADIUS := 48.0
const WOKEN_RADIUS := 220.0
const CACHE_CHANCE := 0.55
const EXTRA_HOARD := 0.35
const WARD_CHANCE := 0.8
## Stealth (docs/RAIDS.md): keepers see in a cone in front of them and hear whoever is close.
const SIGHT := 16.0
const SIGHT_COS := 0.57  # about 110 degrees across
const HEAR := 2.6
const SUSPICION_TIME := 1.6  # seconds to notice someone in plain view at arm's length
const SUSPICION_FADE := 0.35
const CONE_RANGE := 34.0  # clients draw cones for idle keepers this near

var site_id := ""
var site := {}
## [{index, pos, yaw, type}] for this run. Hoards first.
var chests: Array[Dictionary] = []
## [{index, pos, yaw}] the wards that stand this run.
var wards: Array[Dictionary] = []
var lit := {}  # ward index -> true while it burns
var woken := false
var opened := {}  # chest index -> bag id (server) or true (client)
var _packs: Array[String] = []
var _chest_props := {}  # client: index -> LootBag
var _ward_props := {}  # client: index -> RaidWard
var guards: RaidGuards
var _seen := {}  # client: enemy net id -> suspicion 0..1 (RaidServer "sus")
var _cones := {}  # client: enemy -> [cone, eye]
var _cone_scan := 0.0


func _init(p_record: Dictionary) -> void:
	super(p_record)
	site_id = RaidSites.for_dungeon(str(record.dungeon))
	site = RaidSites.site(site_id)
	roofed = true
	# Unexplored silhouettes take their colour from the location. Coverage,
	# reveal distance and exploration state stay under FogOfWar's control.
	_biome.fog_of_war_color = {
		"manor": Color("362536"), "maze": Color("254941"),
		"fortress": Color("293c59"), "catacombs": Color("16282b"),
		"observatory": Color("29234b"),
	}[site_id]
	theme = theme.duplicate(true)
	theme.fine.floor_only = true
	theme.fine.round = false
	theme.fine.jitter = 0.0
	if str(site.style) == "fortress": theme.fine.floor = [SurfaceBlocks.KEEP_FLAG_A, SurfaceBlocks.KEEP_FLAG_B]
	_roll()


func _roll() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(record.seed) + 55013
	var spots: Dictionary = layout.spots
	var hoards: Array = (spots.get("hoard", []) as Array).duplicate()
	var extra: Array = spots.get("hoard_extra", [])
	if not extra.is_empty() and rng.randf() < EXTRA_HOARD: hoards.append(extra[rng.randi() % extra.size()])
	var index := 0
	for at: Vector3 in hoards:
		chests.append({index = index, pos = at, yaw = _facing(at, rng), type = RaidLoot.roll_type(true, rng)})
		index += 1
	for at: Vector3 in spots.get("chests", []):
		var filled := rng.randf() < CACHE_CHANCE
		var kind := RaidLoot.roll_type(false, rng)
		if filled: chests.append({index = index, pos = at, yaw = _facing(at, rng), type = kind})
		index += 1
	var spots_w: Array = spots.get("wards", [])
	for i in spots_w.size():
		if rng.randf() < WARD_CHANCE or wards.size() < 2 - (spots_w.size() - 1 - i):
			wards.append({index = i, pos = spots_w[i], yaw = _facing(spots_w[i], rng)})
			lit[i] = true


## A chest or ward turns its back to the nearest wall.
func _facing(at: Vector3, rng: RandomNumberGenerator) -> float:
	var best := rng.randi() % 4
	var room := -1
	for k in 4:
		var d := Vector2i([0, 1, 0, -1][k], [1, 0, -1, 0][k])
		var free := 0
		while free < 12 and layout.open(floori(at.x) + d.x * (free + 1), floori(at.z) + d.y * (free + 1)): free += 1
		if free > room:
			room = free
			best = k
	# The chest's front (its latch) is local -z: turn it to face the open way.
	return [PI, -PI * 0.5, 0.0, PI * 0.5][best]


func chest(index: int) -> Dictionary:
	for c in chests:
		if int(c.index) == index: return c
	return {}


func ward(index: int) -> Dictionary:
	for w in wards:
		if int(w.index) == index: return w
	return {}


func lit_count() -> int:
	return lit.size()


func _add_fine_terrain() -> void:
	super()
	RaidInterior.add_walls(self)


func _populate() -> void:
	var client := not server_build and not Net.is_server()
	if not Net.is_client(): guards = RaidGuards.new(self)
	for i in layout.rooms.size():
		var room: Dictionary = layout.rooms[i]
		var at := layout.point(i)
		if client:
			for side in [-1.0, 1.0]:
				_add_light(at + Vector3(side * (room.radius - 2), 0, 0) + Vector3.UP * 2.4, theme.light, 2.0, 18.0)
		if room.kind == "spawn" and not Net.is_server():
			DungeonPortal.place(self, {id = "spawn_exit", pos = at + Vector3(0, 0, 4), exit = true, dungeon = record.dungeon, destination = record.get("origin", "hall")})
	var rng := RandomNumberGenerator.new()
	rng.seed = int(record.seed) + 977
	var lows: Array = definition.get("raid_low", [])
	var mids: Array = definition.get("raid_mid", [])
	var posts: Array = layout.spots.get("posts", [])
	for i in posts.size():
		var members: Array = []
		for k in rng.randi_range(1, 2): members.append(lows[rng.randi() % lows.size()])
		if rng.randf() < 0.4: members.append(mids[rng.randi() % mids.size()])
		_raid_pack("post_%d" % i, posts[i], members, WAKE_RADIUS)
	if client:
		var interior := RaidInterior.new()
		add_child(interior)
		interior.build(self)
		for c in chests: _place_chest(c)
		for w in wards: _place_ward(w)
		(func() -> void: RaidStatus.refresh(self)).call_deferred()


func _raid_pack(id: String, at: Vector3, members: Array, radius: float) -> void:
	var key := "%s_%s" % [realm_id, id]
	var specs: Array = []
	for member in members: specs.append({enemy = member, min = 1, max = 1})
	Enemies.pack_overrides[key] = {members = specs, respawn_time = -1.0, activate_radius = radius}
	enemy_director.add_quest_site({id = key, pack = key, pos = at, seed = int(record.seed) + _packs.size() * 97, guard_index = _packs.size()})
	_packs.append(key)


## Server: every keeper wakes and the guardians come for the hoard.
func wake(reason := "guard", at := Vector3.INF) -> void:
	if Net.is_client() or woken: return
	woken = true
	if guards != null and guards.alarm_serial == 0:
		guards.alarm(at if at.is_finite() else layout.spawn)
	for key in _packs:
		if Enemies.pack_overrides.has(key): Enemies.pack_overrides[key].activate_radius = WOKEN_RADIUS
	var keepers: Array = definition.get("keepers", [])
	for c in chests:
		if RaidLoot.is_hoard(str(c.type)) and not keepers.is_empty():
			_raid_pack("guard_%d" % int(c.index), c.pos + Vector3(0, 0, 3), keepers, WOKEN_RADIUS)

	if Net.is_server():
		Net.server._to_realm(realm_id, Vector3.INF, ["raid", "wake", "", reason])
	elif is_inside_tree(): RaidStatus.refresh(self)


## Compatibility for Enemy._notices. Guard perception is ticked once per enemy
## step, across every player in the instance, rather than only the nearest one.
func stealth_notices(enemy: Enemy, _who: Node3D, _delta: float) -> bool:
	return enemy.raid_guard != null and enemy.raid_guard.stage == RaidGuards.Stage.ALERTED


func _crouching(who: Node3D) -> bool:
	if who is Player: return (who as Player).crouching
	if Net.is_server() and who.get("player_id") != null:
		return bool(Net.server.social.record(int(who.player_id)).get("crouch", false))
	return false


## Line of sight over the plan: every half metre between them must be open floor.
func _clear(a: Vector3, b: Vector3) -> bool:
	var steps := int(a.distance_to(b) * 2.0)
	for i in range(1, steps):
		var p := a.lerp(b, float(i) / steps)
		if not layout.open(floori(p.x), floori(p.z)): return false
	return true


## Client: a cone on the floor in front of each idle keeper close by, and an eye over
## those growing suspicious that fills as they do.
func _process(delta: float) -> void:
	super(delta)
	if server_build or Net.is_server(): return
	var player := get_tree().get_first_node_in_group("local_player") as Node3D
	if player == null: return
	_cone_scan -= delta
	if _cone_scan <= 0.0:
		_cone_scan = 0.2
		for key: Variant in _cones.keys():  # untyped: the enemy may already be freed
			var gone: bool = not is_instance_valid(key)
			if gone or not (key as Enemy).is_alive() or (key as Enemy).state == Enemy.State.ACTIVE \
					or (key as Enemy).global_position.distance_to(player.global_position) > CONE_RANGE + 6.0:
				for node: Variant in _cones[key]:
					if is_instance_valid(node): (node as Node).queue_free()
				_cones.erase(key)
		for node in enemy_director.get_children():
			if not node is Enemy: continue
			var enemy := node as Enemy
			if not enemy.is_alive() or enemy.state == Enemy.State.ACTIVE or enemy.is_boss(): continue
			if enemy.global_position.distance_to(player.global_position) > CONE_RANGE: continue
			if not _cones.has(enemy): _cones[enemy] = [_make_cone(), _make_eye()]
	for key: Variant in _cones:
		if not is_instance_valid(key): continue
		var enemy := key as Enemy
		var cone: MeshInstance3D = _cones[enemy][0]
		var eye: Sprite3D = _cones[enemy][1]
		cone.visible = enemy.is_alive() and enemy.state != Enemy.State.ACTIVE
		if not cone.visible:
			eye.visible = false
			continue
		var level := enemy.raid_guard.suspicion if enemy.raid_guard != null else float(_seen.get(enemy.net_id, 0.0))
		var yaw := enemy.model.rotation.y if is_instance_valid(enemy.model) else 0.0
		cone.global_position = Vector3(enemy.global_position.x, 1.09, enemy.global_position.z)
		cone.rotation.y = yaw
		(cone.material_override as ShaderMaterial).set_shader_parameter("alert", level)
		eye.visible = level > 0.02
		eye.global_position = enemy.global_position + Vector3.UP * (enemy.height() + 0.6)
		eye.modulate = Color(1.0, 1.0 - level * 0.75, 0.35 * (1.0 - level), 0.55 + level * 0.45)
		eye.scale = Vector3.ONE * (0.6 + level * 0.5)
		(eye.material_override as ShaderMaterial).set_shader_parameter("fill", level)


static var _cone_mesh: ArrayMesh
static var _cone_shader: Shader
static var _eye_shader: Shader


func _make_cone() -> MeshInstance3D:
	if _cone_mesh == null:
		# A fan on the floor along -Z, SIGHT long, SIGHT_COS wide.
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var half := acos(SIGHT_COS)
		var segments := 18
		for i in segments:
			var a0 := -half + 2.0 * half * i / segments
			var a1 := -half + 2.0 * half * (i + 1) / segments
			st.set_uv(Vector2(0, 0)); st.add_vertex(Vector3.ZERO)
			st.set_uv(Vector2(1, 0)); st.add_vertex(Vector3(-sin(a0), 0, -cos(a0)) * SIGHT)
			st.set_uv(Vector2(1, 0)); st.add_vertex(Vector3(-sin(a1), 0, -cos(a1)) * SIGHT)
		_cone_mesh = st.commit()
		_cone_shader = Shader.new()
		_cone_shader.code = """shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
uniform float alert = 0.0;
void fragment() {
	float d = UV.x;
	vec3 calm = vec3(1.0, 0.92, 0.55);
	vec3 hot = vec3(1.0, 0.25, 0.18);
	ALBEDO = mix(calm, hot, alert);
	ALPHA = (1.0 - d) * (1.0 - d) * (0.10 + alert * 0.22) * smoothstep(0.0, 0.08, d);
}
"""
	var cone := MeshInstance3D.new()
	cone.mesh = _cone_mesh
	var material := ShaderMaterial.new()
	material.shader = _cone_shader
	cone.material_override = material
	cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(cone)
	return cone


## An eye drawn by a shader: an outline that fills from the bottom with suspicion.
func _make_eye() -> Sprite3D:
	if _eye_shader == null:
		_eye_shader = Shader.new()
		_eye_shader.code = """shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_test_disabled, shadows_disabled;
uniform float fill = 0.0;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	p.y *= 1.9;
	float lid = 1.0 - abs(p.x);
	float inside = step(abs(p.y), lid * lid * 0.95 + 0.02);
	float rim = inside - step(abs(p.y), lid * lid * 0.95 - 0.16) * step(abs(p.x), 0.86);
	float pupil = step(length(vec2(p.x, p.y / 1.9)), 0.26);
	float level = step(1.0 - UV.y, fill);
	vec3 col = mix(vec3(1.0), COLOR.rgb, level);
	ALBEDO = col;
	ALPHA = clamp(rim + inside * (pupil * 0.9 + level * 0.55), 0.0, 1.0) * COLOR.a;
}
"""
	var eye := Sprite3D.new()
	var image := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	eye.texture = ImageTexture.create_from_image(image)
	eye.pixel_size = 0.22
	var material := ShaderMaterial.new()
	material.shader = _eye_shader
	eye.material_override = material
	eye.visible = false
	add_child(eye)
	return eye


func put_out(index: int) -> void:
	lit.erase(index)
	if _ward_props.has(index): (_ward_props[index] as RaidWard).put_out(true)


func wire_state() -> Dictionary:
	var open := {}
	for i in opened: open[i] = true
	return {lit = lit.keys(), woken = woken, opened = open.keys()}


## Client: the events RaidServer sends ([op, ...]).
func raid_event(args: Array) -> void:
	if args.is_empty(): return
	match str(args[0]):
		"state":
			var state: Dictionary = args[1]
			var still: Array = state.get("lit", [])
			for i: int in lit.keys():
				if not i in still:
					lit.erase(i)
					if _ward_props.has(i): (_ward_props[i] as RaidWard).put_out(false)
			woken = bool(state.get("woken", false))
			for i: int in state.get("opened", []): _chest_opened(i, false)
			RaidStatus.refresh(self)
		"opened":  # [index, bag id, who]
			_chest_opened(int(args[1]), true)
			ChestReveal.show_for(self, int(args[2]), str(args[3]))
		"sus":  # [enemy net id, 0..1]: a keeper's suspicion
			_seen[int(args[1])] = float(args[2])
		"ward":  # [index, who]
			put_out(int(args[1]))
			var w := ward(int(args[1]))
			if not w.is_empty(): GameAudio.play("raid.ward_out", w.pos)
			RaidStatus.refresh(self)
		"wake":  # [who]
			woken = true
			GameAudio.play("raid.wake")
			if glow: glow.set_level(-0.4, 0.6, 2.5)
			FellowshipCelebration.play(get_tree().root, "%s WAKES" % str(definition.name).to_upper().trim_prefix("THE "),
				("A keeper raised the alarm." if args.size() > 2 and str(args[2]) == "guard" else "A hoard was unlocked while the %s burned." % str(site.get("wards", "wards"))), Color("ff6a5a"), "")
			RaidStatus.refresh(self)


func _chest_opened(index: int, animated: bool) -> void:
	opened[index] = true
	var prop: LootBag = _chest_props.get(index)
	if is_instance_valid(prop):
		_chest_props.erase(index)
		if animated:
			if RaidLoot.is_hoard(str(chest(index).get("type", ""))): GameAudio.play("raid.unlock", prop.global_position)
			GameAudio.play("fellowship.chest_open", prop.global_position)
		prop.queue_free()


func _place_chest(c: Dictionary) -> void:
	if opened.has(int(c.index)): return
	var prop := LootBag.new({id = -1000 - int(c.index), type = c.type, expires = 1 << 62, pos = c.pos, yaw = c.yaw})
	add_child(prop)
	var target := RaidChestTarget.new()
	target.world = self
	target.index = int(c.index)
	target.hoard = RaidLoot.is_hoard(str(c.type))
	target.title = LootBag.display_name(str(c.type))
	target.position = Vector3(0, 0.4, 0)
	prop.add_child(target)
	_chest_props[int(c.index)] = prop


func _place_ward(w: Dictionary) -> void:
	var prop := RaidWard.new()
	prop.style = str(site.get("style", "manor"))
	prop.color = site.get("color", Color.WHITE)
	prop.position = w.pos
	prop.rotation.y = float(w.yaw)
	add_child(prop)
	if not lit.has(int(w.index)): prop.put_out(false)
	var target := InteractionTarget.new()
	target.title = str(site.get("ward", "Ward"))
	target.action_text = str(site.get("verb", "Put out"))
	target.hold = true
	target.reach = 3.0
	target.position = Vector3(0, 0.6, 0)
	var index := int(w.index)
	target.activated.connect(func(_p: Node3D) -> void:
		if lit.has(index) and Net.is_client(): Net.client.send_action("raid", ["ward", index]))
	prop.add_child(target)
	prop.target = target
	_ward_props[index] = prop


func _exit_tree() -> void:
	if guards != null:
		guards.release()
		guards = null
	super()
	for key in _packs: Enemies.pack_overrides.erase(key)
