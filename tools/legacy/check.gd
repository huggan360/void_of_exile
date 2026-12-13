extends Node
var failures := 0
var checks := 0
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1
	print("[legacy] ", "PASS " if ok else "FAIL ", label)

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	check(LegacyDefs.data().nodes.size() == 75, "75 selectable perks")
	check(LegacyDefs.earned(1) == 0 and LegacyDefs.earned(2) == 1 and LegacyDefs.earned(50) == 25 and LegacyDefs.earned(100) == 25, "25 retroactive milestone points")
	check(LegacyDefs.earned(3, 25) == 25 and LegacyDefs.earned(4, 25) == 25 and LegacyDefs.earned(3, 100) == 25, "administrative grant survives gameplay XP without exceeding the cap")
	var state := LegacyRules.initial(50)
	for id in ["combat_sharpened_instinct", "combat_precision", "combat_battle_focus"]:
		var result := LegacyRules.apply(state, "choose", {node = id, revision = int(state.revision)}, 1000.0)
		check(not result.has("error"), "purchase " + id)
		if result.has("legacy"): state = result.legacy
	check(int(state.spent) == 4 and int(state.available) == 21, "tier costs are 1, 1, 2")
	check(LegacyRules.apply(state, "choose", {node = "combat_spellweaver", revision = int(state.revision)}, 1000.0).has("error"), "parent locks after buying child")
	var result := LegacyRules.apply(state, "choose", {node = "combat_quickdraw", revision = int(state.revision)}, 1000.0)
	check(not result.has("error") and int(result.legacy.spent) == 4 and not result.legacy.selected.has("combat_battle_focus"), "leaf swap costs no additional points")
	check(str(result.legacy.active) == "", "swapping away an ability unequips it")
	var stats := PlayerStats.new()
	stats.reset()
	stats.mp = 250.0
	check(LegacyDash.pay_cost(stats) and is_equal_approx(stats.mp, 150.0), "dash spends exactly 100 MP")
	check(LegacyDash.pay_cost(stats) and is_equal_approx(stats.mp, 50.0), "dash can be paid again without cooldown")
	check(not LegacyDash.pay_cost(stats) and is_equal_approx(stats.mp, 50.0), "insufficient MP is rejected without spending")
	check(is_equal_approx(LegacyDash.distance_for(stats), 6.0), "base dash travels six metres")
	check(float(LegacyDefs.data().abilities.battle_focus.duration) >= 10 and float(LegacyDefs.data().abilities.battle_focus.cooldown) == 25, "Battle Focus duration and cooldown are balanced")
	var dash_state := LegacyRules.initial(50)
	dash_state.selected = ["void_void_blood", "void_void_absorption", "void_void_step"]
	dash_state.cooldowns = {dash = 99999.0}
	var dash_result := LegacyRules.apply(dash_state, "dash", {}, 1000.0)
	check(not dash_result.has("error"), "an old saved dash cooldown no longer blocks movement")
	check(not LegacyRules.apply(dash_result.legacy, "dash", {}, 1000.0).has("error"), "dash has no cooldown in sandbox rules")
	stats.reset()
	var health := stats.max_hp
	stats.set_identity(["survival_healthy_spirit"], {id = "blood_pact"})
	check(stats.max_hp == roundi(health * .91), "independent health sources add without changing permanent stats")
	check(is_equal_approx(stats.modifier("damage"), .10), "blessing damage modifier")
	stats.set_identity(["combat_precision"], {})
	stats.last_hurt = Net.now() - 6.0
	check(is_equal_approx(stats.modifier("damage"), .04), "unharmed conditional activates")
	stats.mark_hurt()
	check(is_zero_approx(stats.modifier("damage")), "damage ends unharmed conditional")
	stats.set_identity(["combat_battle_focus"], {})
	var rate := stats.dexterity_multiplier()
	stats.activate_legacy("battle_focus", Time.get_unix_time_from_system()+5.0)
	check(is_equal_approx(stats.dexterity_multiplier(), rate*1.15), "active fire rate applies once")
	var saved := stats.to_data()
	var restored := PlayerStats.new()
	restored.load_data(saved)
	check(is_equal_approx(restored.dexterity_multiplier(), stats.dexterity_multiplier()), "wire state retains active effect once")
	restored.set_identity([], {})
	check(restored.active_effects.is_empty(), "removing an ability ends its active effect")
	var source := CharacterModifiers.new()
	source.set_source("future-potion", "temporary", [{stat = "egg_chance", value = .10}], Time.get_unix_time_from_system()-1.0)
	check(is_zero_approx(source.value("egg_chance")), "future timed sources expire")
	for b: Dictionary in LegacyDefs.data().blessings:
		var bad := 0
		var good := 0
		for e: Dictionary in b.bad: bad += int(e.weight)
		for e: Dictionary in b.good: good += int(e.weight)
		check(bad == good and bad > 0, "balanced blessing " + str(b.id))
	var node: Dictionary = LegacyDefs.data().nodes[0]
	check(LegacyArt.perk(node) != null and LegacyArt.blessed_badge() != null, "native pixel artwork builds")
	stats.grant_modifier_source("future-fortune", [{stat = "equipment_chance", value = .10}], 30.0)
	var future := PlayerStats.new()
	future.load_data(stats.to_data())
	check(is_equal_approx(future.modifier("equipment_chance"), .10), "future timed fortune source replicates")
	stats.grant_modifier_source("future-fortune", [{stat = "equipment_chance", value = .12}], 30.0)
	check(is_equal_approx(stats.modifier("equipment_chance"), .12), "same temporary source refreshes without stacking")
	_loot_checks()
	print("[legacy] %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)

func _loot_checks() -> void:
	var def := EnemyDef.new()
	def.id = "legacy_fixture"
	def.hp = 100
	def.loot = [{pool = {tier = 3, slots = ["weapon"]}, chance = .4}, {item = "elixir_hp", chance = .35}]
	var same := true
	var never_lower := true
	var same_owner := true
	for seed_value in 3000:
		var a := RandomNumberGenerator.new()
		var b := RandomNumberGenerator.new()
		a.seed = seed_value
		b.seed = seed_value
		var base := Loot.roll(def, {1: 100}, a)
		var eggs := Loot.roll(def, {1: 100}, b, "magic", 100, {1: {egg = .5}})
		var equip_base := equipment_ids(base)
		var equip_eggs := equipment_ids(eggs)
		if equip_base != equip_eggs: same = false
		var owners_a: Array = []
		var owners_b: Array = []
		for drop: Dictionary in base:
			for item: Item in drop.items:
				if item.slot in PlayerStats.GEAR_SLOTS: owners_a.append([item.id, drop.viewer])
		for drop: Dictionary in eggs:
			for item: Item in drop.items:
				if item.slot in PlayerStats.GEAR_SLOTS: owners_b.append([item.id, drop.viewer])
		if owners_a != owners_b: same_owner = false
		var low := Items.make("G4_bow") if Items.exists("G4_bow") else null
		if low:
			a.seed = seed_value
			var upgraded := Loot.upgrade(low, .3, a, .05)
			if upgraded.tier < low.tier or upgraded.is_special(): never_lower = false
	check(same, "egg bonus never changes equipment for identical seeds")
	check(same_owner, "bonus eggs do not change equipment ownership")
	check(never_lower, "grade promotion never lowers equipment")
	var special := Items.make("D_wand_thewandofash")
	if special:
		var rng := RandomNumberGenerator.new()
		check(Loot.upgrade(special, 1.0, rng, .1).id == special.id, "special items cannot be grade-promoted")

func equipment_ids(bags: Array) -> Array:
	var ids: Array = []
	for bag: Dictionary in bags:
		for item: Item in bag.items:
			if item.slot in PlayerStats.GEAR_SLOTS: ids.append(item.id)
	ids.sort()
	return ids
