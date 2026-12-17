extends Node
## Runtime integration coverage for catalogue items, persistence, combat and public gathering.
var checks := 0
var failures := 0
var _boss_report: Array = []
var _enemy_report: Array = []

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func _ready() -> void: run.call_deferred()

func run() -> void:
	GameAudio._disabled = true
	GameServer.set_physics_process(false)
	WorldServer.set_process(false)
	check_catalogue()
	check_infusions()
	check_ui()
	check_potion_helpers()
	check_potions()
	check_loot()
	var output := FileAccess.open("/home/hugo/tmp/fellowship_items_check.json", FileAccess.WRITE)
	var catalogue := []
	for item: Item in Items.all():
		if item.slot not in ["material","essence"] and not item.id.begins_with("F_") and not item.id.begins_with("P_"): continue
		catalogue.append({id=item.id,name=item.item_name,slot=item.slot,stats=Essences.stats(item.id),grade=Essences.grade(item.id)})
	output.store_string(JSON.stringify({checks=checks,failures=failures,bosses=_boss_report,enemies=_enemy_report,catalogue=catalogue}, "  "))
	print("Fellowship items: %d checks, %d failures; %d bosses" % [checks,failures,_boss_report.size()])
	get_tree().quit(0 if failures == 0 else 1)

func check_catalogue() -> void:
	for id: String in Materials.catalog().materials:
		var item := Items.make(id)
		check(item != null, "Catalogue item exists: " + id)
		if item == null: continue
		var limit := 16 if id.begins_with("M_") else 8
		check(item.stack_max == limit, "Stack max: " + id)
		check(item.bag_type() == "gray" and item.badge() == "", "Gray ingredient with no grade badge: " + id)
		if id.begins_with("M_"):
			check(item.slot == "material" and not item.is_consumable(), "Materials cannot be used: " + id)
		var stats := PlayerStats.new()
		for i in limit + 1: stats.give([Items.make(id)])
		check(stats.backpack[0].count == limit and stats.backpack[1].count == 1, "Stack then overflow: " + id)
		check(item.icon().get_width() == 8 and item.icon().get_height() == 8, "Native 8x8 icon: " + id)
		check(FileAccess.file_exists("res://items/textures/%s.pxo" % id), "Pixelorama source: " + id)
		check(not stats.fits(item, {kind="gear",key="weapon"}), "No ingredient equipment: " + id)
	check("Refinery" in Materials.used_in("M_wood") and "House upgrades" in Materials.used_in("M_wood"), "Catalogue recipe and house cost tooltip")
	check(Materials.used_in("E_ember") == "Used in: Alchemy", "Essence recipe tooltip")
	for id: String in Essences.all_ids():
		var item := Items.make(id)
		check(item != null and item.slot == "essence" and item.stack_max == 16 and item.bag_type() == "gray", "Essence item: " + id)
		check(not Essences.stats(id).is_empty(), "Infusion stats: " + id)
		check(Essences.grade(id) in range(1,6), "Valid Soulforge grade: " + id)
		check(Essences.infuse_cost(id) == int(Materials.catalog().essences.infuse_dots[Essences.grade(id)]), "Catalogue Dots cost: " + id)
		check(Essences.count_needed(id,99) == (1 if id.begins_with("EB_") else 2), "Saving floor and boss count: " + id)
		check(item.icon().get_width() == 8, "Essence artwork: " + id)
		var owner := PlayerStats.new()
		for i in 17: owner.give([Items.make(id)])
		check(owner.backpack[0].count == 16 and owner.backpack[1].count == 1, "Essence stacking: " + id)
		if id.begins_with("EB_"):
			var boss: BossDef = Essences.bosses()[id.trim_prefix("EB_")]
			_boss_report.append({id=boss.id,name=boss.enemy_name,hp=boss.hp,grade=Essences.grade(id),stats=Essences.stats(id),set=Items.BOSS_DIVINE_SET.get(boss.id, ""),role=Essences.ROLES.get(boss.id, [])})

func check_infusions() -> void:
	check(not Essences.is_essence("E_missing") and Essences.stats("EB_missing").is_empty(), "Unknown essences rejected")
	check(Essences.can_infuse(Items.make("story_clue"), "E_ember") != "", "Story infusion rejected")
	check(Essences.can_infuse(Items.make("key_hollow_throne"), "E_ember") != "", "Key infusion rejected")
	check(Essences.can_infuse(Items.make("M_wood"), "E_ember") != "", "Material infusion rejected")
	check(Essences.can_infuse(null, "E_ember") != "", "Empty infusion rejected")
	for slot: String in PlayerStats.GEAR_SLOTS:
		var id: String = {weapon="G3_bow",armor="G3_cloak",spell="G3_spell",bonus="G3_bonus_flame"}[slot]
		var item := Items.make(id)
		check(Essences.can_infuse(item, "E_ember") == "", "All gear slots infusable: " + slot)
		item.infusion = "E_fungal"
		var copy := item.duplicate(true) as Item
		check(copy.infusion == item.infusion, "Resource.duplicate preserves infusion: " + slot)
		var stats := PlayerStats.new()
		stats.gear[slot] = item
		var bound_hp := stats.gear_bonus("hp")
		var bound_regen := stats.gear_bonus("regeneration")
		item.infusion = ""
		check(bound_hp == stats.gear_bonus("hp") + 15 and bound_regen == stats.gear_bonus("regeneration") + 2, "Equipped infusion affects HP and regeneration: " + slot)
		item.infusion = "EB_blue_dragon"
		var fresh := PlayerStats.new()
		fresh.load_data(JSON.parse_string(JSON.stringify(stats.to_data())))
		check(fresh.gear[slot].infusion == item.infusion, "Character JSON save/load: " + slot)
		var wire := Net.decode_items(JSON.parse_string(JSON.stringify(Net.encode_items([item,null]))))
		check(wire[0].infusion == item.infusion and wire[1] == null, "Network round trip: " + slot)
		stats.gear[slot] = null
		stats.give([item])
		var packed := PlayerStats.new()
		packed.load_data(stats.to_data())
		check(packed.backpack[0].infusion == item.infusion, "Backpack save/load: " + slot)
		var bag := {items=[item],type="gray",viewer=0}
		var carrier := PlayerStats.new()
		carrier.bag_lookup = func(_id: int) -> Dictionary: return bag
		check(carrier.loot({kind="bag",bag=1,key=0}), "Infused gear can be picked up: " + slot)
		check(carrier.backpack[0].infusion == item.infusion, "Bag transfer preserves infusion: " + slot)
	var first := Items.make("M_wood")
	first.infusion = "E_ember"
	var second := Items.make("M_wood")
	second.infusion = "E_frost"
	var owner := PlayerStats.new()
	owner.give([first,second])
	check(owner.backpack[0].count == 1 and owner.backpack[1].count == 1, "Different bindings never merge")
	var stacked := Items.make("M_ore")
	stacked.count = 13
	check((stacked.duplicate(true) as Item).count == 13, "Resource.duplicate preserves stack count")
	var oversized := Items.make("M_ore")
	oversized.count = 35
	var gatherer := PlayerStats.new()
	check(gatherer.give([oversized]) == 1, "Oversized grants fit across stacks")
	check(gatherer.backpack[0].count == 16 and gatherer.backpack[1].count == 16 and gatherer.backpack[2].count == 3, "Oversized grants respect stack max")
	var legacy := PlayerStats._item_from({id="G3_bow",count=1})
	check(legacy.infusion == "", "Legacy saves remain uninfused")
	var invalid := Net.decode_items([{id="M_wood",count=999,inf="E_ember"}])[0] as Item
	check(invalid.count == 16 and invalid.infusion == "", "Decode rejects invalid ingredient infusion and caps stacks")

func check_ui() -> void:
	var tooltip := ItemTooltip.new()
	add_child(tooltip)
	var item := Items.make("D_cloak_theblue")
	item.infusion = "E_fungal"
	tooltip.show_item(item)
	check(tooltip._infusion_panel.visible and tooltip._set_panel.visible, "Infusion and Divine panels both visible")
	check(tooltip._infusion_panel.get_index() < tooltip._set_panel.get_index(), "Infusion panel above Divine set")
	tooltip.show_item(Items.make("M_wood"))
	check(not tooltip._infusion_panel.visible and "Used in:" in tooltip._text.text, "Material tooltip use line, no stale infusion")
	tooltip.show_item(Items.make("E_ember"))
	check("Infuses" in tooltip._text.text and "Soulforge grade" in tooltip._text.text and "Used in: Alchemy" in tooltip._text.text, "Essence tooltip details")
	tooltip.queue_free()

func check_potion_helpers() -> void:
	# Check the helper independently so failures in the consumption hook are distinguishable.
	for id: String in BrewedPotions.DEFINITIONS:
		var def: Dictionary = BrewedPotions.DEFINITIONS[id]
		var stats := PlayerStats.new()
		check(BrewedPotions.apply(stats,id), "Brew helper accepts recipe: " + id)
		check(stats.buffs.has_effect(str(def.effect)), "Helper applies canonical timed status: " + id)
		var mirrored := StatusEffects.new()
		mirrored.replace_wire(stats.buffs.wire())
		check(mirrored.has_effect(str(def.effect)), "Helper status mirrors over network: " + id)
		if id == "P_might":
			check(is_equal_approx(stats.modifier("damage"), .15), "Helper grants actual damage modifier")
			var restored := PlayerStats.new()
			restored.load_data(JSON.parse_string(JSON.stringify(stats.to_data())))
			check(is_equal_approx(restored.modifier("damage"), .15), "Timed damage source survives character transfer")
		if id == "P_fortune": check(is_equal_approx(float(stats.loot_modifiers().consumable), .1), "Helper feeds existing loot luck")
		if id == "P_pet": check(is_equal_approx(stats.buffs.additive("pet_xp",0), .5), "Helper retains pet XP fraction")
		if id == "P_swift": check(stats.total("speed") == stats.stat_base("speed") + stats.gear_bonus("speed") + 5, "Helper changes movement stat")
		if id == "P_ward": check(stats.total("defense") == stats.stat_base("defense") + stats.gear_bonus("defense") + 5, "Helper changes mitigation stat")

func check_potions() -> void:
	for id: String in BrewedPotions.DEFINITIONS:
		var def: Dictionary = BrewedPotions.DEFINITIONS[id]
		var stats := PlayerStats.new()
		var potion := Items.make(id)
		stats.quick[0] = potion
		check(stats.fits(potion, {kind="quick",key=0}), "Brew fits quickslot: " + id)
		check(stats.use({kind="quick",key=0}), "Brew can be consumed: " + id)
		check(stats.buffs.has_effect(str(def.effect)), "Brew applies effect through use: " + id)
		if stats.buffs.has_effect(str(def.effect)):
			var effect: Dictionary = stats.buffs.entries[str(def.effect)]
			check(is_equal_approx(float(effect.duration), float(def.duration)), "Brew duration: " + id)
			var mirrored := StatusEffects.new()
			mirrored.replace_wire(stats.buffs.wire())
			check(mirrored.has_effect(str(def.effect)), "Brew mirrors over network: " + id)
		if id == "P_might": check(is_equal_approx(stats.modifier("damage"), .15), "Might applies to actual damage modifier")
		if id == "P_fortune": check(is_equal_approx(float(stats.loot_modifiers().consumable), .1), "Fortune uses existing loot modifier")
		if id == "P_regen": check(is_equal_approx(stats.buffs.multiplier("regeneration"),1.5), "Mending regeneration rate")
		if id == "P_focus": check(is_equal_approx(stats.buffs.multiplier("mana_regeneration"),1.5), "Focus regeneration rate")
		if id == "P_pet": check(is_equal_approx(stats.buffs.additive("pet_xp",0),.5), "Pet XP hook amount")

func check_loot() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 572981
	for id: String in Enemies.all_ids():
		var def := Enemies.get_def(id)
		check(Essences.family(id) in Materials.catalog().essences.families, "Every enemy has a valid family: " + id)
		if def is BossDef:
			check(Items.exists("EB_" + id), "Every BossDef has an essence: " + id)
			for kill in 4:
				var dropped := 0
				for bag: Dictionary in Loot.roll(def,{1:def.hp*.55,2:def.hp*.45},rng):
					for item: Item in bag.items:
						if item.id == "EB_" + id:
							dropped += item.count
							check(bag.type == "gray" and bag.viewer == GameServer.PUBLIC, "Boss essence stays shared gray: " + id)
				check(dropped == 1, "Exactly one boss essence per kill, regardless of contributors: " + id)
		elif def.xp <= 0 or def.loot.is_empty():
			var gathering: Array[Dictionary] = []
			Loot._fellowship_drops(gathering,def,rng)
			check(gathering.is_empty(), "Encounter support cannot farm ingredients: " + id)
		else:
			_enemy_report.append({id=id,name=def.enemy_name,family=Essences.family(id),habitat=Essences.habitat(id),beast=Essences.is_beast(id)})
	for dungeon: String in Dungeons.DEFINITIONS:
		var record: Dictionary = Dungeons.DEFINITIONS[dungeon]
		for id: String in record.get("low_enemies", []) + record.get("mid_enemies", []):
			check(Essences.family(id) == Essences.DUNGEONS[dungeon], "Dungeon family consistent: " + dungeon + "/" + id)
	var material_kills := 0
	var essence_kills := 0
	var units := 0
	for kill in 1500:
		var saw_material := false
		var saw_essence := false
		for bag: Dictionary in Loot.roll(Enemies.get_def("goblin"), {1:75},rng):
			for item: Item in bag.items:
				if item.slot == "material":
					saw_material = true
					units += item.count
					check(item.id in ["M_wood","M_herb","M_mushroom","M_seed","M_fragment"], "Woods gathers raw local materials")
				if item.slot == "essence": saw_essence = true
				if item.slot in ["material","essence"]:
					check(bag.type == "gray" and bag.viewer == GameServer.PUBLIC and item.count in range(1,4), "Gathering count and public gray bag")
				check(not item.id.begins_with("P_"), "House brews never drop")
		if saw_material: material_kills += 1
		if saw_essence: essence_kills += 1
	check(material_kills > 300 and material_kills < 450, "Material drop frequency near 25%")
	check(essence_kills > 410 and essence_kills < 590, "Lesser essence frequency near one third")
	print("1500 goblin kills: materials on %d kills (%d units), essences on %d kills" % [material_kills,units,essence_kills])
