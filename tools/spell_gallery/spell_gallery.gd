extends Node3D
## Spells and fire, around a character standing in the middle of a round
## arena, so their look and animation can be judged without a fight. Each
## mode loops one effect; target dummies stand round the ring to be hit.
## Left/Right or A/D: next mode. 1-9: jump. Wheel: zoom. Right drag: turn.
## Modes come from add_mode(); spells add theirs in _spell_modes().

const ARENA := 16.0

var _modes: Array[Dictionary] = []
var _index := 0
var _generation := 0
var _stage: Node3D
var _yaw := 0.5
var _pitch := -0.75
var _distance := 11.5
var _camera: Camera3D
var _title: Label
var _text: Label
var character: Node3D
var dummies: Array[Node3D] = []
var class_id := "wizard"
var _reviewing := false
var _gallery_environment: WorldEnvironment
var _gallery_sun: DirectionalLight3D


func _ready() -> void:
	_build_world()
	_fire_modes()
	_spell_modes()
	_battle_modes()
	var start := 0
	var shots := ""
	var shot_modes: Array = []
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--mode="): start = int(arg.trim_prefix("--mode=")) - 1
		if arg.begins_with("--shots="): shots = arg.trim_prefix("--shots=")
		if arg.begins_with("--shot-modes="):
			for m in arg.trim_prefix("--shot-modes=").split(","): shot_modes.append(int(m))
	_show(start)
	if shots != "": _shoot(shots, shot_modes)


## Review stills: for each mode, pictures at a few moments, then quit.
## --shots=<dir> [--shot-modes=6,13,...] [--shot-times=0.8,2.0,3.5]
func _shoot(dir: String, modes: Array) -> void:
	_reviewing = true
	DirAccess.make_dir_recursive_absolute(dir)
	var times := [0.8, 2.0, 3.4]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shot-times="):
			times = Array(arg.trim_prefix("--shot-times=").split(",")).map(func(v: String) -> float: return float(v))
	if modes.is_empty(): modes = range(1, _modes.size() + 1)
	for m in modes:
		_show(int(m) - 1)
		var waited := 0.0
		for k in times.size():
			await wait(float(times[k]) - waited)
			waited = float(times[k])
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/mode%02d_%d.png" % [dir, int(m), k])
	_generation += 1
	_stage.queue_free()
	await get_tree().create_timer(0.3).timeout
	get_tree().quit()


# --- Modes ---------------------------------------------------------------------------

func add_mode(title: String, meaning: String, run: Callable) -> void:
	_modes.append({title = title, meaning = meaning, run = run})


## Is this mode still the one showing? (loops stop when it changes)
func live(generation: int) -> bool:
	return generation == _generation and is_inside_tree()


func wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _fire_modes() -> void:
	add_mode("CAMPFIRE", "The game's fire: flame tongues, billowing fire, embers, smoke, heat shimmer, glowing coals.", func(stage: Node3D, _g: int) -> void:
		var fire := VoxelFire.new(1.2)
		fire.contact_burn = false
		stage.add_child(fire)
		fire.position = Vector3(2.6, 0, 1.2))
	add_mode("MAGIC FIRES", "The same fire in every palette: fire, ghost, frost, void, holy, venom, blood.", func(stage: Node3D, _g: int) -> void:
		var names := FireFX.PALETTES.keys()
		for k in names.size():
			var fire := VoxelFire.new(0.9)
			fire.contact_burn = false
			fire.palette = str(names[k])
			stage.add_child(fire)
			fire.position = Vector3.FORWARD.rotated(Vector3.UP, TAU * k / names.size()) * 5.5)
	add_mode("BURNING", "A character on fire (the Burning status), and a burning tree.", func(stage: Node3D, _g: int) -> void:
		var fire := VoxelFire.new(1.0)
		fire.contact_burn = false
		fire.set_meta("burning_character", true)
		character.add_child(fire)
		fire.position.y = 0.6
		stage.tree_exiting.connect(fire.queue_free)
		var big := VoxelFire.new(1.6)
		big.contact_burn = false
		stage.add_child(big)
		big.position = Vector3(-4.0, 2.2, -2.0))
	add_mode("FIREBALLS", "Fireballs: churning core, comet tail, ember trail; they explode on the dummies.", func(stage: Node3D, g: int) -> void:
		var k := 0
		while live(g):
			var target := dummies[k % dummies.size()]
			k += 1
			_cast_pose(target.global_position)
			var ball := FireFX.fireball(0.38)
			stage.add_child(ball)
			var from := character.global_position + Vector3.UP * 1.3
			ball.global_position = from
			var to := target.global_position + Vector3.UP * 1.0
			var t := 0.0
			var flight := from.distance_to(to) / 16.0
			while t < flight and live(g):
				t += get_process_delta_time()
				var arc := sin(clampf(t / flight, 0.0, 1.0) * PI) * 0.8
				ball.global_position = from.lerp(to, clampf(t / flight, 0.0, 1.0)) + Vector3.UP * arc
				await get_tree().process_frame
			if is_instance_valid(ball): ball.queue_free()
			if not live(g): return
			FireFX.explode(stage, to, 1.4)
			_hit_dummy(target)
			await wait(0.55))
	add_mode("FIRE BLAST", "A big fire explosion: swelling fireball, billowing fire, shockwave, sparks, smoke, light.", func(stage: Node3D, g: int) -> void:
		while live(g):
			FireFX.explode(stage, Vector3(0, 1.2, -5.0), 3.0)
			await wait(2.4))


func _spell_modes() -> void:
	for spec: Array in [["WARD", "G5_spell", "Hold Space: the energy shield. A curtain of light climbs from the ground; every hit flares where it lands and ripples across."],
			["DIVINE WARD", "D_spell_ofthedivine", "A Divine spell's ward: finer, livelier veins in its own colours."],
			["BLACK MAGIC WARD", "D_spell_oftheblue", "Spell of the Blue: dark warp with blue sparks."],
			["HEX WARD", "D_spell_ofiron", "Tech spells raise a hex shield: a lattice whose cells light round each hit."],
			["PLASMA WARD", "D_spell_ofblood", "Blood, hellfire and dragonfire spells raise a plasma shield: red-hot streaks crawling and forking."]]:
		add_mode(spec[0], spec[2], _ward_mode.bind(str(spec[1])))
	add_mode("MAGIC SHOTS", "Wand shots are pure magic now (energy balls in their element); special bows and tridents carry a magic or fire touch. Each lands in a burst.", func(stage: Node3D, g: int) -> void:
		var arrows := Arrows.new()
		stage.add_child(arrows)
		var ids := ["G2_wand", "G5_wand", "D_wand_offrost", "D_wand_thewandofdarkness", "D_wand_thewandofthedivine", "D_wand_ofvenom",
			"D_wand_ofstorm", "D_wand_ofmycelium", "D_bow_dragon", "D_bow_ofstorm", "D_bow_ofsatan", "D_trident_ofthedivine", "D_trident_ofblood", "G7_bow"]
		var k := 0
		while live(g):
			var id: String = ids[k % ids.size()]
			k += 1
			if not Items.exists(id): continue
			var weapon := Items.make(id)
			_text.text = weapon.item_name
			for shot in 5:
				if not live(g): return
				var target := dummies[(k + shot) % dummies.size()]
				_cast_pose(target.global_position)
				var from := character.global_position + Vector3.UP * 1.2
				arrows.spawn(from, (target.global_position + Vector3.UP * 1.2 - from).normalized(), 0, weapon)
				await wait(0.32)
			await wait(0.4))
	add_mode("MAGIC GEAR", "Special gear (Divine, Legendary, grade 7+) carries its magic: wand tips, burning bows and tridents, robes and cloaks wrapping you in their element.", func(_stage: Node3D, g: int) -> void:
		var sets := [["wizard", "D_wand_offrost", "D_robe_ofsatan"], ["archer", "D_bow_dragon", "D_cloak_ofcindrella"],
			["merrow", "D_trident_ofthedivine", "D_cloak_offrost"], ["wizard", "D_wand_thewandofdarkness", "D_robe_ofrequiem"],
			["archer", "D_bow_ofstorm", "D_cloak_ofeclipse"], ["wizard", "D_wand_ofmycelium", "D_robe_ofmycelium"],
			["merrow", "D_trident_ofsatan", "D_cloak_goldslinger"], ["wizard", "G7_wand", "D_robe_ofthedivine"]]
		var k := 0
		while live(g):
			var entry: Array = sets[k % sets.size()]
			k += 1
			_swap_class(str(entry[0]))
			var weapon: Item = Items.make(str(entry[1])) if Items.exists(str(entry[1])) else null
			var armor: Item = Items.make(str(entry[2])) if Items.exists(str(entry[2])) else null
			if character.has_method("set_equipment"): character.set_equipment(weapon, armor)
			_text.text = "%s  +  %s" % [weapon.item_name if weapon else "-", armor.item_name if armor else "-"]
			await wait(5.0))
	add_mode("BUFFS AND DEBUFFS", "Status effects on a character (Status FX): an aura round the body and the strongest one tinting it.", func(stage: Node3D, g: int) -> void:
		var effects := StatusEffects.new()
		var auras := StatusAuras.new()
		auras.effects = effects
		auras.body = character
		character.add_child(auras)
		stage.tree_exiting.connect(auras.queue_free)
		var list := [["regeneration", 1, "Regeneration"], ["defense", 10, "Defence up"], ["attack", 10, "Attack up"],
			["speed", 5, "Speed up"], ["speed", -5, "Slowed"], ["static", 1, "Static (frozen)"], ["quiet", 1, "Quiet (silenced)"],
			["armour_broken", 1, "Armour broken"], ["dexterity", -5, "Weakened"], ["invincible", 1, "Invincible"],
			["mana_regeneration", 2, "Mana regeneration"], ["drunk", 1, "Drunk"]]
		var k := 0
		while live(g):
			var entry: Array = list[k % list.size()]
			k += 1
			effects.clear()
			effects.add(str(entry[0]), 2.6, entry[1])
			_text.text = str(entry[2])
			await wait(3.0))
	add_mode("THROWN BOMBS", "Some Doom and Bluelay enemies now throw bombs: a warning circle charges where it will land, then it explodes and hurts everyone inside.", func(stage: Node3D, g: int) -> void:
		var bullets := EnemyBullets.new()
		stage.add_child(bullets)
		var bombs := [["furnace_maw", "Furnace Maw: magma bomb"], ["basalt_bulwark", "Basalt Bulwark: lava boulder"], ["azure_medusa", "Azure Medusa: tidal orb"]]
		var k := 0
		while live(g):
			var entry: Array = bombs[k % bombs.size()]
			var def := Enemies.get_def(str(entry[0]))
			_text.text = str(entry[1])
			var attack: Dictionary = def.attacks[-1].duplicate()
			var from := dummies[k % dummies.size()].global_position + Vector3.UP * 1.6
			var aim := character.global_position + Vector3(randf_range(-2, 2), 0, randf_range(-2, 2))
			attack.lob_distance = Vector2(aim.x - from.x, aim.z - from.z).length()
			var dir := Vector3(aim.x - from.x, 0, aim.z - from.z).normalized()
			bullets.fire(from, dir, attack, null, 1.2)
			k += 1
			await wait(1.4))
	add_mode("EVERY SHIELD", "Each spell raises its own shield. Cycles through all of them; the name shows which.", func(stage: Node3D, g: int) -> void:
		var shields := [["G3_spell", "Energy bubble (G-tier)"], ["D_spell_ofstorm", "Storm"], ["D_spell_offrost", "Crystal: frost"],
			["D_spell_ofprism", "Crystal: prism"], ["D_spell_ofthedivine", "Holy runes"], ["D_spell_oftheblue", "Void"],
			["D_spell_ofeclipse", "Void: eclipse"], ["D_spell_ofsaltmourn", "Tide"], ["D_spell_offallenwood", "Nature"],
			["D_spell_ofcindrella", "Nature: blossom"], ["D_spell_ofvenom", "Venom"], ["D_spell_ofdragonfire", "Inferno"],
			["D_spell_ofsatan", "Inferno: hellfire"], ["D_spell_ofspirit", "Spectral"], ["D_spell_ofgoldslinger", "Metal: gold"],
			["D_spell_ofsilver", "Metal: silver"], ["D_spell_ofblood", "Plasma"], ["D_spell_ofiron", "Hex armour"]]
		var k := 0
		while live(g):
			var entry: Array = shields[k % shields.size()]
			k += 1
			if not Items.exists(str(entry[0])): continue
			_text.text = "%s  (%s)" % [str(entry[1]), Items.make(str(entry[0])).item_name]
			var shield := MagicShield.new()
			shield.set_spell(Items.make(str(entry[0])))
			character.add_child(shield)
			stage.tree_exiting.connect(shield.queue_free)
			shield.active = true
			for b in 6:
				if not live(g): break
				await wait(0.45)
				if not live(g): return
				_bolt_at(stage, dummies[(k + b) % dummies.size()], shield)
			shield.active = false
			await wait(0.6)
			shield.queue_free())
	add_mode("PORTALS", "Every dungeon portal now swirls with dark magic in its own colour: holes and gates alike.", func(stage: Node3D, g: int) -> void:
		var ids := ["goblins_cave", "cinder_depths", "azure_grotto", "sunken_court", "theory_of_everything", "drowned_spire"]
		var k := 0
		while live(g):
			var id: String = ids[k % ids.size()]
			k += 1
			if Dungeons.definition(id).is_empty(): continue
			_text.text = str(Dungeons.definition(id).name)
			var portal := DungeonPortal.new({id = "gallery_%d" % k, dungeon = id, pos = character.global_position + Vector3(0, 0, -3.5)})
			stage.add_child(portal)
			await wait(4.0)
			if not live(g) or not is_instance_valid(portal): return
			portal.despawn()
			await wait(1.4))
	add_mode("TOWN MAGIC", "Every town now has its magic: a glowing orb over the square, wisps drifting through the streets and fireflies. Its colour comes from the biome.", func(stage: Node3D, g: int) -> void:
		var towns := [[Biomes.WOODS, false, "Woods: warm gold"], [Biomes.FOSEN, false, "Fosen: icy blue"], [Biomes.DESERT, false, "Desert: amber"],
			[Biomes.BLUELAY, false, "Bluelay: blue"], [Biomes.DEEP_DARK, true, "Deep Dark hamlet: haunted green"]]
		var k := 0
		while live(g):
			var entry: Array = towns[k % towns.size()]
			k += 1
			var v := VillageFeature.new()
			v.biome_id = entry[0]
			v.haunted = entry[1]
			v.village_seed = k * 7919
			v.radius = 14.0
			v.center = Vector2i(0, 0)
			_text.text = str(entry[2])
			var magic := TownMagic.new()
			magic.village = v
			stage.add_child(magic)
			await wait(4.0)
			if is_instance_valid(magic): magic.queue_free())
	add_mode("SPELL RINGS", "Double-tap sends a refracting wave with arcs in the equipped seal’s colours.", func(stage: Node3D, g: int) -> void:
		var ids := ["G5_spell", "D_spell_ofblood", "D_spell_ofiron", "D_spell_ofthedivine", "D_spell_oftheblue"]
		var k := 0
		while live(g):
			var spell := Items.make(ids[k % ids.size()])
			k += 1
			_cast_pose(character.global_position + Vector3.FORWARD)
			for i in spell.ring.get("pulses", 1):
				var ring := MagicRing.cast(stage, character.global_position, spell, i * 0.18)
				ring.visual_only = true
			await wait(2.2))
	add_mode("PLASMA BEAM", "Move the mouse to steer. A beam of magic fire out of the hand, swing arcs winding round it, embers, and space bending at the hand (a swirling lens and shockwaves). Arc Spindle: 9 m reach, 3 MP per tick.", func(stage: Node3D, g: int) -> void:
		var beam := MagicBeam.new()
		stage.add_child(beam)
		beam.configure(Color(0.12, 0.65, 1.0), 0.65)
		var timer := 0.0
		while live(g):
			var origin := character.global_position + Vector3.UP * 1.2
			var mouse := get_viewport().get_mouse_position()
			var ray_origin := _camera.project_ray_origin(mouse)
			var ray_dir := _camera.project_ray_normal(mouse)
			var intersection: Variant = Plane(Vector3.UP, 0.0).intersects_ray(ray_origin, ray_dir)
			var aim: Vector3 = intersection if intersection != null else character.global_position + Vector3.FORWARD * 9.0
			var direction := aim - character.global_position
			direction.y = 0.0
			if direction.length_squared() < 0.01: direction = Vector3.FORWARD
			direction = direction.normalized()
			var distance := 9.0
			var target: Node3D = null
			for dummy in dummies:
				var relative := dummy.global_position - character.global_position
				var along := relative.dot(direction)
				if along > 0.0 and along <= distance + 0.001 and (relative - direction * along).length() < 0.6:
					distance = along
					target = dummy
			beam.set_endpoints(origin, origin + direction * distance)
			character.rotation.y = atan2(-direction.x, -direction.z)
			timer -= get_process_delta_time()
			if timer <= 0.0:
				timer = 0.2
				if target != null:
					_hit_dummy(target)
					SpellFX.flash(stage, target.global_position + Vector3.UP * 1.2, Color(0.4, 0.85, 1.0), 0.4)
			await get_tree().process_frame)
	add_mode("HEALING MAGIC", "Double-tap a healing seal: +50 HP at once for you and allies within 6 m, then 4 s of regeneration. A rune circle, a blooming lotus of light, spirals climbing.", func(stage: Node3D, g: int) -> void:
		var tints := [Color(0.35, 1.0, 0.62), Color(1.0, 0.85, 0.4), Color(0.6, 0.85, 1.0), Color(1.0, 0.55, 0.85)]
		var k := 0
		while live(g):
			MagicEffects.heal(stage, character.global_position, tints[k % tints.size()])
			k += 1
			await wait(2.8))
	add_mode("SUMMONING MAGIC", "Double-tap a spirit seal: a ghost-fire spirit circles you for 10 s and strikes nearby enemies. Unquiet, Hymn of Silence and Last Crossing each have their own.", func(stage: Node3D, g: int) -> void:
		var ids := ["D_spell_ofspirit", "D_spell_ofrequiem", "D_spell_oftheafterlife"]
		var k := 0
		while live(g):
			SpellWisp.spawn(stage, character, Items.make(ids[k % ids.size()]), false)
			k += 1
			await wait(3.6))
	add_mode("WYRMCALL", "Legendary (Blue Dragon): double-tap to call a translucent spirit dragon for 10 s; it circles you and breathes on the nearest enemy.", func(stage: Node3D, g: int) -> void:
		while live(g):
			var spell := Items.make("L_spell_wyrmcall")
			SpellDragon.spawn(stage, character, spell, false)
			var dragon: Node = null
			for child in stage.get_children():
				if child is SpellDragon: dragon = child
			for k in 8:
				await wait(1.3)
				if not live(g): return
				if is_instance_valid(dragon) and dragon is SpellDragon:
					(dragon as SpellDragon).breath_fx(dummies[k % dummies.size()].global_position + Vector3.UP * 1.2)
					_hit_dummy(dummies[k % dummies.size()])
			await wait(1.6))
	add_mode("SANCTUARY", "Legendary (Morgrave): double-tap to raise a dome of golden runes for 8 s. Allies inside gain +20 defence.", func(stage: Node3D, g: int) -> void:
		while live(g):
			SpellSanctuary.raise(stage, character.global_position)
			await wait(9.0))
	add_mode("BOSS RIPPLES", "Boss ripples bend the arena as they travel.", func(stage: Node3D, g: int) -> void:
		var colors := [Color(0.3, 0.6, 1.0), Color(1.0, 0.25, 0.15), Color(0.7, 0.3, 1.0), Color(1.0, 0.8, 0.3)]
		var k := 0
		while live(g):
			var at := dummies[k % dummies.size()].global_position
			EnemyRipple.spawn(stage, at, {radius = 11.0, speed = 6.0, damage_min = 1, damage_max = 2}, colors[k % colors.size()], [], [], false)
			k += 1
			await wait(1.6))

	add_mode("RIPTIDE", "The Saltmourn seal sends a quarter-circle wave toward the target.", func(stage: Node3D, g: int) -> void:
		var index := 0
		while live(g):
			var dir := character.global_position.direction_to(dummies[index].global_position)
			_cast_pose(dummies[index].global_position)
			var ids := ["D_spell_ofsaltmourn", "D_spell_offrost", "D_spell_ofthebarrow"]
			var wave := MagicRing.cast(stage, character.global_position, Items.make(ids[index % ids.size()]), 0.0, 1.0, dir)
			wave.visual_only = true
			index = (index + 1) % dummies.size()
			await wait(2.0))


func _ward_mode(stage: Node3D, g: int, spell_id: String) -> void:
	var shield := MagicShield.new()
	shield.set_spell(Items.make(spell_id))
	character.add_child(shield)
	stage.tree_exiting.connect(shield.queue_free)
	while live(g):
		shield.active = true
		await wait(0.6)
		for k in 12:
			if not live(g): return
			_bolt_at(stage, dummies[(k * 5) % dummies.size()], shield)
			await wait(0.22)
		await wait(1.0)
		shield.active = false
		await wait(1.3)


## An enemy shot from a dummy that splashes on the shield.
func _bolt_at(stage: Node3D, from_dummy: Node3D, shield: MagicShield) -> void:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/hazard_spark.gdshader")
	m.set_shader_parameter("tint", Color(1.0, 0.35, 0.3))
	m.set_shader_parameter("hot", 3.0)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 0.5
	var bolt := MeshInstance3D.new()
	bolt.mesh = quad
	bolt.material_override = m
	stage.add_child(bolt)
	var from := from_dummy.global_position + Vector3.UP * 1.3
	var to := character.global_position + Vector3.UP * 0.95
	var dir := (to - from).normalized()
	var stop := to - dir * MagicShield.RADIUS
	var t := 0.0
	var flight := from.distance_to(stop) / 18.0
	while t < flight and is_instance_valid(bolt):
		t += get_process_delta_time()
		bolt.global_position = from.lerp(stop, clampf(t / flight, 0.0, 1.0))
		await get_tree().process_frame
	if is_instance_valid(bolt): bolt.queue_free()
	if is_instance_valid(shield) and shield.active: shield.impact(dir)


# --- The stage --------------------------------------------------------------------------

func _show(index: int) -> void:
	_generation += 1
	_index = wrapi(index, 0, _modes.size())
	if is_instance_valid(_stage):
		remove_child(_stage)
		_stage.queue_free()
	_stage = Node3D.new()
	_stage.name = "Stage"
	add_child(_stage)
	var mode := _modes[_index]
	_title.text = "%d/%d  %s" % [_index + 1, _modes.size(), mode.title]
	_text.text = str(mode.meaning)
	(mode.run as Callable).call(_stage, _generation)


func _swap_class(id: String) -> void:
	if id == class_id and is_instance_valid(character): return
	class_id = id
	var at := character.transform
	character.queue_free()
	character = PlayerClasses.make_model(class_id)
	character.transform = at
	add_child(character)


func _cast_pose(at: Vector3) -> void:
	var to := at - character.global_position
	character.rotation.y = atan2(-to.x, -to.z)
	if character.has_method("play_shot"): character.play_shot()


func _hit_dummy(d: Node3D) -> void:
	var tween := d.create_tween()
	tween.tween_property(d, "scale", Vector3(1.15, 0.85, 1.15), 0.06)
	tween.tween_property(d, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func _build_world() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.1, 0.13, 0.24)
	sky_mat.sky_horizon_color = Color(0.36, 0.38, 0.46)
	sky_mat.ground_horizon_color = Color(0.25, 0.25, 0.28)
	sky_mat.ground_bottom_color = Color(0.12, 0.12, 0.14)
	sky.sky_material = sky_mat
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.05
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.3
	env.fog_enabled = true
	env.fog_density = 0.004
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	_gallery_environment = world_env
	add_child(world_env)
	var sun := DirectionalLight3D.new()
	_gallery_sun = sun
	sun.rotation = Vector3(-0.95, 0.6, 0.0)
	sun.light_energy = 0.7
	sun.shadow_enabled = true
	add_child(sun)
	# A round flagstone arena with a darker ring, and grass beyond.
	var grass := MeshInstance3D.new()
	var big := PlaneMesh.new()
	big.size = Vector2(300, 300)
	grass.mesh = big
	grass.material_override = _mat(Color(0.18, 0.26, 0.14))
	grass.position.y = -0.03
	add_child(grass)
	var floor_mesh := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = ARENA
	disc.bottom_radius = ARENA
	disc.height = 0.06
	disc.radial_segments = 64
	floor_mesh.mesh = disc
	floor_mesh.material_override = _mat(Color(0.42, 0.4, 0.38))
	add_child(floor_mesh)
	var rim := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = ARENA - 0.4
	torus.outer_radius = ARENA + 0.3
	rim.mesh = torus
	rim.material_override = _mat(Color(0.28, 0.26, 0.25))
	rim.scale.y = 0.4
	add_child(rim)
	character = PlayerClasses.make_model(class_id)
	add_child(character)
	for k in 6:
		var dummy := _dummy()
		dummy.position = Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 6.0 + 0.4) * 9.0
		dummies.append(dummy)
	_camera = Camera3D.new()
	_camera.fov = 55.0
	add_child(_camera)
	var ui := CanvasLayer.new()
	add_child(ui)
	var box := VBoxContainer.new()
	box.position = Vector2(24, 18)
	ui.add_child(box)
	_title = _label(34)
	box.add_child(_title)
	_text = _label(22)
	box.add_child(_text)
	var keys := _label(16)
	keys.text = "Left/Right or A/D: next   1-9: jump   C: class   Wheel: zoom   Right drag: turn"
	keys.modulate = Color(1, 1, 1, 0.7)
	box.add_child(keys)


func _dummy() -> Node3D:
	var d := Node3D.new()
	var post := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.08
	cyl.bottom_radius = 0.1
	cyl.height = 1.9
	post.mesh = cyl
	post.position.y = 0.95
	post.material_override = _mat(Color(0.45, 0.32, 0.2))
	d.add_child(post)
	var body := MeshInstance3D.new()
	var sack := CapsuleMesh.new()
	sack.radius = 0.38
	sack.height = 1.1
	body.mesh = sack
	body.position.y = 1.25
	body.material_override = _mat(Color(0.75, 0.66, 0.45))
	d.add_child(body)
	add_child(d)
	return d


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.9
	return m


func _label(font_size: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_constant_override("outline_size", font_size / 4)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	return l


func _unhandled_input(event: InputEvent) -> void:
	if _reviewing: return
	if event is InputEventKey and event.pressed and not event.echo:
		var key := (event as InputEventKey).keycode
		if key in [KEY_RIGHT, KEY_D]: _show(_index + 1)
		elif key in [KEY_LEFT, KEY_A]: _show(_index - 1)
		elif key >= KEY_1 and key <= KEY_9: _show(key - KEY_1)
		elif key == KEY_C:
			var classes := ["wizard", "archer", "priest", "alchemist", "merrow"]
			_swap_class(classes[(classes.find(class_id) + 1) % classes.size()])
			_show(_index)
		elif key == KEY_ESCAPE: get_tree().quit()
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP: _distance = maxf(5.0, _distance * 0.9)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN: _distance = minf(60.0, _distance * 1.1)
	elif event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		_yaw -= event.relative.x * 0.005
		_pitch = clampf(_pitch - event.relative.y * 0.005, -1.45, -0.1)


func _process(delta: float) -> void:
	if character.has_method("animate"): character.animate(0.0, delta)
	var focus := Vector3(0, 1.0, 0)
	_camera.global_position = focus + Vector3(sin(_yaw) * cos(_pitch), -sin(_pitch), cos(_yaw) * cos(_pitch)) * _distance
	_camera.look_at(focus)


# --- The finishing pass ---------------------------------------------------------------

func _battle_modes() -> void:
	add_mode("STORM CHAINS", "Double-tap Space: Parchment Moon 1 target, Folded Sky 2, Storm 3, Stormeye and Eye of the Filament 4. Each hop chooses the nearest visible unhit enemy within 6 m.", func(stage: Node3D, g: int) -> void:
		var ids := ["G3_spell", "G4_spell", "D_spell_ofstorm", "D_spell_ofthestormeye"]
		var k := 0
		while live(g):
			var spell := Items.make(ids[k % ids.size()])
			var count := int(SpellActions.CHAINS[spell.id])
			_text.text = "%s: %d targets, %d base damage each, %d MP" % [ids[k % ids.size()], count, spell.ring.damage, spell.ring.cost]
			var points: Array = [character.global_position + Vector3.UP * 1.2]
			for i in count: points.append(dummies[i].global_position + Vector3.UP * 1.0)
			SpellChain.draw(stage, points, spell.shield_arcs)
			k += 1
			await wait(1.3))
	add_mode("BOSS DARK WARNINGS", "Original rune warning and charge timing, with a quiet Dark Magic ink bed beneath. It disappears when the attack fires.", func(stage: Node3D, g: int) -> void:
		while live(g):
			var warning := HazardLook.circle(3.0, Color("b975ff"))
			stage.add_child(warning)
			warning.position = Vector3(0, 0.06, -4.5)
			BattleFX.warning(warning, 3.0, Color("b975ff"), "dark")
			var t := 0.0
			while t < 1.8 and live(g):
				warning.warn(t / 1.8)
				t += get_process_delta_time()
				await get_tree().process_frame
			if not live(g): return
			warning.queue_free()
			HazardLook.blast(stage, Vector3(0, 0.06, -4.5), 3.0, Color("b975ff"))
			await wait(1.2))
	add_mode("BOSS PLASMA LANES", "The lane warnings fire the same magic-fire beam as the spells, in the boss's colour, bending space where it starts.", func(stage: Node3D, g: int) -> void:
		while live(g):
			var lane := HazardLook.lane(1.8, 15.0, Color("7eabff"))
			stage.add_child(lane)
			lane.position = Vector3(0, 0.06, -3.0)
			lane.rotation.y = PI * 0.5
			var t := 0.0
			while t < 1.2 and live(g):
				lane.warn(t / 1.2)
				t += get_process_delta_time()
				await get_tree().process_frame
			if not live(g): return
			lane.fire(2.0)
			await wait(2.0)
			if not live(g): return
			lane.queue_free()
			await wait(0.5))
	add_mode("BOSS EXPLOSIONS", "Explosion pack blasts fire with the original danger circles. Used on fire bosses and Amber Colossus slams.", func(stage: Node3D, g: int) -> void:
		while live(g):
			var warning := HazardLook.circle(2.8, Color("ff964c"))
			stage.add_child(warning)
			warning.position = Vector3(0, 0.06, -4.0)
			var t := 0.0
			while t < 1.1 and live(g):
				warning.warn(t / 1.1)
				t += get_process_delta_time()
				await get_tree().process_frame
			if not live(g): return
			warning.queue_free()
			BattleFX.erupt(stage, Vector3(0, 0.1, -4.0), 2.8, Color("ff964c"), "explosion")
			await wait(2.0))
	add_mode("RETRO PRISM MAGIC", "Retro Digital: stepped cyan scanlines for Rimeheart Prism; pixel cores on Prism and Goldslinger gear. No full-screen glitch filter.", func(stage: Node3D, g: int) -> void:
		var core := BattleFX.digital_core(stage, Color("78e1ff"), 0.65)
		if core: core.position = Vector3(-3.5, 1.2, -3.0)
		while live(g):
			var warning := HazardLook.circle(2.8, Color("78e1ff"))
			stage.add_child(warning)
			warning.position = Vector3(2.5, 0.06, -3.5)
			BattleFX.warning(warning, 2.8, Color("78e1ff"), "digital")
			var t := 0.0
			while t < 1.5 and live(g):
				warning.warn(t / 1.5)
				t += get_process_delta_time()
				await get_tree().process_frame
			if not live(g): return
			warning.queue_free()
			BattleFX.erupt(stage, Vector3(2.5, 0, -3.5), 2.8, Color("78e1ff"), "digital")
			await wait(1.2))
	add_mode("SHIELDED PRISM RUSH", "Rimeheart's new final-phase move: 1 s windup, 5 s spinning blue-ball rush, then 3 s exposed at defence 4. Preview movement only; the boss uses swept contact damage and knockback.", _rush_preview)
	add_mode("DAY NIGHT AND TORCHES", "Real Atmosphere and street torches: a 30-minute day in combat. This preview advances through noon, dusk, stars and dawn in 24 seconds.", _day_preview)
	add_mode("VOXEL TORCH BRAZIERS", "Carved timber, forged collars, iron fire baskets and a rune-cut stone variant. Actual voxel assets, with our existing FireFX flames.", func(stage: Node3D, _g: int) -> void:
		var saved := _distance
		_distance = 10.0
		stage.tree_exiting.connect(func() -> void: _distance = saved)
		for i in 2:
			var torch := TorchPost.new()
			torch.palette = "fire" if i == 0 else "frost"
			stage.add_child(torch)
			torch.position = Vector3(-2.2 + i * 4.4, 0, -2.0))
	add_mode("DARK WARP RING", "Battle FX dark cast feeding the existing refracting ring. Keeps the ring's wave, collision and colours.", func(stage: Node3D, g: int) -> void:
		while live(g):
			var ring := MagicRing.cast(stage, character.global_position, Items.make("D_spell_oftheblue"))
			ring.visual_only = true
			await wait(2.5))


func _rush_preview(stage: Node3D, g: int) -> void:
	var saved_distance := _distance
	_distance = 21.0
	stage.tree_exiting.connect(func() -> void: _distance = saved_distance)
	var enemy := CreatureModel.new("rimeheart_prism")
	enemy.scale = Vector3.ONE * 0.72
	stage.add_child(enemy)
	enemy.position = Vector3(0, 0, -5.0)
	while live(g):
		await wait(1.0)
		if not live(g): return
		var rolling := Node3D.new()
		stage.add_child(rolling)
		rolling.position = enemy.position
		BossRushWard.make(rolling, 2.5)
		enemy.hide()
		var t := 0.0
		while t < 5.0 and live(g):
			t += get_process_delta_time()
			rolling.position = Vector3(sin(t * 3.5) * 7.0, 0, -4.0 + sin(t * 7.0) * 3.0)
			enemy.position = rolling.position
			enemy.rotation.y += get_process_delta_time() * 14.0
			enemy.animate(1.0, get_process_delta_time())
			await get_tree().process_frame
		if not live(g): return
		rolling.queue_free()
		enemy.show()
		enemy.boss_pose("stun", 3.0)
		await wait(3.0)


func _day_preview(stage: Node3D, g: int) -> void:
	var saved_env := _gallery_environment.environment
	var saved_pitch := _pitch
	var saved_distance := _distance
	var saved_forced := DayNight.forced
	_gallery_environment.environment = null
	_gallery_sun.hide()
	_pitch = -0.18
	_distance = 15.0
	var atmosphere := Atmosphere.new()
	stage.add_child(atmosphere)
	atmosphere.day_cycle = true
	atmosphere.snap_to(Biomes.get_biome(Biomes.HALL))
	stage.tree_exiting.connect(func() -> void:
		_gallery_environment.environment = saved_env
		_gallery_sun.show()
		_pitch = saved_pitch
		_distance = saved_distance
		DayNight.forced = saved_forced)
	var palettes := ["fire", "holy", "frost", "ghost"]
	for i in palettes.size():
		var torch := TorchPost.new()
		torch.palette = palettes[i]
		stage.add_child(torch)
		torch.position = Vector3(-6.0 + i * 4.0, 0, -4.0)
	var clock := 0.5
	while live(g):
		DayNight.forced = fposmod(clock, 1.0)
		atmosphere.blend_to(Biomes.get_biome(Biomes.HALL), 0.25)
		clock += 0.25 / 24.0
		await wait(0.25)
