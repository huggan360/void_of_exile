class_name OuterBiomeEnemies
## The five outer biomes' creatures (docs/WORLD.md): Moonmoor, Emberleaf, the
## Shatterpeaks, Goldsteppe and the Pale Ruins. Each biome has one "god" (the
## pack leader that drops stat potions, balanced like the other Surface gods by
## Enemies._balance_gods) and its followers. Packs are registered as
## Enemies.pack_overrides so the biomes' enemy_packs can name them.

## id: [name, hp, defense, behavior, height, speed, god, attacks]. An attack:
## [model, color, damage, pattern, count, spread, speed, range, cooldown, extra] (SurfaceDungeonEnemies._attack).
const CREATURES := {
	# --- Moonmoor ---------------------------------------------------------------------------
	moor_wolf = ["Moor Wolf", 700, 6, "dart", 1.3, 5.0, false, [["moon_shard", "c8e0ff", 44, "burst", 3, 0, 10.0, 9.0, 1.8, {interval = 0.12}]]],
	moon_wisp = ["Moon Wisp", 520, 2, "spirit", 1.0, 4.2, false, [["wisp_flame", "7ad8ff", 40, "ring", 6, 0, 5.0, 9.0, 2.6, {magic = true}]]],
	moon_hare = ["Moon Hare", 480, 4, "dart", 1.0, 6.0, false, [["moon_shard", "fff0b0", 38, "spread", 3, 14, 9.0, 9.0, 1.6, {}]]],
	menhir_golem = ["Menhir Golem", 1500, 20, "chase", 3.0, 1.8, false, [["rune_bolt", "6ad0ff", 60, "spread", 5, 12, 7.0, 11.0, 2.6, {size = 1.2}]]],
	heath_stalker = ["Heath Stalker", 2400, 12, "skirmish", 2.6, 3.0, true, [["moon_shard", "c8e0ff", 70, "aimed", 1, 0, 14.0, 16.0, 1.6, {size = 1.2}],
		["howl_wave", "a8c8ff", 66, "spread", 3, 16, 8.0, 12.0, 3.2, {pierce_players = true}]]],
	# --- Emberleaf ---------------------------------------------------------------------------
	ember_fox = ["Ember Fox", 620, 4, "dart", 1.0, 5.6, false, [["ember_leaf", "ff6a2a", 40, "burst", 3, 0, 10.0, 9.0, 1.8, {interval = 0.12, turn = 0.3}]]],
	acorn_knight = ["Acorn Knight", 900, 16, "chase", 1.4, 2.8, false, [["acorn", "a8783a", 46, "spread", 3, 12, 8.0, 9.0, 2.0, {}]]],
	leafling = ["Leafling", 560, 2, "spirit", 1.3, 4.4, false, [["ember_leaf", "ffb04a", 40, "sweep", 6, 0, 7.5, 11.0, 2.4, {arc_deg = 70.0, interval = 0.07}]]],
	bramble_boar = ["Bramble Boar", 1400, 18, "chase", 1.6, 3.4, false, [["acorn", "6a4a2a", 54, "ring", 8, 0, 5.5, 9.0, 3.0, {}]]],
	harvest_scarecrow = ["Harvest Scarecrow", 2400, 14, "skirmish", 2.2, 2.6, true, [["pumpkin_bomb", "ff8a2a", 72, "aimed", 1, 0, 8.0, 13.0, 2.2,
		{size = 1.3, ripple = {radius = 3.0, speed = 6.0, damage_min = 34, damage_max = 44}}],
		["scythe_arc", "ffb04a", 66, "spread", 3, 18, 9.0, 11.0, 2.6, {}]]],
	# --- The Shatterpeaks ---------------------------------------------------------------------
	shatter_bat = ["Shatter Bat", 520, 4, "strafe", 1.0, 5.0, false, [["crystal_shard", "b07aff", 42, "sweep", 5, 0, 9.0, 11.0, 2.2, {arc_deg = 60.0, interval = 0.07}]]],
	crystal_ram = ["Crystal Ram", 1300, 18, "dart", 1.6, 4.6, false, [["ice_prism", "8ad8ff", 52, "spread", 3, 16, 9.0, 10.0, 2.2, {}]]],
	prism_drake = ["Prism Drake", 1200, 14, "skirmish", 1.8, 3.4, false, [["ice_prism", "c8a8ff", 50, "ring", 8, 0, 5.0, 10.0, 3.0, {turn = 0.3}]]],
	shard_golem = ["Shard Golem", 1700, 26, "chase", 2.8, 1.8, false, [["slate_chunk", "4a4858", 62, "spread", 5, 12, 6.5, 10.0, 2.8, {size = 1.3}]]],
	sundered_knight = ["Sundered Knight", 2600, 24, "chase", 2.4, 2.4, true, [["crown_shard", "c070ff", 72, "spread", 5, 11, 8.0, 12.0, 2.4, {}],
		["crystal_shard", "8ad8ff", 64, "ring", 12, 0, 5.0, 11.0, 4.4, {}]]],
	# --- Goldsteppe ----------------------------------------------------------------------------
	kopje_lizard = ["Kopje Lizard", 560, 6, "dart", 1.0, 5.2, false, [["lion_fang", "ffb04a", 40, "spread", 3, 14, 9.0, 8.0, 1.8, {}]]],
	dust_vulture = ["Dust Vulture", 620, 4, "strafe", 1.2, 5.0, false, [["dust_feather", "5a3a2a", 42, "sweep", 5, 0, 9.0, 11.0, 2.2, {arc_deg = 70.0, interval = 0.07}]]],
	hyena_raider = ["Hyena Raider", 900, 10, "skirmish", 2.0, 3.2, false, [["bone_club", "e8dcc0", 48, "spread", 3, 14, 8.5, 11.0, 2.0, {}]]],
	steppe_rhino = ["Steppe Rhino", 1800, 28, "chase", 2.2, 2.6, false, [["bone_club", "b8a888", 60, "spread", 5, 10, 7.0, 9.0, 2.8, {size = 1.3}]]],
	mane_lion = ["Mane Lion", 2400, 14, "dart", 1.5, 5.0, true, [["lion_fang", "ffd060", 70, "burst", 4, 0, 11.0, 11.0, 2.0, {interval = 0.1}],
		["sun_disc", "ffd060", 64, "ring", 10, 0, 5.0, 11.0, 3.6, {magic = true}]]],
	# --- The Pale Ruins -------------------------------------------------------------------------
	bone_jackal = ["Bone Jackal", 560, 4, "dart", 1.1, 5.4, false, [["marble_shard", "f0e8d0", 40, "burst", 3, 0, 10.0, 9.0, 1.8, {interval = 0.12}]]],
	mosaic_crawler = ["Mosaic Crawler", 1100, 22, "chase", 0.9, 2.6, false, [["mosaic_tile", "4a8aff", 48, "ring", 8, 0, 5.0, 9.0, 2.8, {}]]],
	dust_shade = ["Dust Shade", 760, 4, "spirit", 2.0, 4.0, false, [["sand_wisp", "e8dcc0", 46, "sweep", 6, 0, 8.0, 12.0, 2.4, {arc_deg = 80.0, interval = 0.06, magic = true}]]],
	pale_cultist = ["Pale Cultist", 900, 8, "skirmish", 1.9, 3.0, false, [["violet_candle", "b070ff", 50, "spread", 3, 12, 8.5, 12.0, 2.0, {magic = true}]]],
	marble_sentinel = ["Marble Sentinel", 2600, 26, "chase", 2.8, 2.0, true, [["marble_shard", "ffffff", 72, "spread", 5, 11, 8.0, 12.0, 2.4, {}],
		["violet_candle", "b070ff", 64, "ring", 10, 0, 5.0, 11.0, 4.0, {magic = true}]]],
}

## pack id: [leader, [followers], min, max]
const PACKS := {
	moor_wolf_pack = ["", ["moor_wolf"], 3, 5], moon_wisp_pack = ["", ["moon_wisp"], 2, 4],
	menhir_pack = ["menhir_golem", ["moon_hare"], 1, 2], heath_stalker_pack = ["heath_stalker", ["moor_wolf"], 2, 3],
	ember_fox_pack = ["", ["ember_fox"], 3, 4], acorn_knight_pack = ["", ["acorn_knight", "leafling"], 2, 4],
	bramble_boar_pack = ["bramble_boar", ["ember_fox"], 1, 2], scarecrow_pack = ["harvest_scarecrow", ["leafling"], 2, 3],
	shatter_bat_pack = ["", ["shatter_bat"], 3, 5], crystal_ram_pack = ["crystal_ram", ["shatter_bat"], 1, 2],
	shard_golem_pack = ["shard_golem", ["prism_drake"], 1, 2], sundered_knight_pack = ["sundered_knight", ["shard_golem"], 1, 1],
	kopje_lizard_pack = ["", ["kopje_lizard"], 3, 4], hyena_raider_pack = ["", ["hyena_raider", "dust_vulture"], 3, 4],
	steppe_rhino_pack = ["steppe_rhino", ["kopje_lizard"], 1, 2], mane_lion_pack = ["mane_lion", ["hyena_raider"], 2, 3],
	bone_jackal_pack = ["", ["bone_jackal"], 3, 4], dust_shade_pack = ["", ["dust_shade", "mosaic_crawler"], 2, 3],
	pale_cultist_pack = ["", ["pale_cultist"], 3, 4], marble_sentinel_pack = ["marble_sentinel", ["pale_cultist"], 2, 3],
}


static func build(defs: Dictionary, god_loot: Array) -> void:
	for id: String in CREATURES:
		defs[id] = _creature(id, CREATURES[id], god_loot)
	for id: String in PACKS:
		var spec: Array = PACKS[id]
		var members: Array = []
		for follower: String in spec[1]:
			members.append({enemy = follower, min = int(spec[2]), max = int(spec[3])})
		var pack := {members = members, respawn_time = 180.0, activate_radius = 32.0}
		if str(spec[0]) != "":
			pack.leader = {enemy = spec[0], min_members = 0}
		Enemies.pack_overrides[id] = pack


static func _creature(id: String, spec: Array, god_loot: Array) -> EnemyDef:
	var d := EnemyDef.new()
	d.id = id
	d.enemy_name = spec[0]
	d.model = id
	d.hp = spec[1]
	d.defense = spec[2]
	d.behavior = spec[3]
	d.body_height = spec[4]
	d.move_speed = spec[5]
	d.is_god = spec[6]
	d.xp = 400 if d.is_god else int(d.hp / 6)
	d.hit_radius = 0.85 if d.body_height >= 2.2 else 0.5
	d.keep_distance = 7.0
	d.aggro_radius = 16.0
	d.wander_radius = 4.0
	d.spawn_anim = "rise"
	for a: Array in spec[7]:
		d.attacks.append(SurfaceDungeonEnemies._attack(a))
	if d.is_god:
		d.loot.assign(god_loot.duplicate(true))
	else:
		d.loot.assign([{item = "elixir_hp", chance = 0.2}, {item = "elixir_mp", chance = 0.1},
			{pool = {tier = 3}, chance = 0.12}, {pool = {tier = 4}, chance = 0.04}])
	return d
