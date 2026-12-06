class_name CastleEnemies
## The Hollow Castle's fights (docs/ENDGAME.md): the guardians and Morgrave (about 6.5/10).
static func build(defs: Dictionary) -> void:
	# The guardians (castle_guardian.gd): two knights, then two champions, each with a bar.
	for champion in [false, true]:
		var d := BossDef.new()
		d.id = "castle_champion" if champion else "castle_knight"
		d.enemy_name = "Ashen Champion" if champion else "Oathsworn Knight"
		d.model = d.id
		d.actor_script = "res://scripts/enemies/bosses/castle_guardian.gd"
		d.wake_on = "script"  # CastleEncounter starts them after they rise
		d.behavior = "chase"
		d.hp = 24000 if champion else 15000
		d.hp_per_extra_player = 0.25
		d.xp = 900 if champion else 600
		d.defense = 22 if champion else 18
		d.body_height = 5.8 if champion else 4.0
		d.model_scale = 0.8 if champion else 0.58
		d.hit_radius = 1.2 if champion else 1.0
		d.move_speed = 2.2 if champion else 2.5
		d.aggro_radius = 60.0
		d.lose_radius = 200.0
		d.lose_time = 9999.0
		d.bar_radius = 45.0
		d.abandon_radius = 70.0
		d.abandon_time = 30.0
		d.intro_time = 0.0
		d.death_time = 1.6
		d.sheds = false
		d.burst_color = Color("ff8a3a") if champion else Color("dfe6f2")
		d.phases.assign([{until = 0.5, defense = d.defense}, {until = 0.0, defense = d.defense - 4}])
		d.loot.assign([])
		defs[d.id] = d
	var b := BossDef.new()
	b.id = "hollow_king"
	b.enemy_name = "Morgrave"
	b.model = "hollow_king"
	b.actor_script = "res://scripts/enemies/bosses/hollow_king.gd"
	b.wake_on = "hit"
	b.behavior = "stationary"
	b.hp = 60000
	b.hp_per_extra_player = 0.2
	b.support_hp_per_extra_player = 0.2
	b.defense = 28
	b.xp = 7500
	b.model_scale = 0.85
	b.body_height = 8.5
	b.hit_radius = 1.6
	b.aggro_radius = 70.0
	b.lose_radius = 200.0
	b.bar_radius = 65.0
	b.abandon_radius = 75.0
	b.abandon_time = 30.0
	b.intro_time = 9.0
	b.death_time = 5.0
	b.sheds = false
	b.loot_threshold = 0.025
	b.burst_color = Color("e3d9ff")
	b.phases.assign([{until = 0.7, defense = 26}, {until = 0.4, defense = 24}, {until = 0.0, defense = 20}])
	b.loot.assign([{item = "elixir_hp", chance = 1.0}, {item = "elixir_mp", chance = 1.0},
		{pool = {tier = 7}, chance = 0.55}, {pool = {tier = 8}, chance = 0.3}])
	b.dungeon_reward = true
	b.dungeon_potions = ["attack", "defense", "magic", "hp", "mp"]
	for id in Items.divine_ids_for(b.id): b.loot.append({item = id, chance = 0.04})
	defs[b.id] = b
