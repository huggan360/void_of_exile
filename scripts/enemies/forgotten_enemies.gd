class_name ForgottenEnemies
## The Ferryman and The Forgotten (docs/dungeons/THE_FORGOTTEN.md). Everyone here is drawn
## ink-black with white highlights (EnemyDef.ink) on models the game already has; their shots
## are dark magic with white in it.
##
##   ferryman            one per Surface realm, in the Woods (FerrymanSite): shy, it runs
##                       from whoever it sees in front of it; killed, it always opens The Forgotten
##   forgotten_*         the room keepers, copies of afterlife creatures in black and white
##   forgotten_monument  an obelisk with no shots: break it and a boss comes to the wooden square
##   grief, mire, unwept the three bosses, one rolled per monument; the Unwept is harder and
##                       drops the set more often

const BLACK := Color("141418")
const WHITE := Color("e8ecf2")
## [new id, copied from, name]
const KEEPERS := [
	["forgotten_soul", "lost_soul", "Forgotten Soul"], ["forgotten_creeper", "grave_creeper", "Mire Creeper"],
	["forgotten_wraith", "mourning_wraith", "Grey Mourner"], ["forgotten_warden", "soul_warden", "Lantern Keeper"],
	["forgotten_wight", "barrow_wight", "Drowned Wight"],
]
## [id, name, model, hp, defense, variants, divine scale]
const BOSSES := [
	["forgotten_grief", "Grief", "lantern_shepherd", 58000, 18, ["veil", "unbound"], 0.6],
	["forgotten_mire", "The Mire King", "jarl_hrimvald", 62000, 22, ["wrath", "thaw"], 0.6],
	["forgotten_unwept", "The Unwept", "choirless_seraph", 78000, 24, ["kindled", "hollow"], 0.9],
]


static func build(defs: Dictionary) -> void:
	var f := EnemyDef.new()
	f.id = "ferryman"
	f.enemy_name = "The Ferryman"
	f.model = "umbral_reaper"
	f.ink = 1.0
	f.model_scale = 1.15
	f.hp = 4200
	f.defense = 10
	f.xp = 900
	f.behavior = "shy"
	f.body_height = 2.6
	f.move_speed = 6.4
	f.aggro_radius = 22.0
	f.lose_radius = 46.0
	f.lose_time = 5.0
	f.wander_radius = 6.0
	f.hit_radius = 0.8
	f.sheds = false
	f.loot.assign([{item = "elixir_hp", chance = 1.0}, {pool = {tier = 5}, chance = 0.35}])
	f.loot_threshold = 0.05
	f.portal_drop = {dungeon = "the_forgotten", always = true, lifetime = 90.0}
	defs[f.id] = f
	for row: Array in KEEPERS:
		if not defs.has(row[1]): continue
		var d: EnemyDef = (defs[row[1]] as EnemyDef).duplicate(true)
		d.id = row[0]
		d.enemy_name = row[2]
		d.ink = 1.0
		d.hp = int(d.hp * 1.6)
		d.defense += 6
		d.xp = int(d.hp / 9)
		d.portal_drop = {}
		var attacks: Array[Dictionary] = []
		for a: Dictionary in d.attacks:
			var dark := a.duplicate(true)
			dark.color = BLACK
			dark.damage_min = int(a.damage_min * 1.35)
			dark.damage_max = int(a.damage_max * 1.35)
			dark.projectile_glow = 0.0
			dark.outline_color = WHITE
			attacks.append(dark)
		d.attacks = attacks
		defs[d.id] = d
	var m := EnemyDef.new()
	m.id = "forgotten_monument"
	m.enemy_name = "Forgotten Monument"
	m.model = "dune_monolith"
	m.ink = 1.0
	m.model_scale = 1.3
	m.hp = 12000
	m.defense = 0
	m.xp = 600
	m.behavior = "stationary"
	m.body_height = 4.4
	m.move_speed = 0.0
	m.aggro_radius = 0.0
	m.wander_radius = 0.0
	m.hit_radius = 1.4
	m.sheds = true
	m.loot.assign([])
	defs[m.id] = m
	for row: Array in BOSSES: defs[row[0]] = _boss(row)


static func _boss(row: Array) -> BossDef:
	var b := RealmBosses._boss(row[0], row[1], row[2], "", "forgotten_boss")
	b.wake_on = "near"
	b.aggro_radius = 16.0
	b.hp = row[3]
	b.defense = row[4]
	b.ink = 1.0
	b.body_height = 6.0
	b.hit_radius = 1.9
	b.model_scale = 1.0
	b.xp = int(b.hp / 10)
	b.intro_time = 2.0
	b.no_intro_camera = true
	b.bar_radius = 44.0
	b.abandon_radius = 40.0
	b.dungeon_reward = true
	b.burst_color = WHITE
	var variants: Array = row[5]
	b.phases.assign([{until = 0.66, defense = b.defense}, {until = 0.33, defense = b.defense - 4, variant = variants[0]},
		{until = 0.0, defense = b.defense - 8, variant = variants[1]}])
	b.loot.assign([{item = "elixir_hp", chance = 1.0}, {item = "elixir_mp", chance = 1.0}, {item = "hoard_key", chance = 0.25}])
	b.loot_threshold = 0.04
	return b
