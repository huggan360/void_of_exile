class_name Arrows
extends Node3D
## Flying projectiles. Each weapon's shots look different, built from little
## voxel boxes in the weapon's colors (Item.projectile): plain arrows at low
## grades, glowing tips from G3, voxel trails from G4, and Divine shapes such
## as fire bolts and dark orbs. Shots can weave side to side (wave_amp) or
## pierce through what they hit.
##
## Each step casts a ray along the path: obstacles take a hit, anything else
## (terrain) makes the projectile stick for a moment (or vanish, for magic).
##
## Charged shots pass `mods`: {speed, size, range} multipliers, `spiral`
## (two voxel streams corkscrewing behind the shot), `pierce` (override) and
## `burst` (a name reported through `ended` when the shot stops, e.g. to
## explode).
##
## Shots from other players online are `visual` (mods.visual): they fly and
## stop the same way but hurt nothing here (their own client reports their
## hits). mods.exclude: one more body they pass through (their shooter).

signal hit(target: Node, damage: int, weapon: Item)
## A shot with a `burst` mod stopped (hit something or ran out of range).
signal ended(position: Vector3, burst: String, weapon: Item, hit_object: bool)

const SPIRAL_RADIUS := 0.28
const SPIRAL_SPIN := 70.0  # radians per second (about one turn per 2-3 m of flight)

const STUCK_TIME := 1.2

## Bodies the projectiles pass through (the shooter).
var exclude: Array[RID] = []

var _meshes := {}  # weapon id -> [body mesh, glow mesh]
var _shots: Array[Dictionary] = []


## Fires one projectile. `phase` sets which way a weaving shot starts.
func spawn(origin: Vector3, direction: Vector3, damage: int, weapon: Item, phase := 0.0,
		trail_override := "", mods := {}) -> void:
	if not origin.is_finite() or not direction.is_finite() or direction.is_zero_approx():
		return
	direction = direction.normalized()
	var p: Dictionary = weapon.projectile.duplicate()
	if mods.has("style"): p.style = mods.style
	var node := Node3D.new()
	var meshes := _meshes_for(weapon, str(p.get("style", "arrow")))
	for i in 2:
		if meshes[i] == null:
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = meshes[i]
		mi.material_override = VoxModel.shot_material(i == 1)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(mi)
	node.scale = Vector3.ONE * p.get("size", 1.0) * mods.get("size", 1.0)
	_magic_look(weapon, str(p.get("style", "arrow")), node)
	add_child(node)
	if str(weapon.kind) in ["Wand", "Spell"] and float(mods.get("delay", 0)) <= 0.0:
		var a: Color = p.get("color", Color(0.5, 0.75, 1.0))
		MagicOrb.cast_flare(self, origin, direction, a, p.get("color2", a.lerp(Color.WHITE, 0.55)), 0.22)
	node.global_transform = Transform3D(_flight_basis(direction), origin).scaled_local(node.scale)
	if p.get("glow",false): GameAudio.projectile_flight(node,bool(mods.get("visual",false)))
	if p.get("trail", false) or trail_override != "":
		node.add_child(_make_trail(weapon, trail_override if trail_override != "" else str(p.get("particles", ""))))
	var spinner: Node3D = null
	if mods.get("spiral", false):
		spinner = _make_spiral(weapon)
		node.add_child(spinner)
	var speed: float = p.get("speed", 24.0) * mods.get("speed", 1.0)
	_shots.append({
		node = node, origin = origin, direction = direction, speed = speed,
		travelled = 0.0, range = weapon.projectile_range() * mods.get("range", 1.0), stuck = false, life = 0.0,
		damage = damage, weapon = weapon, phase = phase, hit = {}, hit_object = false,
		wave_amp = mods.get("wave_amp", p.get("wave_amp", 0.0)), wave_freq = p.get("wave_freq", 0.0),
		lift_amp = mods.get("lift_amp", p.get("lift_amp", 0.0)), orbit = p.get("orbit", false),
		up = mods.get("up", Vector3.UP),
		motion = str(p.get("signature", "")), delay = clampf(float(mods.get("delay", 0)), 0.0, 0.5),
		pierce = mods.get("pierce", p.get("pierce", false)),
		magic = p.get("style", "arrow") not in ["arrow", "trident"] if mods.has("style") else bool(p.get("magic", p.get("style", "arrow") not in ["arrow", "trident"])),
		secondary = mods.get("secondary", false), cone_deg = mods.get("cone_deg", 0.0),
		base_scale = node.scale,
		spinner = spinner, burst = mods.get("burst", ""), done = false, visual = mods.get("visual", false),
		exclude = mods.get("exclude", RID()),
	})
	if float(mods.get("delay", 0)) > 0:
		node.hide()
		for particles: GPUParticles3D in node.find_children("*", "GPUParticles3D", true, false): particles.emitting = false


func clear() -> void:
	for s in _shots:
		s.node.queue_free()
	_shots.clear()


func _physics_process(delta: float) -> void:
	if not FrameTrace.enabled:
		_physics_step(delta)
		return
	var started := Time.get_ticks_usec()
	_physics_step(delta)
	FrameTrace.record("player/arrows", started)


func _physics_step(delta: float) -> void:
	var space := get_world_3d().direct_space_state
	for s in _shots:
		if s.delay > 0.0:
			s.delay = maxf(0.0, float(s.delay) - delta)
			if s.delay > 0.0: continue
			s.node.show()
			for particles: GPUParticles3D in s.node.find_children("*", "GPUParticles3D", true, false): particles.emitting = true
		if s.stuck:
			s.life -= delta
			s.node.scale = Vector3.ONE * clampf(s.life / 0.3, 0.01, 1.0)
			continue
		if s.spinner:
			s.spinner.rotate_object_local(Vector3.FORWARD, SPIRAL_SPIN * delta)
		var from: Vector3 = s.node.global_position
		s.travelled = minf(s.range, s.travelled + s.speed * delta)
		var to := _position_at(s, s.travelled)
		var sanctuary := SpellSanctuary.intercept(self, from, to, s.origin)
		if not sanctuary.is_empty():
			s.node.global_position = sanctuary.position
			s.travelled = s.range
			s.life = 0.0
			s.stuck = true
			continue
		var cone_radius := 0.0
		if s.cone_deg > 0.0:
			cone_radius = maxf(0.15, s.travelled * tan(deg_to_rad(s.cone_deg * 0.5)))
			s.node.scale = Vector3(cone_radius * 2.0, cone_radius * 2.0, s.base_scale.z)
			if s.spinner: s.spinner.scale = Vector3.ONE * (0.5 / SPIRAL_RADIUS)
		var query := PhysicsRayQueryParameters3D.create(from, to)
		query.exclude = exclude if not s.exclude.is_valid() else exclude + [s.exclude]
		var result := space.intersect_ray(query)
		while not result.is_empty() and result.collider.has_method("take_hit") and not result.collider is TheorySurface and s.pierce and not s.visual:
			# Piercing: hit it, remember it, and keep going.
			var id: int = result.collider.get_instance_id()
			if not s.hit.has(id):
				s.hit[id] = true
				_deal_hit(s, result.collider, result.position)
				GameAudio.projectile_hit(s.weapon, result.position, true, bool(s.visual))
				hit.emit(result.collider, s.damage, s.weapon)
			query.exclude = query.exclude + [result.rid]
			result = space.intersect_ray(query)
		s.hit_object = not result.is_empty()
		if result.is_empty():
			if cone_radius > 0.0: _cone_hits(s, from, to, cone_radius)
			# Zero-delta frames and position rounding in distant realms can leave
			# a shot in the same place. Keep its last heading until it moves.
			var movement := to - from
			if not movement.is_zero_approx():
				s.node.global_transform = Transform3D(_flight_basis(movement), to).scaled_local(s.node.scale)
			else:
				s.node.global_position = to
		elif result.collider.has_method("take_hit"):
			s.node.global_position = result.position
			if not s.visual:
				_deal_hit(s, result.collider, result.position)
				hit.emit(result.collider, s.damage, s.weapon)
			GameAudio.projectile_hit(s.weapon, result.position, true, bool(s.visual))
			s.travelled = s.range  # done
		elif s.magic:
			s.node.global_position = result.position
			GameAudio.projectile_hit(s.weapon, result.position, false, bool(s.visual))
			s.travelled = s.range  # magic shots fizzle on walls
		else:
			s.node.global_position = result.position
			GameAudio.projectile_hit(s.weapon, result.position, false, bool(s.visual))
			s.stuck = true
			s.life = STUCK_TIME
		if s.travelled >= s.range and not s.stuck:
			s.life = 0.0
			s.stuck = true
		if s.stuck and not s.done:
			GameAudio.stop(s.node.get_meta("flight_audio",{}),.06)
			s.done = true
			if s.magic: _splash(s)
			if s.burst != "" and not s.visual:
				ended.emit(s.node.global_position, s.burst, s.weapon, s.hit_object)
				s.life = 0.0  # bursting shots don't stay stuck in the wall

	for i in range(_shots.size() - 1, -1, -1):
		if _shots[i].stuck and _shots[i].life <= 0.0:
			_shots[i].node.queue_free()
			_shots.remove_at(i)


func _flight_basis(direction: Vector3) -> Basis:
	var up := Vector3.FORWARD if absf(direction.normalized().dot(Vector3.UP)) > 0.999 else Vector3.UP
	return Basis.looking_at(direction, up)


func _deal_hit(s: Dictionary, target: Node, at: Vector3) -> void:
	if target is Enemy:
		(target as Enemy).receive_weapon_hit(at, s.direction, s.damage, s.weapon, s.secondary)
	else:
		target.take_hit(at, s.direction, s.damage)


## A moving eight-degree wave front. Width grows with distance, and the
## terrain ray clips its front; walls also block each off-center target.
func _cone_hits(s: Dictionary, from: Vector3, to: Vector3, radius: float) -> void:
	if s.visual: return
	var shape := CapsuleShape3D.new()
	shape.radius = radius
	shape.height = from.distance_to(to) + radius * 2.0
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	# Capsule's long axis is local Y; align it with flight direction.
	var basis := Basis(Quaternion(Vector3.UP, s.direction))
	query.transform = Transform3D(basis, (from + to) * 0.5)
	query.collision_mask = Player.ENEMY_LAYER | Player.OBSTACLE_LAYER
	for result in get_world_3d().direct_space_state.intersect_shape(query, 64):
		var target: Node3D = result.collider
		var id := target.get_instance_id()
		if s.hit.has(id) or not target.has_method("take_hit"): continue
		var target_pos: Vector3 = target.global_position + Vector3.UP * (target.height() * 0.5 if target is Enemy else 0.8)
		var along: float = (target_pos - s.origin).dot(s.direction)
		if along <= 0.0: continue
		var lateral: float = (target_pos - s.origin - s.direction * along).length()
		var tolerance: float = target.def.hit_radius * target.def.model_scale if target is Enemy else 0.5
		if lateral > along * tan(deg_to_rad(4.0)) + tolerance: continue
		var wall := PhysicsRayQueryParameters3D.create(s.origin, target_pos, Player.TERRAIN_LAYER | Player.OBSTACLE_LAYER)
		wall.exclude = [target.get_rid()] if target is CollisionObject3D else []
		if not get_world_3d().direct_space_state.intersect_ray(wall).is_empty(): continue
		s.hit[id] = true
		_deal_hit(s, target, target_pos)
		GameAudio.projectile_hit(s.weapon,target_pos,true,false)
		hit.emit(target, s.damage, s.weapon)


## Wand and spell shots are pure magic (MagicOrb, or a fireball for fire
## items); special bows and tridents (G7 and up, Legendary, Divine) carry a
## magic or fire touch on the shot. The server builds none of it.
func _magic_look(weapon: Item, style: String, node: Node3D) -> void:
	if not MagicOrb.shows(): return
	var wandish := str(weapon.kind) in ["Wand", "Spell"]
	if wandish and not style.begins_with("legend_") and not weapon.is_artifact():
		for child in node.get_children():
			if child is MeshInstance3D: (child as MeshInstance3D).visible = false
		node.add_child(MagicOrb.for_item(weapon, 0.24 + minf(weapon.tier, 7) * 0.012, weapon.is_special()))
	elif wandish or weapon.is_special() or weapon.tier >= 7:
		node.add_child(MagicOrb.for_item(weapon, 0.13, false))


func _splash(s: Dictionary) -> void:
	var p: Dictionary = s.weapon.projectile
	var a: Color = p.get("color", Color(0.5, 0.75, 1.0))
	MagicOrb.burst(self, s.node.global_position, a, p.get("color2", a.lerp(Color.WHITE, 0.55)), MagicOrb.element_of(s.weapon),
			0.22 + (0.08 if s.weapon.is_special() else 0.0))
	if s.hit_object:
		GameAudio.play("magic_explosion", s.node.global_position, {source_id = get_instance_id(), cooldown = 0.1})
	var points := PackedVector3Array()
	var colors := PackedColorArray()
	var tint: Color = s.weapon.projectile.get("color", Color.WHITE)
	var festival: bool = s.weapon.is_artifact() and str(s.weapon.projectile.get("style", "")) == "festival_orb"
	for i in (42 if festival else 14):
		points.append(s.node.global_position + Vector3(randf_range(-0.12, 0.12), randf_range(-0.12, 0.12), randf_range(-0.12, 0.12)))
		colors.append(Color.from_hsv(float(i) / 42.0, 0.55, 1.0) if festival else tint.lightened(randf_range(0.0, 0.4)))
	Debris.burst_flash(self, points, colors, 0.075, 14, s.node.global_position - s.direction * 0.1, s.node.global_position.y - 0.8, 0.45)


## Where a shot is after flying `distance` meters (weaving shots swing side
## to side around their straight line).
func _position_at(s: Dictionary, distance: float) -> Vector3:
	var pos: Vector3 = s.origin + s.direction * distance
	if str(s.get("motion", "")) != "":
		var side: Vector3 = s.direction.cross(s.up).normalized()
		if side.is_zero_approx():
			var axis := Vector3.FORWARD if absf(s.direction.dot(Vector3.FORWARD)) < 0.95 else Vector3.RIGHT
			side = s.direction.cross(axis).normalized()
		var lift: Vector3 = side.cross(s.direction).normalized()
		var offset := LegendaryProjectiles.offset(s, distance)
		return pos + side * offset.x + lift * offset.y + s.direction * offset.z
	if s.wave_amp > 0.0 or s.lift_amp > 0.0:
		var side: Vector3 = s.direction.cross(s.up).normalized()
		if side.is_zero_approx():
			var axis := Vector3.FORWARD if absf(s.direction.dot(Vector3.FORWARD)) < 0.95 else Vector3.RIGHT
			side = s.direction.cross(axis).normalized()
		var lift: Vector3 = side.cross(s.direction).normalized()
		# Ramps in over the first meter so both shots leave the bow together.
		var ramp := clampf(distance, 0.0, 1.0)
		var phase: float = distance / s.speed * s.wave_freq + s.phase
		pos += side * sin(phase) * s.wave_amp * ramp
		pos += lift * (cos(phase) if s.orbit else sin(phase * 0.7)) * s.lift_amp * ramp
	return pos


# --- Looks --------------------------------------------------------------------------

func _meshes_for(weapon: Item, style: String) -> Array:
	var key := weapon.id + ":" + style
	if _meshes.has(key):
		return _meshes[key]
	var p: Dictionary = weapon.projectile
	var c1: Color = p.get("color", Color.WHITE)
	var c2: Color = p.get("color2", Color.GRAY)
	var glow: bool = p.get("glow", false)
	var body := SurfaceTool.new()
	var lit := SurfaceTool.new()
	body.begin(Mesh.PRIMITIVE_TRIANGLES)
	lit.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tip_tool := lit if glow else body
	if weapon.id.ends_with("_ofiron"):
		_iron_mesh(body, lit, weapon.kind)
	if style.begins_with("legend_"):
		LegendaryProjectiles.build(self, body, lit, style.trim_prefix("legend_"), c1, c2)
	match "iron" if weapon.id.ends_with("_ofiron") else ("legendary" if style.begins_with("legend_") else style):
		"facet_lance", "facet_crescent", "facet_comet", "solar_disc", "bell_shard", "seed_star", "ember_crown", "festival_orb", "festival_spark", "petal_kite", "orbit_pearl", "clock_shard":
			_signature_mesh(body, lit, style, c1, c2)
		"arrow":
			_box(body, Vector3(0, 0, 0.05), Vector3(0.05, 0.05, 0.7), c2)  # shaft
			_box(tip_tool, Vector3(0, 0, -0.34), Vector3(0.11, 0.11, 0.14), c1)  # head
			_box(body, Vector3(0.06, 0, 0.36), Vector3(0.08, 0.03, 0.14), c1)  # fletching
			_box(body, Vector3(-0.06, 0, 0.36), Vector3(0.08, 0.03, 0.14), c1)
			_box(body, Vector3(0, 0.06, 0.36), Vector3(0.03, 0.08, 0.14), c1)
		"trident":
			_box(body, Vector3(0, 0, 0.12), Vector3(0.055, 0.055, 0.9), c2.darkened(0.3))
			_box(tip_tool, Vector3(0, 0, -0.32), Vector3(0.4, 0.07, 0.08), c1)
			for x in [-0.18, 0.0, 0.18]:
				_box(tip_tool, Vector3(x, 0, -0.48), Vector3(0.07, 0.07, 0.3), c1)
		"water":
			for i in 4:
				_box(lit, Vector3(0, 0, i * 0.11), Vector3.ONE * (0.15 - i * 0.02), c1.lerp(c2, i / 4.0))
		"bolt":
			_box(lit, Vector3(0, 0, -0.2), Vector3(0.14, 0.14, 0.3), c1)
			_box(lit, Vector3(0, 0, 0.12), Vector3(0.1, 0.1, 0.3), c2)
			_box(lit, Vector3(0, 0, 0.38), Vector3(0.06, 0.06, 0.2), c2.darkened(0.2))
		"serpent":
			# Tapered S-shaped body, horned skull, ivory fangs and magenta spine.
			for i in 10:
				var t := i / 9.0
				var at := Vector3(sin(t * TAU) * 0.13, 0, -0.27 + t * 0.95)
				_box(lit, at, Vector3(0.16 - t * 0.12, 0.13 - t * 0.09, 0.14), c1.lerp(c2, t * 0.40))
			_box(lit, Vector3(0, 0, -0.34), Vector3(0.25, 0.16, 0.23), c1)
			for side in [-1.0, 1.0]:
				_box(lit, Vector3(side * 0.09, 0.09, -0.26), Vector3(0.055, 0.11, 0.08), c2)
				_box(lit, Vector3(side * 0.07, -0.075, -0.44), Vector3(0.035, 0.09, 0.07), c2)
				_box(lit, Vector3(side * 0.085, 0.02, -0.44), Vector3(0.035, 0.04, 0.025), Color.WHITE)
		"fang":
			# A dripping venom glob with two curved fangs in front.
			_box(lit, Vector3(0, 0, 0.05), Vector3(0.2, 0.18, 0.26), c1)
			_box(lit, Vector3(0, -0.06, 0.24), Vector3(0.12, 0.1, 0.16), c1.lerp(c2, 0.4))
			_box(body, Vector3(0, -0.1, 0.4), Vector3(0.06, 0.06, 0.1), c2)
			for side in [-1.0, 1.0]:
				_box(lit, Vector3(side * 0.08, -0.02, -0.16), Vector3(0.05, 0.05, 0.16), Color("f2ffe0"))
				_box(lit, Vector3(side * 0.05, -0.06, -0.27), Vector3(0.04, 0.05, 0.08), Color("f2ffe0"))
		"crescent":
			# A flat crescent, dark inside and burning at the rim, opening forwards.
			for i in 9:
				var a := lerpf(-1.25, 1.25, i / 8.0)
				var at := Vector3(sin(a) * 0.32, 0, -cos(a) * 0.32 + 0.22)
				var rim := absf(a) < 1.0
				_box(lit if rim else body, at, Vector3(0.11, 0.06 if rim else 0.05, 0.11), c1 if rim else c2)
				_box(body, at * Vector3(0.7, 1, 0.7) + Vector3(0, 0, 0.07), Vector3(0.08, 0.05, 0.08), c2)
			_box(lit, Vector3(0, 0, -0.08), Vector3(0.09, 0.09, 0.09), c1.lightened(0.4))
		"thorn":
			# A rose stem: dark stem, paired thorns, a crimson point and a bud at the back.
			_box(body, Vector3(0, 0, 0.06), Vector3(0.07, 0.07, 0.72), c2)
			_box(tip_tool, Vector3(0, 0, -0.36), Vector3(0.12, 0.12, 0.2), c1)
			_box(tip_tool, Vector3(0, 0, -0.5), Vector3(0.06, 0.06, 0.1), c1.lightened(0.3))
			for z in [-0.12, 0.14]:
				for side in [-1.0, 1.0]: _box(lit, Vector3(side * 0.08, 0, z), Vector3(0.09, 0.04, 0.06), c1)
			for side in [-1.0, 1.0]: _box(lit, Vector3(side * 0.07, 0, 0.42), Vector3(0.08, 0.1, 0.12), c1.darkened(0.15))
			_box(lit, Vector3(0, 0.05, 0.44), Vector3(0.09, 0.09, 0.14), c1.lightened(0.15))
		"heart":
			# A big beating heart of blood.
			for x: int in [-1, 0, 1]:
				for y: int in [-1, 0, 1]:
					var lobe := y == 1 and x != 0
					if y == -1 and x != 0: continue
					_box(lit if (x + y) % 2 == 0 else body, Vector3(x * 0.11 + (x * 0.03 if lobe else 0.0), y * 0.11, 0),
						Vector3(0.12, 0.12, 0.16), c1 if lobe or (x == 0 and y == 0) else c1.darkened(0.25))
			_box(body, Vector3(0, -0.21, 0), Vector3(0.07, 0.08, 0.1), c2)
			_box(lit, Vector3(0.04, 0.1, -0.09), Vector3(0.05, 0.05, 0.04), Color("ffb0b0"))
		"stormbolt":
			# A forked lightning bolt, mirrored around the flight line, a storm-eye core at the back.
			_box(lit, Vector3(0, 0, -0.42), Vector3(0.07, 0.07, 0.12), c1.lightened(0.4))
			for side in [-1.0, 1.0]:
				for k in 3:
					_box(lit, Vector3(side * (0.05 + (k % 2) * 0.07), 0, -0.3 + k * 0.12), Vector3(0.07, 0.06, 0.1), c1)
			_box(lit, Vector3(0, 0, 0.12), Vector3(0.1, 0.07, 0.1), c1.lightened(0.2))
			_box(body, Vector3(0, 0, 0.26), Vector3(0.16, 0.08, 0.14), c2)
			_box(lit, Vector3(0, 0.05, 0.26), Vector3(0.06, 0.04, 0.06), c1.lightened(0.5))
		"goldshot":
			# A gilded slug: bright nose, banded casing.
			_box(lit, Vector3(0, 0, -0.04), Vector3(0.13, 0.13, 0.24), c1)
			_box(lit, Vector3(0, 0, -0.2), Vector3(0.09, 0.09, 0.08), c1.lightened(0.35))
			_box(body, Vector3(0, 0, 0.1), Vector3(0.15, 0.15, 0.05), c2)
			_box(body, Vector3(0, 0, 0.17), Vector3(0.12, 0.12, 0.06), c1.darkened(0.3))
		"prism":
			# A flat triangular prism, point forward, splitting light into bands.
			var bands := [Color("e8365f"), Color("f08a1c"), Color("e6c81e"), Color("2fc46a"), Color("2f8ee8"), Color("8a4fe8")]
			for row in 5:
				var half := row
				for x in range(-half, half + 1):
					_box(lit, Vector3(x * 0.06, 0, -0.2 + row * 0.07), Vector3(0.06, 0.07, 0.07), bands[(absi(x) + row) % bands.size()])
			_box(body, Vector3(0, 0.02, 0.1), Vector3(0.58, 0.06, 0.04), c1.darkened(0.3))
		"shard":
			# Prismatic splinters that never agree on a colour.
			var hues := [c1, c2, Color("6cc8ff"), Color("fff35c"), Color("b66bff")]
			for i in 7:
				var a := TAU * i / 7.0
				_box(lit, Vector3(cos(a) * 0.1, sin(a) * 0.1, -0.1 + (i % 3) * 0.12), Vector3(0.06, 0.06, 0.22), hues[i % hues.size()])
			_box(lit, Vector3(0, 0, -0.25), Vector3(0.08, 0.08, 0.16), Color.WHITE)
		"cinder":
			# A charred lump with a glowing core and a cracked crust.
			_box(lit, Vector3.ZERO, Vector3(0.13, 0.13, 0.13), c1)
			for d in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, -1, 0), Vector3(0, 0, 1)]:
				_box(body, d * 0.09, Vector3(0.1, 0.1, 0.1), c2)
			_box(lit, Vector3(0.09, 0.09, 0), Vector3(0.04, 0.04, 0.04), c1.lightened(0.3))
			_box(lit, Vector3(-0.09, 0, 0.09), Vector3(0.04, 0.04, 0.04), c1)
		"spore":
			# A soft puffball with glowing teal pores.
			for x: int in [-1, 0, 1]:
				for y: int in [-1, 0, 1]:
					for z: int in [-1, 0, 1]:
						if absi(x) + absi(y) + absi(z) > 2: continue
						var pore := (x + y * 2 + z * 3) % 4 == 0 and not (x == 0 and y == 0 and z == 0)
						_box(lit if pore else body, Vector3(x, y, z) * 0.11, Vector3.ONE * 0.12, c2 if pore else c1)
			_box(lit, Vector3(0, 0.17, 0), Vector3(0.06, 0.06, 0.06), Color("fff0c0"))
		"cannonball":
			for x: int in [-1, 0, 1]:
				for y: int in [-1, 0, 1]:
					for z: int in [-1, 0, 1]:
						if absi(x) + absi(y) + absi(z) <= 2:
							_box(body, Vector3(x, y, z) * 0.1, Vector3.ONE * 0.1, c1.lightened(0.15 if y == 1 else 0.0))
			_box(body, Vector3(0, 0.12, 0.08), Vector3(0.03, 0.08, 0.03), Color("6a5a40"))  # the fuse
			_box(lit, Vector3(0, 0.18, 0.09), Vector3(0.06, 0.06, 0.06), c2)
		"feather":
			_box(lit, Vector3(0, 0, 0.05), Vector3(0.03, 0.03, 0.8), c2)
			for i in 6:
				var z := -0.25 + i * 0.1
				var w := 0.16 - absf(i - 2.5) * 0.03
				_box(lit, Vector3(0.05, 0, z), Vector3(w, 0.02, 0.09), c1 if i % 2 else c1.lightened(0.25))
				_box(lit, Vector3(-0.05, 0, z), Vector3(w, 0.02, 0.09), c1.darkened(0.1) if i % 2 else c1)
		"wisp":
			# A little soul flame: a bright head and a tail that fades back.
			_box(lit, Vector3(0, 0, -0.12), Vector3(0.14, 0.14, 0.14), c1.lightened(0.35))
			for i in 4:
				var k := i / 4.0
				_box(lit, Vector3(sin(i * 1.7) * 0.03, 0, 0.0 + i * 0.09), Vector3.ONE * (0.11 - k * 0.07), c1.lerp(c2, k))
		"icespear":
			_box(body, Vector3(0, 0, 0.15), Vector3(0.05, 0.05, 0.85), Color("4a5262"))
			_box(tip_tool, Vector3(0, 0, -0.3), Vector3(0.34, 0.06, 0.07), c2)
			for x in [-0.15, 0.0, 0.15]:
				_box(tip_tool, Vector3(x, 0, -0.45 - (0.06 if x == 0.0 else 0.0)), Vector3(0.07, 0.07, 0.28), c1)
		"pane":
			# A diamond of stained glass in a lead frame.
			var glass := [c1, c2, Color("4a6ae0"), Color("f0c04a")]
			for i in 4:
				var a := i * PI * 0.5
				_box(lit, Vector3(cos(a) * 0.09, 0, sin(a) * 0.09), Vector3(0.11, 0.03, 0.11), glass[i])
			_box(body, Vector3.ZERO, Vector3(0.3, 0.02, 0.025), Color("18161c"))
			_box(body, Vector3.ZERO, Vector3(0.025, 0.02, 0.3), Color("18161c"))
		"candle":
			_box(lit, Vector3(0, 0, -0.1), Vector3(0.1, 0.1, 0.14), Color("fff6e0"))
			_box(lit, Vector3(0, 0, 0.02), Vector3(0.15, 0.15, 0.12), c1)
			_box(lit, Vector3(0, 0, 0.14), Vector3(0.1, 0.1, 0.14), c2)
			_box(body, Vector3(0, -0.08, 0.2), Vector3(0.05, 0.05, 0.08), Color("ece6d8"))
		"star":
			# Five points lying flat (so the game camera sees the whole star), one aimed forward.
			_box(lit, Vector3.ZERO, Vector3(0.13, 0.08, 0.13), Color("fffbe8"))
			for i in 5:
				var a := -PI * 0.5 + i * TAU / 5.0
				_box(lit, Vector3(cos(a) * 0.12, 0, sin(a) * 0.12), Vector3(0.09, 0.07, 0.09), c1)
				_box(lit, Vector3(cos(a) * 0.21, 0, sin(a) * 0.21), Vector3(0.06, 0.05, 0.06), c2)
		"orb":
			for x: int in [-1, 0, 1]:
				for y: int in [-1, 0, 1]:
					for z: int in [-1, 0, 1]:
						if absi(x) + absi(y) + absi(z) <= 2:
							var core := x == 0 and y == 0 and z == 0
							_box(lit if core or (x + y + z) % 2 == 0 else body,
									Vector3(x, y, z) * 0.1, Vector3.ONE * 0.1, c1 if core else c2)
	var meshes := [body.commit(), lit.commit()]
	for i in 2:
		if (meshes[i] as ArrayMesh).get_surface_count() == 0:
			meshes[i] = null
	_meshes[key] = meshes
	return meshes


## Adds a box (center, size) with a vertex color to a mesh being built.
func _box(st: SurfaceTool, center: Vector3, size: Vector3, color: Color) -> void:
	var h := size * 0.5
	var faces := [
		[Vector3(0, 0, -1), [Vector3(-1, -1, -1), Vector3(1, -1, -1), Vector3(1, 1, -1), Vector3(-1, 1, -1)]],
		[Vector3(0, 0, 1), [Vector3(1, -1, 1), Vector3(-1, -1, 1), Vector3(-1, 1, 1), Vector3(1, 1, 1)]],
		[Vector3(-1, 0, 0), [Vector3(-1, -1, 1), Vector3(-1, -1, -1), Vector3(-1, 1, -1), Vector3(-1, 1, 1)]],
		[Vector3(1, 0, 0), [Vector3(1, -1, -1), Vector3(1, -1, 1), Vector3(1, 1, 1), Vector3(1, 1, -1)]],
		[Vector3(0, 1, 0), [Vector3(-1, 1, -1), Vector3(1, 1, -1), Vector3(1, 1, 1), Vector3(-1, 1, 1)]],
		[Vector3(0, -1, 0), [Vector3(-1, -1, 1), Vector3(1, -1, 1), Vector3(1, -1, -1), Vector3(-1, -1, -1)]],
	]
	st.set_color(color)
	for face in faces:
		var n: Vector3 = face[0]
		var v: Array = face[1]
		st.set_normal(n)
		for idx in [0, 2, 1, 0, 3, 2]:
			st.add_vertex(center + (v[idx] as Vector3) * h)


## Two voxel streams on opposite sides of a spinning pivot: as the shot flies
## they leave a corkscrew behind it.
func _make_spiral(weapon: Item) -> Node3D:
	var spinner := Node3D.new()
	var color: Color = weapon.projectile.get("color", Color.WHITE)
	var streams: int = weapon.charge.get("streams", 2)
	for i in streams:
		var angle := TAU * i / streams
		var pm := ParticleProcessMaterial.new()
		pm.direction = Vector3.ZERO
		pm.spread = 0.0
		pm.initial_velocity_min = 0.0
		pm.initial_velocity_max = 0.0
		pm.gravity = Vector3.ZERO
		pm.color = color.lightened(0.25) if i % 2 else color
		var shrink := Curve.new()
		shrink.add_point(Vector2(0, 1))
		shrink.add_point(Vector2(1, 0))
		var shrink_tex := CurveTexture.new()
		shrink_tex.curve = shrink
		pm.scale_curve = shrink_tex
		var cube := BoxMesh.new()
		cube.size = Vector3.ONE * 0.08
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://shaders/fire_voxel.gdshader")
		mat.set_shader_parameter("brightness", 3.0)
		cube.material = mat
		var p := GPUParticles3D.new()
		p.process_material = pm
		p.draw_pass_1 = cube
		p.amount = 160
		p.lifetime = 0.4
		p.local_coords = false  # left hanging in the air: a corkscrew
		p.position = Vector3(cos(angle) * SPIRAL_RADIUS, sin(angle) * SPIRAL_RADIUS, 0.1)
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.visibility_aabb = AABB(Vector3(-3, -3, -3), Vector3(6, 6, 40))
		spinner.add_child(p)
	return spinner


func _make_trail(weapon: Item, trail_override: String) -> GPUParticles3D:
	var p: Dictionary = weapon.projectile
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 0, 1)
	pm.spread = 20.0
	pm.initial_velocity_min = 0.2
	pm.initial_velocity_max = 0.8
	pm.gravity = Vector3.ZERO
	pm.color = p.get("color", Color.WHITE)
	match trail_override:
		"facet":
			var gradient := Gradient.new()
			gradient.set_color(0, p.get("color2", Color.WHITE))
			gradient.set_color(1, Color(pm.color, 0.0))
			gradient.add_point(0.35, pm.color.lightened(0.25))
			var ramp := GradientTexture1D.new()
			ramp.gradient = gradient
			pm.color = Color.WHITE
			pm.color_ramp = ramp
			pm.spread = 12.0
			pm.initial_velocity_max = 0.35
		"festival", "constellation":
			pm.hue_variation_min = -1.0
			pm.hue_variation_max = 1.0
			pm.spread = 60.0
			pm.gravity = Vector3(0, -0.4, 0)
		"gold":
			pm.color = Color(1.0, 0.82, 0.35)
		"rainbow":
			pm.hue_variation_min = -1.0
			pm.hue_variation_max = 1.0
		"embers":
			pm.color = Color(1.0, 0.5, 0.15)
		"venom":  # drips fall away
			pm.color = Color("9cf03a")
			pm.gravity = Vector3(0, -6.0, 0)
			pm.hue_variation_min = -0.03
			pm.hue_variation_max = 0.03
		"blood":
			pm.color = Color("b8141e")
			pm.gravity = Vector3(0, -7.0, 0)
		"ash":  # smoke and sparks rise
			pm.color = Color("5a5552")
			pm.gravity = Vector3(0, 2.5, 0)
			pm.hue_variation_min = -0.02
			pm.hue_variation_max = 0.08
		"eclipse":  # gold and dusk
			pm.color = Color("ffb347")
			pm.hue_variation_min = -0.12
			pm.hue_variation_max = 0.0
		"madness":
			pm.color = Color("ff4fd8")
			pm.hue_variation_min = -1.0
			pm.hue_variation_max = 1.0
		"stormeye":  # pale storm sparks, now and then red
			pm.color = Color("a0e8ff")
			pm.spread = 35.0
			pm.hue_variation_min = -0.4
			pm.hue_variation_max = 0.05
		"spores":  # gold motes that drift up
			pm.color = Color("ffc04a")
			pm.gravity = Vector3(0, 0.8, 0)
			pm.spread = 40.0
			pm.hue_variation_min = -0.05
			pm.hue_variation_max = 0.25
		"brine":  # spray that falls away
			pm.color = Color("a8f0e8")
			pm.gravity = Vector3(0, -5.0, 0)
		"jade":
			pm.color = Color("4fd88a")
			pm.hue_variation_min = 0.0
			pm.hue_variation_max = 0.12
		"souls":  # cyan and pink, rising
			pm.color = Color("5ff0ff")
			pm.gravity = Vector3(0, 1.5, 0)
			pm.hue_variation_min = 0.0
			pm.hue_variation_max = 0.3
		"frost":
			pm.color = Color("d8f4ff")
			pm.gravity = Vector3(0, -1.0, 0)
		"prism":  # every color
			pm.color = Color("ff8af0")
			pm.hue_variation_min = -1.0
			pm.hue_variation_max = 1.0
		"wax":  # violet smoke and falling wax
			pm.color = Color("c070ff")
			pm.gravity = Vector3(0, -2.0, 0)
			pm.hue_variation_min = -0.05
			pm.hue_variation_max = 0.05
		"stardust":  # gold and white
			pm.color = Color("ffc24a")
			pm.spread = 30.0
			pm.hue_variation_min = 0.0
			pm.hue_variation_max = 0.06
		"petals":  # pink and teal, drifting
			pm.color = Color("f06aa8")
			pm.gravity = Vector3(0, -1.2, 0)
			pm.spread = 45.0
			pm.hue_variation_min = -0.5
			pm.hue_variation_max = 0.0
	var shrink := Curve.new()
	shrink.add_point(Vector2(0, 1))
	shrink.add_point(Vector2(1, 0))
	var shrink_tex := CurveTexture.new()
	shrink_tex.curve = shrink
	pm.scale_curve = shrink_tex
	var cube := BoxMesh.new()
	cube.size = Vector3.ONE * 0.07
	var identity := {}
	if weapon.is_legendary():
		identity = LegendaryProjectiles.trail(pm, str(p.get("trail_identity", "")))
		cube.size = identity.size
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/fire_voxel.gdshader")
	mat.set_shader_parameter("brightness", 2.5)
	cube.material = mat
	var particles := GPUParticles3D.new()
	particles.process_material = pm
	particles.draw_pass_1 = cube
	particles.amount = int(identity.get("amount", 24 if weapon.is_special() else 14))
	particles.lifetime = float(identity.get("life", 0.35))
	particles.local_coords = false  # stays behind in the air
	particles.position = Vector3(0, 0, 0.3)
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.visibility_aabb = AABB(Vector3(-2, -2, -2), Vector3(4, 4, 30))
	return particles


## Faceted gems, luminous edges and cut-glass silhouettes. These share the
## appeal of Refraction's splinters without copying its rainbow rosette.
func _signature_mesh(body: SurfaceTool, lit: SurfaceTool, style: String, main: Color, accent: Color) -> void:
	match style:
		"facet_lance":
			_crystal(body, Vector3.ZERO, 0.12, 0.85, main)
			for side in [-1.0, 1.0]:
				_crystal(lit, Vector3(side * 0.12, 0, 0.15), 0.045, 0.7, accent)
			_crystal(lit, Vector3(0, 0, -0.42), 0.07, 0.28, main.lightened(0.45))
		"facet_crescent":
			for i in 5:
				var x := (i - 2) * 0.1
				_crystal(lit if i % 2 == 0 else body, Vector3(x, 0, absf(x) * 1.7 - 0.2), 0.07, 0.4, main if i % 2 else accent)
		"facet_comet":
			_crystal(lit, Vector3(0, 0, -0.15), 0.15, 0.5, main.lightened(0.3))
			for i in 4:
				_crystal(body if i % 2 else lit, Vector3(sin(i * 1.6) * 0.1, cos(i * 1.6) * 0.07, i * 0.18), 0.09 - i * 0.012, 0.22, accent)
		"solar_disc", "orbit_pearl":
			_crystal(lit, Vector3.ZERO, 0.15, 0.3, main)
			for i in 8:
				var angle := TAU * i / 8.0
				_crystal(lit if i % 2 else body, Vector3(cos(angle), sin(angle), 0) * 0.23, 0.055, 0.22, accent if i % 2 else main)
		"bell_shard":
			for i in 4:
				var angle := TAU * i / 4.0
				_crystal(lit, Vector3(cos(angle) * 0.16, sin(angle) * 0.16, 0.05), 0.07, 0.55, main)
			_crystal(body, Vector3(0, 0, -0.27), 0.11, 0.25, accent)
		"seed_star", "ember_crown":
			_crystal(body, Vector3.ZERO, 0.15, 0.36, accent.darkened(0.3))
			for i in 5:
				var angle := TAU * i / 5.0
				_crystal(lit, Vector3(cos(angle) * 0.14, sin(angle) * 0.14, -0.05), 0.065, 0.36 if style == "seed_star" else 0.52, main)
		"festival_orb":
			for x in range(-2, 3):
				for y in range(-2, 3):
					for z in range(-2, 3):
						if x * x + y * y + z * z > 5: continue
						_box(lit if (x + y + z) % 3 else body, Vector3(x, y, z) * 0.12, Vector3.ONE * 0.13, main.lerp(accent, float((x - y + z + 9) % 4) / 4.0))
			for i in 5: _crystal(lit, Vector3(sin(i * 2.0), cos(i * 2.0), i * 0.18 + 0.2) * 0.2, 0.05, 0.28, accent)
		"festival_spark", "petal_kite", "clock_shard":
			_crystal(lit, Vector3.ZERO, 0.07, 0.5, main)
			for i in 4:
				var angle := TAU * i / 4.0
				_crystal(lit, Vector3(cos(angle) * 0.12, sin(angle) * 0.12, 0.1), 0.055, 0.23, accent if i % 2 else main.lightened(0.4))

func _crystal(tool: SurfaceTool, center: Vector3, radius: float, length: float, color: Color) -> void:
	var ring: Array[Vector3] = [Vector3(radius, 0, 0), Vector3(0, radius, 0), Vector3(-radius, 0, 0), Vector3(0, -radius, 0)]
	for end in [-1.0, 1.0]:
		for i in 4:
			var a := Vector3(0, 0, end * length * 0.5)
			var b := ring[i]
			var c := ring[(i + 1) % 4]
			var normal := (b - a).cross(c - a).normalized()
			if normal.dot((a + b + c) / 3.0) < 0.0:
				var swap := b
				b = c
				c = swap
				normal = -normal
			tool.set_normal(normal)
			tool.set_color(color.lightened(0.15) if i % 2 else color.darkened(0.1))
			for point in [a, b, c]: tool.add_vertex(center + point)


## Black iron shafts with white edges; charged shots reuse the authored silhouette.
func _iron_mesh(body: SurfaceTool, lit: SurfaceTool, kind: String) -> void:
	var iron := Color("303746")
	var edge := Color("dce3ef")
	var core := Color("c8a5ed")
	if kind == "Wand":
		_box(body, Vector3.ZERO, Vector3(0.26, 0.26, 0.44), iron)
		for axis in [Vector3.RIGHT, Vector3.UP]:
			_box(lit, axis * 0.16, Vector3(0.08, 0.08, 0.48), edge)
			_box(lit, -axis * 0.16, Vector3(0.08, 0.08, 0.48), edge)
		_box(lit, Vector3(0, 0, -0.28), Vector3(0.14, 0.14, 0.16), core)
	else:
		_box(body, Vector3(0, 0, 0.12), Vector3(0.08, 0.08, 0.95), iron)
		_box(body, Vector3(0, 0, -0.35), Vector3(0.32 if kind == "Trident" else 0.2, 0.06, 0.15), edge)
		for x in ([-0.16, 0.0, 0.16] if kind == "Trident" else [0.0]):
			_box(body, Vector3(x, 0, -0.5), Vector3(0.1, 0.08, 0.35), iron)
			_box(lit, Vector3(x, 0.04, -0.54), Vector3(0.04, 0.025, 0.32), edge)
		_box(lit, Vector3(0, 0, 0.5), Vector3(0.22, 0.05, 0.16), core)
