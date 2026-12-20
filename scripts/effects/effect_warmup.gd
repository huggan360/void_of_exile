class_name EffectWarmup
extends RefCounted
## Every combat and magic effect, spawned once in PipelineWarmup's hidden
## viewport while the arrival screen is up, so their shaders, particle process
## shaders and draw pipelines are compiled before the first fight instead of
## stalling a frame the first time each one shows (a new spell, a boss's shot,
## a Binbun burst). Each batch gets a Node3D stage at the viewport's origin,
## three metres in front of its camera; PipelineWarmup draws it a few frames,
## keeps its materials alive (generated shaders are freed with their last
## material) and frees it.
##
## Covered: fire (every palette), fireballs and explosions, space warps, every
## spell's cast, hit, ring, rings and shield, healing and summoning magic, the
## beam, every weapon's projectile, every enemy and boss bullet style (and
## thrown bombs with their warning circles), hazards, ripples, the sanctuary,
## special gear auras, status auras, level-up, damage numbers, and the Binbun
## effect scenes the game uses.

const SPOT := Vector3.ZERO
const ACROSS := Vector3.RIGHT

## The Binbun folders the game draws from (BattleFX, BinbunFX, SpellFX, MagicShield...).
const BINBUN_DIRS := ["BattleFX/effects/charge", "BattleFX/effects/shield", "DarkMagicFX/effects/area",
	"DarkMagicFX/effects/projectile", "DarkMagicFX/effects/vortex", "ElectricFX/effects/ball",
	"ElectricFX/effects/impact", "ElectricFX/effects/zap", "ElementalMagicFX/effects/projectile",
	"ExplosionFX/effects/ground", "RetroDigitalFX/effects/digi_core", "RetroDigitalFX/effects/scanner",
	"StatusFX/effects/status", "StylizedHitFX/effects/big_impact", "StylizedHitFX/effects/hit",
	"StylizedHitFX/effects/impact"]
## Bosses whose shots have their own look (EnemyBullets._boss_attack, BattleFX.theme).
const THEMED_BOSSES := ["blue_dragon", "rimeheart_prism", "vharok", "scarab_regent", "hollow_crown",
	"stormeye_tyrant", "void_empress", "magma_warden"]


## Batches: {run = Callable taking the stage (Node3D, in the tree), count =
## how many effects it spawns (the loading bar's units)}. ~1,000 in all.
static func batches() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	out.append({run = _fire, count = FireFX.PALETTES.size() * 3 + 10})
	out.append({run = _magic, count = 20 + MagicOrb.Element.size() * 2})
	out.append({run = _pickups, count = LootBag.TYPES.size() + 2})
	var spells: Array[Item] = []
	var weapons: Array[Item] = []
	var gear: Array[Item] = []
	for item: Item in Items.all():
		if item.kind == "Spell": spells.append(item)
		if not item.projectile.is_empty(): weapons.append(item)
		if GearFX.special(item): gear.append(item)
	for chunk in _chunks(spells, 4): out.append({run = _spells.bind(chunk), count = chunk.size() * 4})
	for chunk in _chunks(spells, 3): out.append({run = _shields.bind(chunk), count = chunk.size()})
	for chunk in _chunks(weapons, 12): out.append({run = _shots.bind(chunk), count = chunk.size()})
	for chunk in _chunks(_enemy_attacks(), 12): out.append({run = _bullets.bind(chunk), count = chunk.size()})
	for chunk in _chunks(gear, 3): out.append({run = _gear.bind(chunk), count = chunk.size()})
	if BinbunFX.shows():
		for chunk in _chunks(_binbun_scenes(), 8): out.append({run = _binbun.bind(chunk), count = chunk.size()})
	return out


static func _chunks(list: Array, size: int) -> Array:
	var out := []
	for i in range(0, list.size(), size): out.append(list.slice(i, i + size))
	return out


static func _fire(stage: Node3D) -> void:
	for palette: String in FireFX.PALETTES.keys():
		var fire := VoxelFire.new(1.0)
		fire.contact_burn = false
		fire.palette = palette
		stage.add_child(fire)
		var ball := FireFX.fireball(0.38, palette)
		stage.add_child(ball)
		FireFX.explode(stage, SPOT, 1.4, palette)
	FireFX.explode(stage, SPOT, 3.0)
	var burning := VoxelFire.new(1.0)
	burning.contact_burn = false
	burning.set_meta("burning_character", true)
	stage.add_child(burning)
	if SpaceWarp.shows():
		stage.add_child(SpaceWarp.lens(1.0))
		SpaceWarp.shockwave(stage, SPOT, 2.0)
		SpaceWarp.shockwave(stage, SPOT, 2.0, 0.45, true)
	HazardLook.blast(stage, SPOT, 2.0, Color.ORANGE_RED, true)
	for style in HazardLook.Style.values():
		var circle := HazardLook.circle(2.0, Color.RED, style)
		if circle: stage.add_child(circle)
	var lane := HazardLook.lane(1.5, 6.0, Color.RED)
	if lane: stage.add_child(lane)
	var burn := HazardLook.burning(2.0, Color.ORANGE, 2.0)
	if burn: stage.add_child(burn)
	EnemyRipple.spawn(stage, SPOT, {radius = 6.0, speed = 6.0, damage_min = 1, damage_max = 2}, Color(0.7, 0.3, 1.0), [], [], false)


## Chests (every type, open: their model, sparks and light), XP dots and the
## chips a broken object throws. A chest type's model is built the first time
## one is seen (~32,000 voxels set in script): during play that held a frame
## for ~100 ms when the first chest dropped.
static func _pickups(stage: Node3D) -> void:
	var expires := Time.get_ticks_msec() + 60000
	for i in LootBag.TYPES.size():
		var bag := LootBag.new({id = -1 - i, type = LootBag.TYPES[i], expires = expires, pos = SPOT, opened = true})
		stage.add_child(bag)
	var dot := MeshInstance3D.new()
	dot.mesh = XpOrbs.orb_mesh()
	dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stage.add_child(dot)
	var points := PackedVector3Array()
	var colors := PackedColorArray()
	for i in 12:
		points.append(SPOT + Vector3(i % 3, i / 3 % 2, i / 6) * 0.1)
		colors.append(Color(0.6, 0.45, 0.3))
	Debris.burst_points(stage, points, colors, 0.1, points.size(), SPOT, SPOT.y - 1.0)


static func _magic(stage: Node3D) -> void:
	var tint := Color(0.35, 1.0, 0.62)
	MagicEffects.heal(stage, SPOT, tint)
	MagicEffects.heal_area(stage, SPOT, tint)
	MagicEffects.summon(stage, SPOT)
	MagicEffects.beam(stage, SPOT - ACROSS, SPOT + ACROSS, tint)
	MagicEffects.sigil(stage, SPOT, tint)
	MagicEffects.rising(stage, SPOT, tint)
	MagicEffects.petals(stage, SPOT, tint)
	SpellFX.flash(stage, SPOT, tint, 1.0)
	SpellSanctuary.raise(stage, SPOT)
	var beam := MagicBeam.new()
	stage.add_child(beam)
	beam.configure(Color(0.12, 0.65, 1.0), 0.65)
	beam.set_endpoints(SPOT - ACROSS * 2.0, SPOT + ACROSS * 2.0)
	for element in MagicOrb.Element.values():
		stage.add_child(MagicOrb.make(Color(0.5, 0.8, 1.0), Color.WHITE, element, 0.3, true))
		MagicOrb.burst(stage, SPOT, Color(0.5, 0.8, 1.0), Color.WHITE, element, 0.3)
	MagicOrb.cast_flare(stage, SPOT, Vector3.FORWARD, Color(0.5, 0.8, 1.0), Color.WHITE, 0.22)
	LevelUpEffect.play(stage)
	FloatingText.spawn(stage, SPOT, "123", Color.WHITE)
	FloatingText.spawn(stage, SPOT, "456", Color.ORANGE, true)
	# Status auras round a character, every status at once.
	var body := PlayerClasses.make_model("wizard")
	stage.add_child(body)
	var effects := StatusEffects.new()
	for entry: Array in [["regeneration", 1], ["defense", 10], ["attack", 10], ["speed", 5], ["speed", -5], ["static", 1],
			["quiet", 1], ["armour_broken", 1], ["dexterity", -5], ["invincible", 1], ["mana_regeneration", 2], ["drunk", 1]]:
		effects.add(str(entry[0]), 3.0, entry[1])
	var auras := StatusAuras.new()
	auras.effects = effects
	auras.body = body
	body.add_child(auras)


static func _spells(stage: Node3D, spells: Array) -> void:
	for spell: Item in spells:
		SpellFX.cast(stage, SPOT, spell)
		SpellFX.hit(stage, SPOT, Vector3.FORWARD, spell)
		SpellFX.ring_burst(stage, Transform3D(Basis(), SPOT), 2.0, spell)
		for node in SpellFX.aura_rings(spell, 1.0): stage.add_child(node)
		for node in SpellFX.edge_motes(spell): stage.add_child(node)
		if spell.ring.has("range"):
			var ring := MagicRing.cast(stage, SPOT, spell)
			if ring: ring.visual_only = true


static func _shields(stage: Node3D, spells: Array) -> void:
	for spell: Item in spells:
		var holder := Node3D.new()
		stage.add_child(holder)
		var shield := MagicShield.new()
		shield.set_spell(spell)
		holder.add_child(shield)
		shield.active = true


static func _shots(stage: Node3D, weapons: Array) -> void:
	var arrows := Arrows.new()
	stage.add_child(arrows)
	for weapon: Item in weapons:
		arrows.spawn(SPOT - ACROSS, ACROSS, 0, weapon)


## Every distinct shot an enemy or boss fires: [attack, boss id or ""].
static func _enemy_attacks() -> Array:
	var seen := {}
	var out := []
	for id: String in Enemies.all_ids():
		var def := Enemies.get_def(id)
		if def == null: continue
		var lists: Array = [def.attacks]
		if def is BossDef:
			for phase: Dictionary in (def as BossDef).phases:
				for key in ["attacks", "attacks_shielded"]:
					if phase.get(key) is Array: lists.append(phase[key])
				if phase.get("after") is Dictionary and phase.after.get("attacks") is Array: lists.append(phase.after.attacks)
		var themed: bool = id in THEMED_BOSSES
		for list: Array in lists:
			for attack in list:
				if not attack is Dictionary: continue
				var a: Dictionary = attack
				var key := "%s|%s|%s|%s|%s|%s|%s|%s" % [a.get("style", ""), a.get("magic", false), a.get("pixel_projectile", false),
					a.get("voxel_model", ""), a.has("lob") or a.has("lob_distance"), a.get("authored_projectile", false),
					a.get("theme", ""), id if themed else ""]
				if seen.has(key): continue
				seen[key] = true
				out.append([a, id if themed else ""])
	return out


static func _bullets(stage: Node3D, attacks: Array) -> void:
	var bullets := EnemyBullets.new()
	stage.add_child(bullets)
	for entry: Array in attacks:
		var attack: Dictionary = (entry[0] as Dictionary).duplicate()
		if attack.has("lob") or attack.has("lob_distance"): attack.lob_distance = 3.0
		bullets.fire(SPOT - ACROSS, ACROSS, attack, null, NAN, [], 0, str(entry[1]))


## Special gear wraps its holder in its element (GearFX): each on a body of its class.
static func _gear(stage: Node3D, items: Array) -> void:
	for item: Item in items:
		var class_id: String = {"Bow": "archer", "Cloak": "archer", "Trident": "merrow"}.get(item.kind, "wizard")
		var model := PlayerClasses.make_model(class_id)
		stage.add_child(model)
		if not model.has_method("set_equipment"): continue
		var weapon: Item = item if item.kind in ["Bow", "Wand", "Trident", "Spell"] else null
		var armor: Item = null if weapon else item
		model.set_equipment(weapon, armor)


static func _binbun_scenes() -> Array:
	var out := ["BattleFX/effects/slash/vfx_fire_slash.tscn"]
	for dir: String in BINBUN_DIRS:
		for file in ResourceLoader.list_directory(BinbunFX.ROOT + dir):
			if file.ends_with(".tscn"): out.append(dir + "/" + file)
	return out


## BinbunFX.make keeps each scene loaded for the session, so later bursts
## neither load nor compile anything.
static func _binbun(stage: Node3D, paths: Array) -> void:
	for path: String in paths:
		var node := BinbunFX.make(path)
		if node == null: continue
		stage.add_child(node)
		for child in node.find_children("*", "GPUParticles3D", true, false):
			(child as GPUParticles3D).emitting = true
