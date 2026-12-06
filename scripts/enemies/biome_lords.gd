class_name BiomeLords
## The biome lords (docs/ENDGAME.md section 5): one big boss per biome per
## realm, in its ring (a flat den patterned in its colours, RealmFeature
## lord_den; it always stands in the middle), no fortress. The five stronghold
## biomes' lords drop that fortress's key (the only way to open it); the five
## outer biomes' lords will open the outer dungeons. Each den's pack never
## respawns, so a lord comes back only when the realm closes and starts over.
## The fight is scripts/enemies/bosses/biome_lord.gd, shaped by `style` below.

## id: {name, biome, model, scale, height, hp, defense, key, shots [model, color], minion, style}
const LORDS := {
	# The stronghold biomes: grown, crowned versions of their strongest creatures.
	azuryth = {name = "Azuryth", biome = Biomes.BLUELAY, model = "azure_medusa", scale = 2.2, height = 2.2, hp = 30000,
		defense = 16, key = "key_azure_crucible", shots = ["azure_medusa/projectile", "5ab0ff", "rune_bolt", "8ad8ff"],
		minion = "prism_ray", style = "coils"},
	hrimgard = {name = "Hrimgard", biome = Biomes.FOSEN, model = "icebound_colossus", scale = 1.9, height = 3.2, hp = 34000,
		defense = 22, key = "key_crown_of_the_rime", shots = ["icebound_colossus/projectile", "9ad8ff", "ice_prism", "d8f4ff"],
		minion = "rime_skitter", style = "quake"},
	morthax = {name = "Morthax", biome = Biomes.DOOM, model = "furnace_maw", scale = 2.0, height = 2.6, hp = 32000,
		defense = 20, key = "key_cinder_bastion", shots = ["furnace_maw/projectile", "ff7a2a", "wicker_spark", "ffb04a"],
		minion = "ember_mite", style = "quake"},
	sekhara = {name = "Sekhara", biome = Biomes.DESERT, model = "dune_monolith", scale = 2.0, height = 3.0, hp = 30000,
		defense = 20, key = "key_court_of_the_sun", shots = ["dune_monolith/projectile", "ffd060", "sun_disc", "ffe9a8"],
		minion = "sand_scorpion", style = "rays"},
	noctra = {name = "Noctra", biome = Biomes.DEEP_DARK, model = "umbral_reaper", scale = 2.0, height = 2.6, hp = 32000,
		defense = 18, key = "key_hollow_throne", shots = ["umbral_reaper/projectile", "c070ff", "violet_candle", "ff6ad8"],
		minion = "gloam_bat", style = "coils"},
	# The outer biomes (their own art).
	howlmother = {name = "Howlmother", biome = Biomes.MOONMOOR, model = "howlmother", scale = 1.0, height = 6.0, hp = 34000,
		defense = 18, key = "", shots = ["boss_projectiles/moon_shard", "c8e0ff", "boss_projectiles/howl_wave", "a8c8ff"],
		minion = "moor_wolf", style = "pounce"},
	wickerfell = {name = "Wickerfell", biome = Biomes.EMBERLEAF, model = "wickerfell", scale = 1.0, height = 7.0, hp = 34000,
		defense = 20, key = "", shots = ["boss_projectiles/scythe_arc", "ffb04a", "boss_projectiles/pumpkin_bomb", "ff8a2a"],
		minion = "leafling", style = "rays"},
	kaldrith = {name = "Kaldrith", biome = Biomes.SHATTERPEAKS, model = "kaldrith", scale = 1.0, height = 8.0, hp = 38000,
		defense = 24, key = "", shots = ["boss_projectiles/crown_shard", "c070ff", "boss_projectiles/crystal_shard", "8ad8ff"],
		minion = "shard_golem", style = "quake"},
	asharu = {name = "Asharu", biome = Biomes.GOLDSTEPPE, model = "asharu", scale = 1.0, height = 7.0, hp = 34000,
		defense = 18, key = "", shots = ["boss_projectiles/lion_fang", "ffd060", "boss_projectiles/sun_disc", "ffe9a8"],
		minion = "hyena_raider", style = "pounce"},
	aldamar = {name = "Aldamar", biome = Biomes.PALE_RUINS, model = "aldamar", scale = 1.0, height = 8.0, hp = 38000,
		defense = 24, key = "", shots = ["boss_projectiles/marble_shard", "ffffff", "boss_projectiles/violet_candle", "b070ff"],
		minion = "pale_cultist", style = "coils"},
}


## The den feature each lord biome gets (Biomes adds it to its features).
static func den_feature(biome_id: int) -> Dictionary:
	for id: String in LORDS:
		if int(LORDS[id].biome) == biome_id:
			return {type = "lord_den", required = 1, packs = [{pack = id + "_den", chance = 1.0}]}
	return {}


static func build(defs: Dictionary) -> void:
	for id: String in LORDS:
		var spec: Dictionary = LORDS[id]
		var b := RealmBosses._boss(id, spec.name, spec.model, "", "biome_lord")
		b.wake_on = "near"
		b.aggro_radius = 22.0
		b.hp = spec.hp
		b.defense = spec.defense
		b.xp = int(b.hp / 8)
		b.model_scale = spec.scale
		b.body_height = spec.height
		b.hit_radius = clampf(spec.height * 0.28, 0.9, 2.2)
		b.intro_time = 6.0
		b.bar_radius = 44.0
		b.abandon_radius = 40.0
		b.behavior = "chase"
		b.move_speed = 2.6
		b.burst_color = Color(spec.shots[1])
		b.phases.assign([{until = 0.66, defense = b.defense}, {until = 0.33, defense = b.defense - 4},
			{until = 0.0, defense = b.defense - 8}])
		if spec.model in ["howlmother", "wickerfell", "kaldrith", "asharu", "aldamar"]:
			var variants: Array = {howlmother = ["eclipse", "blood_moon"], wickerfell = ["kindled", "ashen"],
				kaldrith = ["fractured", "shattered"], asharu = ["blazing", "eclipsed"], aldamar = ["awakened", "shattered"]}[spec.model]
			b.phases[1].variant = variants[0]
			b.phases[2].variant = variants[1]
		var loot: Array = [{item = "elixir_hp", chance = 1.0}, {item = "elixir_mp", chance = 1.0},
			{pool = {tier = 5}, chance = 0.35}, {pool = {tier = 6}, chance = 0.25, personal = true}, {item = "backpack", chance = 0.04}]
		if str(spec.key) != "":
			# Everyone who fought it well gets the fortress's key.
			loot.append({item = spec.key, chance = 1.0, personal = true})
		b.loot.assign(loot)
		b.loot_threshold = 0.04
		defs[id] = b
		Enemies.pack_overrides[id + "_den"] = {members = [{enemy = str(spec.minion), min = 2, max = 3}],
			leader = {enemy = id, min_members = 0}, respawn_time = -1.0, activate_radius = 40.0}
