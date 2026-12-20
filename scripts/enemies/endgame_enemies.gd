class_name EndgameEnemies
## The endgame's creatures (docs/ENDGAME.md): Morgrave's marching warbands in
## the Ashwood, the Reliquary's cellar folk and Ysolde, the Hollow Heart's
## courtiers, their servants and Veyl. Fights live in scripts/enemies/bosses/.

## id: [hp, defense, behavior, height, speed, attacks]. An attack:
## [model, color, damage, pattern, count, spread, speed, range, cooldown, extra]
## (SurfaceDungeonEnemies._attack).
const CREATURES := {
	# --- The Ashwood March (the castle's woods and bridge) --------------------------
	ash_footman = [2600, 24, "chase", 1.9, 2.6, [["ember_spark", "ff8a2a", 70, "spread", 3, 14, 7.5, 9.0, 2.0, {}]]],
	ember_archer = [1800, 12, "skirmish", 1.8, 3.0, [["ember_arrow", "ff8a2a", 76, "aimed", 1, 0, 13.0, 16.0, 1.6, {}],
		["ember_arrow", "ffb04a", 64, "spread", 3, 10, 11.0, 15.0, 3.6, {}]]],
	cinder_hound = [1500, 10, "dart", 1.2, 5.2, [["ember_spark", "ff6a1a", 60, "burst", 3, 0, 10.0, 9.0, 1.8, {interval = 0.12}]]],
	march_standard = [9000, 30, "chase", 2.6, 2.2, [["crown_flame", "c060ff", 88, "ring", 12, 0, 5.0, 12.0, 4.0, {}],
		["crown_flame", "ff8a2a", 80, "spread", 5, 12, 7.5, 13.0, 2.6, {}]]],
	# --- The Reliquary (9.5) ----------------------------------------------------------
	cask_mimic = [2200, 22, "dart", 1.2, 4.0, [["wine_glob", "8a1020", 90, "ring", 8, 0, 5.5, 9.0, 3.0,
		{effects = [{id = "speed", amount = -4, duration = 1.5}], effect_source = "Black wine"}]]],
	wine_wraith = [2600, 14, "spirit", 2.0, 3.6, [["wine_glob", "c01830", 96, "sweep", 7, 0, 8.5, 13.0, 2.6,
		{arc_deg = 80.0, interval = 0.06, magic = true}]]],
	tasting_steward = [2400, 16, "skirmish", 1.9, 3.0, [["goblet_spin", "d8dce8", 94, "ring", 10, 0, 5.0, 12.0, 3.4, {turn = 0.35}],
		["cork_pop", "c89a5a", 80, "aimed", 1, 0, 11.0, 14.0, 1.6, {}]]],
	vintner = [6500, 36, "chase", 2.4, 2.0, [["mallet_wave", "b07a3a", 120, "spread", 5, 12, 7.0, 10.0, 2.6, {size = 1.3, pierce_players = true}],
		["bottle_shard", "3a5a3a", 104, "ring", 12, 0, 5.0, 11.0, 4.4, {}]]],
	reliquary_knight = [7000, 40, "chase", 2.8, 2.0, [["bottle_shard", "e0e4f0", 118, "spread", 3, 16, 8.0, 12.0, 2.4, {}],
		["black_rose", "a01030", 110, "ring", 14, 0, 4.8, 12.0, 4.8, {magic = true}]]],
	# --- The Hollow Heart (10): the Wing of Words ---------------------------------------
	heart_scribe = [2000, 12, "skirmish", 1.6, 3.2, [["quill_bolt", "b070ff", 96, "burst", 3, 0, 10.0, 13.0, 2.0, {interval = 0.12}]]],
	heart_envoy = [2400, 14, "spirit", 1.9, 3.4, [["rift_bolt", "9a5aff", 100, "ring", 8, 0, 5.5, 12.0, 3.0, {magic = true, turn = 0.4}]]],
	heart_magistrate = [7000, 38, "chase", 2.4, 2.0, [["decree_glyph", "5ff0e0", 124, "spread", 5, 12, 7.5, 13.0, 2.6, {size = 1.2}],
		["quill_bolt", "b070ff", 110, "ring", 14, 0, 5.0, 12.0, 4.6, {}]]],
	# --- the Wing of Gold ---
	heart_noble = [2200, 16, "skirmish", 1.8, 3.0, [["gold_coin", "ffc84a", 98, "spread", 3, 12, 9.0, 13.0, 1.9, {}]]],
	heart_coinkeeper = [2000, 20, "dart", 1.7, 4.2, [["silver_coin", "dfe6f0", 94, "burst", 4, 0, 10.0, 11.0, 2.2, {interval = 0.1}]]],
	heart_patrician = [7200, 38, "chase", 2.4, 2.0, [["gem_shard", "ff4a6a", 126, "spread", 5, 11, 8.0, 13.0, 2.6, {}],
		["gold_coin", "ffc84a", 112, "ring", 16, 0, 5.0, 13.0, 4.6, {turn = 0.25}]]],
	# --- the Wing of Faith ---
	heart_deacon = [2100, 14, "skirmish", 1.7, 3.0, [["dawn_orb", "fff0b0", 96, "ring", 8, 0, 5.0, 11.0, 3.0, {magic = true}]]],
	heart_cleric = [2300, 14, "spirit", 1.9, 3.2, [["halo_ring", "ffd060", 100, "aimed", 1, 0, 9.0, 14.0, 2.2,
		{size = 1.3, magic = true, ripple = {radius = 3.2, speed = 6.0, damage_min = 60, damage_max = 74}}]]],
	heart_cardinal = [7000, 36, "chase", 2.4, 2.0, [["dusk_lance", "8a4aff", 128, "spread", 5, 11, 8.5, 13.0, 2.6, {pierce_players = true}],
		["dawn_orb", "fff0b0", 112, "ring", 14, 0, 4.8, 12.0, 4.6, {magic = true}]]],
	# --- the Wing of Iron ---
	heart_officer = [2200, 22, "dart", 1.8, 4.0, [["falcon_feather", "c8d0dc", 98, "spread", 3, 12, 10.0, 12.0, 1.8, {}]]],
	heart_sergeant = [2600, 26, "skirmish", 2.0, 3.0, [["banner_spear", "c03030", 104, "aimed", 1, 0, 13.0, 16.0, 1.8, {pierce_players = true}]]],
	heart_major = [8000, 44, "chase", 2.5, 1.9, [["star_mace", "b8c0cc", 128, "spread", 3, 18, 7.0, 12.0, 2.6, {size = 1.2, returns = 0.6}],
		["falcon_feather", "c8d0dc", 112, "ring", 12, 0, 5.0, 11.0, 4.6, {}]]],
}
const NAMES := {cask_mimic = "Cask Mimic", march_standard = "March Standard"}

## Encounter helpers: no loot, no XP (RealmBosses._support), summoned by their boss.
## id: [name, hp, defense, behavior, height, speed, attacks]
const SERVANTS := {
	orsolt_cranium = ["Orsolt's Cranium", 3000, 20, "chase", 1.2, 3.6, [["quill_bolt", "b070ff", 110, "burst", 3, 0, 9.0, 12.0, 2.4, {interval = 0.14}]]],
	rift_portal = ["Rift", 6000, 30, "stationary", 2.2, 0.0, [["rift_bolt", "9a5aff", 116, "ring", 10, 0, 5.0, 14.0, 3.4, {magic = true, turn = 0.3}]]],
	orb_of_dawn = ["Orb of Dawn", 5000, 20, "orbit", 1.4, 2.4, [["dawn_orb", "fff0b0", 108, "ring", 8, 0, 4.6, 12.0, 3.2, {magic = true}]]],
	orb_of_dusk = ["Orb of Dusk", 5000, 20, "orbit", 1.4, 2.4, [["dusk_lance", "8a4aff", 112, "spread", 3, 14, 9.0, 13.0, 2.4, {}]]],
	elite_brute = ["Elite Brute", 5200, 36, "chase", 2.6, 2.4, [["star_mace", "b8c0cc", 124, "spread", 3, 18, 7.0, 11.0, 2.6, {size = 1.2}]]],
	elite_falconer = ["Elite Falconer", 3600, 20, "skirmish", 2.0, 3.0, [["falcon_feather", "c8d0dc", 108, "burst", 4, 0, 11.0, 14.0, 2.4, {interval = 0.1}]]],
	elite_cutthroat = ["Elite Cutthroat", 3000, 16, "dart", 1.9, 5.0, [["gem_shard", "ff4a6a", 116, "spread", 2, 8, 11.0, 9.0, 1.6, {}]]],
	coin_decoy = ["Gilded Decoy", 2500, 50, "stationary", 4.2, 0.0, [["gold_coin", "ffc84a", 104, "ring", 12, 0, 5.0, 12.0, 3.0, {}]]],
	heart_spire = ["Heart-Spire", 16000, 30, "stationary", 6.0, 0.0, [["heaven_spark", "c8f0ff", 100, "ring", 10, 0, 4.2, 14.0, 5.0, {magic = true}]]],
	cellar_cask = ["Great Cask", 4000, 30, "stationary", 2.2, 0.0, [["wine_glob", "8a1020", 104, "ring", 10, 0, 4.6, 10.0, 3.6, {}]]],
}
## Servants drawn with another creature's model.
const SERVANT_MODELS := {coin_decoy = "aurik", cellar_cask = "cask_mimic"}

## id, name, hp, defense, height, hit radius, variants (later stages), burst color, rating.
const BOSSES := [
	["ysolde", "Ysolde", 120000, 30, 5.5, 1.7, ["drunk", "hollow"], "c01830", 9.5],
	["orsolt", "Orsolt", 70000, 28, 4.2, 1.5, ["decree", "unbound"], "b070ff", 9.0],
	["aurik", "Aurik", 70000, 28, 4.2, 1.6, ["hoard", "bankrupt"], "ffc84a", 9.0],
	["ilvane", "Ilvane", 70000, 28, 4.2, 1.5, ["dawn", "dusk"], "fff0b0", 9.0],
	["brannoc", "Brannoc", 74000, 32, 4.2, 1.6, ["rally", "last_stand"], "c03030", 9.0],
	["veyl", "Veyl", 200000, 34, 8.5, 2.4, ["exalted", "celestial"], "ffd060", 10.0],
]


static func build(defs: Dictionary) -> void:
	for id: String in CREATURES:
		defs[id] = _creature(id, CREATURES[id])
	for id: String in SERVANTS:
		defs[id] = _servant(id, SERVANTS[id])
	for spec: Array in BOSSES:
		defs[spec[0]] = _boss(spec)
	# Morgrave always opens the Reliquary under his throne (two minutes), and a
	# public castle's way home beside it.
	if defs.has("hollow_king"):
		defs["hollow_king"].portal_drop = {dungeon = "reliquary", always = true, lifetime = 120.0,
			offset = Vector3(0, 0, 9), exit_home = true}


static func _creature(id: String, spec: Array) -> EnemyDef:
	var d := EnemyDef.new()
	d.id = id
	d.enemy_name = NAMES.get(id, id.replace("_", " ").capitalize())
	d.model = id
	d.hp = spec[0]
	d.defense = spec[1]
	d.xp = int(d.hp / 8)
	d.behavior = spec[2]
	d.body_height = spec[3]
	d.move_speed = spec[4]
	d.hit_radius = 0.5 if d.hp < 3000 else 0.85
	d.keep_distance = 6.5
	d.aggro_radius = 16.0
	d.wander_radius = 0.0 if d.behavior == "stationary" else 2.0
	d.spawn_anim = "rise"
	d.sheds = true
	for a: Array in spec[5]:
		d.attacks.append(SurfaceDungeonEnemies._attack(a))
	d.loot.assign([{item = "elixir_hp", chance = 0.3}, {item = "elixir_mp", chance = 0.15},
		{pool = {tier = 5}, chance = 0.08}, {pool = {tier = 6}, chance = 0.02}])
	if d.hp >= 6000:
		d.loot.append({pool = {tier = 6}, chance = 0.05})
	return d


static func _servant(id: String, spec: Array) -> EnemyDef:
	var d := RealmBosses._support(id, spec[0], SERVANT_MODELS.get(id, id), spec[1], spec[2])
	d.behavior = spec[3]
	d.body_height = spec[4]
	d.move_speed = spec[5]
	d.hit_radius = 0.9 if d.hp >= 5000 else 0.6
	d.keep_distance = 6.0
	d.orbit_radius = 7.0
	d.orbit_speed = 0.5
	d.wander_radius = 0.0
	d.spawn_anim = "summon"
	d.sheds = false
	if id == "coin_decoy": d.model_scale = 0.9
	for a: Array in spec[6]:
		d.attacks.append(SurfaceDungeonEnemies._attack(a))
	return d


static func _boss(spec: Array) -> BossDef:
	var b := RealmBosses._boss(spec[0], spec[1], spec[0], "", spec[0])
	b.wake_on = "near"
	b.hp = spec[2]
	b.defense = spec[3]
	b.body_height = spec[4]
	b.hit_radius = spec[5]
	b.model_scale = 1.06 if b.id in ["veyl","ysolde"] else 1.12
	b.xp = int(b.hp / 8)
	b.intro_time = 6.0
	b.bar_radius = 48.0
	b.abandon_radius = 44.0
	b.dungeon_reward = true
	b.hp_per_extra_player = 0.3
	b.burst_color = Color(spec[7])
	var variants: Array = spec[6]
	b.phases.assign([{until = 0.66, defense = b.defense}, {until = 0.33, defense = b.defense - 4, variant = variants[0]},
		{until = 0.0, defense = b.defense - 8, variant = variants[1]}])
	b.dungeon_potions = ["attack", "defense", "speed", "dexterity", "magic", "regeneration", "hp", "mp"]
	b.dungeon_potion_max = 2
	b.loot_threshold = 0.03
	b.loot.assign([{item = "elixir_hp", chance = 1.0}, {item = "elixir_mp", chance = 1.0}, {item = "backpack", chance = 0.05}])
	match b.id:
		"ysolde":
			b.follow_up = {dungeon = "hollow_heart", chance = 1.0, lifetime = 120.0}
		"veyl":
			# The hardest fight in the game: ten stages (Veyl's own script reads them).
			# Stage index: 0-3 the court (100-60%), 4 the Dance (60%), 5 Exalted (50%), 6 the Celestial
			# (40%), 7 after it, 8 the Heavens (20%), 9 the end (5%).
			b.phases.assign([{until = 0.9, defense = 34}, {until = 0.8, defense = 34}, {until = 0.7, defense = 32},
				{until = 0.6, defense = 32}, {until = 0.5, defense = 32}, {until = 0.4, defense = 30, variant = "exalted"},
				{until = 0.3, defense = 28, variant = "celestial"}, {until = 0.2, defense = 28, variant = "celestial"},
				{until = 0.05, defense = 26, variant = "celestial"}, {until = 0.0, defense = 20, variant = "celestial"}])
			b.hp_per_extra_player = 0.4
			b.dungeon_potion_max = 3
			b.intro_time = 9.0
			b.bar_radius = 70.0
			b.abandon_radius = 64.0
			b.loot.append({item = "backpack", chance = 0.1})
	return b
