class_name BigDungeonEnemies
## The five outer dungeons (docs/ENDGAME.md section 8), each opened by its
## biome lord: Moonhollow, Thornhall Manor, the Sundered Throne, the Sunken
## Lion Temple and the Lost Vaults. Fights live in scripts/enemies/bosses/.

## id: [hp, defense, behavior, height, speed, attacks] (SurfaceDungeonEnemies._attack attacks).
const CREATURES := {
	# --- Moonhollow (8.0) ---------------------------------------------------------------------
	hollow_villager = [1500, 8, "spirit", 1.7, 3.6, [["moon_lantern", "ffb060", 70, "aimed", 1, 0, 7.0, 12.0, 2.0, {turn = 0.3, magic = true}]]],
	belfry_bat = [1100, 6, "strafe", 0.9, 4.6, [["bell_toll", "d8e0f0", 64, "sweep", 5, 0, 9.0, 11.0, 2.2, {arc_deg = 60.0, interval = 0.07}]]],
	moon_moth = [1300, 6, "strafe", 1.2, 4.2, [["moth_dust", "e0e8ff", 66, "ring", 8, 0, 5.0, 10.0, 2.6, {magic = true}]]],
	lantern_ghoul = [3600, 20, "chase", 2.0, 2.6, [["moon_lantern", "ffb060", 86, "spread", 5, 12, 7.5, 12.0, 2.4, {}],
		["star_tear", "a8c8ff", 80, "ring", 12, 0, 5.0, 11.0, 4.4, {}]]],
	grave_hound = [2400, 12, "dart", 1.2, 5.0, [["star_tear", "a8c8ff", 78, "burst", 4, 0, 10.0, 10.0, 2.0, {interval = 0.1}]]],
	the_night_watch = [12000, 26, "stationary", 3.0, 0.0, [["bell_toll", "d8e0f0", 96, "ring", 16, 0, 4.6, 14.0, 4.0, {turn = 0.25}],
		["moon_lantern", "ffb060", 92, "spread", 7, 10, 8.0, 14.0, 2.6, {}]]],
	# --- Thornhall Manor (8.5) ----------------------------------------------------------------
	harvest_cultist = [1600, 10, "skirmish", 1.9, 3.0, [["sickle", "c03030", 74, "spread", 3, 14, 9.0, 12.0, 2.0, {returns = 0.6}]]],
	crow_familiar = [1000, 4, "strafe", 0.9, 5.0, [["black_quill", "2a2a34", 66, "sweep", 5, 0, 10.0, 11.0, 2.2, {arc_deg = 60.0, interval = 0.06}]]],
	candle_acolyte = [1400, 8, "skirmish", 1.7, 3.0, [["candle_wax", "ff8a4a", 72, "ring", 8, 0, 5.0, 10.0, 2.8,
		{effects = [{id = "speed", amount = -3, duration = 1.5}], effect_source = "Hot wax"}]]],
	straw_golem = [4200, 24, "chase", 2.6, 2.0, [["wicker_ember", "ff7a2a", 90, "spread", 5, 12, 7.0, 11.0, 2.6, {size = 1.2}]]],
	wicker_hound = [2400, 14, "dart", 1.3, 5.0, [["wicker_ember", "ffb04a", 80, "burst", 4, 0, 10.0, 10.0, 2.0, {interval = 0.1}]]],
	the_butler = [13000, 28, "chase", 2.6, 2.4, [["sickle", "e0e4f0", 100, "spread", 7, 10, 9.0, 13.0, 2.4, {returns = 0.5}],
		["candle_wax", "ff8a4a", 94, "ring", 16, 0, 4.6, 13.0, 4.4, {}]]],
	# --- The Sundered Throne (9.0) -------------------------------------------------------------
	shattered_squire = [1700, 16, "skirmish", 1.6, 3.0, [["slate_spike", "4a4858", 78, "spread", 3, 12, 9.0, 11.0, 2.0, {}]]],
	prism_eye = [1300, 6, "orbit", 1.2, 3.6, [["throne_shard", "c070ff", 74, "ring", 6, 0, 6.0, 12.0, 2.6, {magic = true, turn = 0.4}]]],
	crystal_wraith = [1600, 8, "spirit", 2.0, 3.6, [["throne_shard", "8ad8ff", 76, "sweep", 7, 0, 8.5, 12.0, 2.4, {arc_deg = 80.0, interval = 0.06}]]],
	shard_sentinel = [4600, 32, "chase", 2.6, 1.8, [["crystal_sword_arc", "c070ff", 100, "spread", 3, 18, 7.5, 11.0, 2.6, {size = 1.3, pierce_players = true}],
		["slate_spike", "4a4858", 92, "ring", 12, 0, 5.0, 11.0, 4.6, {}]]],
	slate_wyrm = [3000, 20, "dart", 1.4, 4.4, [["slate_spike", "6a6878", 84, "burst", 4, 0, 10.0, 11.0, 2.2, {interval = 0.1}]]],
	the_twin_gargoyle = [14000, 30, "stationary", 3.0, 0.0, [["throne_shard", "c070ff", 104, "ring", 18, 0, 4.6, 15.0, 4.0, {}],
		["crystal_sword_arc", "8ad8ff", 100, "spread", 5, 12, 8.0, 14.0, 2.6, {}]]],
	# --- The Sunken Lion Temple (8.5) ---------------------------------------------------------
	temple_cat = [1200, 6, "dart", 1.0, 5.4, [["sun_ray", "ffd060", 70, "spread", 3, 12, 11.0, 10.0, 1.8, {}]]],
	sand_cobra = [1500, 10, "skirmish", 1.6, 2.8, [["lapis_orb", "3a6aff", 74, "aimed", 1, 0, 9.0, 13.0, 1.8,
		{effects = [{id = "speed", amount = -4, duration = 2.0}], effect_source = "Cobra venom"}]]],
	scarab_swarm = [1200, 4, "spirit", 1.0, 4.4, [["scarab", "ffc84a", 66, "ring", 8, 0, 5.5, 10.0, 2.4, {}]]],
	jackal_priest = [3400, 16, "skirmish", 2.0, 2.6, [["ankh_ring", "ffd060", 88, "ring", 12, 0, 4.8, 12.0, 3.6, {magic = true}],
		["sun_ray", "ffe9a8", 84, "aimed", 1, 0, 13.0, 15.0, 2.0, {pierce_players = true}]]],
	gilded_lioness = [3800, 22, "dart", 1.6, 4.6, [["lion_fang", "ffd060", 90, "burst", 4, 0, 11.0, 11.0, 2.2, {interval = 0.1}]]],
	the_temple_guardian = [13000, 30, "chase", 3.2, 1.8, [["sun_ray", "ffd060", 100, "spread", 7, 10, 9.0, 14.0, 2.4, {}],
		["lapis_orb", "3a6aff", 96, "ring", 16, 0, 4.6, 13.0, 4.4, {}]]],
	# --- The Lost Vaults (9.5) -----------------------------------------------------------------
	vault_cultist = [1800, 10, "skirmish", 1.9, 3.0, [["void_orb", "8a4aff", 80, "spread", 3, 12, 8.5, 12.0, 2.0, {magic = true}]]],
	void_crawler = [1500, 14, "dart", 1.0, 4.6, [["void_tendril", "b070ff", 76, "burst", 3, 0, 9.0, 9.0, 1.8, {interval = 0.12, turn = 0.4}]]],
	void_eye = [1400, 6, "orbit", 1.3, 3.6, [["void_orb", "6a2aff", 78, "ring", 6, 0, 6.0, 12.0, 2.6, {magic = true, turn = -0.4}]]],
	marble_knight = [5000, 34, "chase", 2.8, 1.8, [["marble_lance", "ffffff", 108, "spread", 5, 11, 8.0, 12.0, 2.6, {pierce_players = true}],
		["choir_note", "f0e8ff", 98, "ring", 12, 0, 5.0, 11.0, 4.6, {}]]],
	choir_shade = [3600, 16, "spirit", 2.2, 3.2, [["choir_note", "f0e8ff", 92, "sweep", 7, 0, 8.0, 13.0, 2.6, {arc_deg = 90.0, interval = 0.06,
		effects = [{id = "quiet", duration = 1.2}], effect_source = "The choir"}]]],
	the_vault_keeper = [15000, 32, "stationary", 3.2, 0.0, [["marble_lance", "ffffff", 110, "ring", 18, 0, 4.6, 15.0, 4.0, {}],
		["void_orb", "8a4aff", 104, "spread", 7, 10, 8.0, 14.0, 2.6, {magic = true}]]],
}
const MINIBOSSES := ["the_night_watch", "the_butler", "the_twin_gargoyle", "the_temple_guardian", "the_vault_keeper"]
const NAMES := {the_night_watch = "The Night Watch", the_butler = "The Butler", the_twin_gargoyle = "The Twin Gargoyle",
	the_temple_guardian = "The Temple Guardian", the_vault_keeper = "The Vault Keeper"}

## id, name, hp, defense, height, hit radius, variants, burst color, dungeon, the lord that opens it.
const BOSSES := [
	["vesperine", "Vesperine", 70000, 22, 6.0, 1.6, ["waning", "new_moon"], "c8e0ff", "moonhollow", "howlmother"],
	["malverne", "Malverne", 78000, 24, 6.0, 1.6, ["harvest", "burning"], "ff7a2a", "thornhall", "wickerfell"],
	["ostrael", "Ostrael", 90000, 28, 7.0, 1.9, ["fractured", "forgotten"], "c070ff", "sundered_throne", "kaldrith"],
	["ankhara", "Ankhara", 78000, 24, 6.5, 1.7, ["radiant", "eclipse"], "ffd060", "lion_temple", "asharu"],
	["nhul", "Nhul", 100000, 30, 8.0, 2.2, ["waking", "unbound"], "8a4aff", "lost_vaults", "aldamar"],
]


static func build(defs: Dictionary) -> void:
	for id: String in CREATURES:
		defs[id] = _creature(id, CREATURES[id])
	for spec: Array in BOSSES:
		var b := RealmBosses._boss(spec[0], spec[1], spec[0], "", spec[0])
		b.wake_on = "near"
		b.hp = spec[2]
		b.defense = spec[3]
		b.body_height = spec[4]
		b.hit_radius = spec[5]
		b.xp = int(b.hp / 8)
		b.intro_time = 6.0
		b.bar_radius = 46.0
		b.abandon_radius = 42.0
		b.dungeon_reward = true
		b.hp_per_extra_player = 0.3
		b.burst_color = Color(spec[7])
		b.phases.assign([{until = 0.66, defense = b.defense}, {until = 0.33, defense = b.defense - 4, variant = spec[6][0]},
			{until = 0.0, defense = b.defense - 8, variant = spec[6][1]}])
		b.dungeon_potions = ["attack", "defense", "speed", "dexterity", "magic", "regeneration", "hp", "mp"]
		b.dungeon_potion_max = 2
		b.loot_threshold = 0.03
		b.loot.assign([{item = "elixir_hp", chance = 1.0}, {item = "elixir_mp", chance = 1.0}, {item = "backpack", chance = 0.05}])
		defs[spec[0]] = b
		# Its lord always opens it, for two minutes.
		if defs.has(spec[9]):
			defs[spec[9]].portal_drop = {dungeon = spec[8], always = true, lifetime = 120.0, offset = Vector3(0, 0, 6)}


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
	var big: bool = id in MINIBOSSES
	d.hit_radius = 1.2 if big else 0.5 if d.hp < 2000 else 0.85
	d.keep_distance = 6.5
	d.aggro_radius = 18.0 if big else 16.0
	d.wander_radius = 0.0 if d.behavior == "stationary" else 2.0
	d.spawn_anim = "rise"
	d.sheds = not big
	for a: Array in spec[5]:
		d.attacks.append(SurfaceDungeonEnemies._attack(a))
	if big:
		d.loot.assign([{item = "elixir_hp", chance = 0.7}, {item = "elixir_mp", chance = 0.5}, {pool = {tier = 5}, chance = 0.4},
			{pool = {tier = 6}, chance = 0.15}])
		d.loot_threshold = 0.05
	else:
		d.loot.assign([{item = "elixir_hp", chance = 0.25}, {item = "elixir_mp", chance = 0.12},
			{pool = {tier = 4}, chance = 0.12}, {pool = {tier = 5}, chance = 0.04}])
	return d
