class_name Essences
extends RefCounted
## One family per enemy definition; dungeon membership takes precedence over fauna.
const LESSER := {
	"fungal":{"hp":15,"regeneration":2}, "verdant":{"hp":15,"speed":1}, "ember":{"attack":2},
	"frost":{"defense":2,"speed":1}, "tide":{"mp":15,"magic":1}, "sand":{"dexterity":2},
	"shadow":{"dexterity":1,"speed":1}, "storm":{"magic":2,"dexterity":1}, "stone":{"defense":2,"hp":10},
	"holy":{"regeneration":2,"mp":10}, "void": {"magic":2,"mp":10}, "astral":{"magic":2,"speed":1},
	"bone":{"defense":1,"hp":15}, "beast":{"attack":1,"speed":1}
}
const COLORS := {"fungal":"81dec2","verdant":"8ad65a","ember":"ff853a","frost":"a2e8ff","tide":"55c7e9",
	"sand":"eac57b","shadow":"a779d5","storm":"8bafff","stone":"a4b5b8","holy":"fff0ae","void": "c686ef",
	"astral":"bca8ff","bone":"ded4b6","beast":"c79565"}
const DUNGEONS := {
	"theory_of_everything":"void","goblins_cave":"verdant","sunken_court":"sand","cinder_depths":"ember",
	"cinder_depths_encore":"ember","azure_grotto":"tide","drowned_spire":"tide","sporewomb":"fungal",
	"saltbone_wreck":"tide","jade_ziggurat":"verdant","afterlife":"shadow","rimewake_barrow":"frost",
	"glass_labyrinth":"astral","unlit_cathedral":"holy","starless_sepulchre":"void","reliquary":"shadow",
	"hollow_heart":"holy","moonhollow":"shadow","thornhall":"ember","sundered_throne":"stone","lion_temple":"sand","lost_vaults":"void"
}
const BIOMES := {Biomes.BEACH:"tide",Biomes.WOODS:"verdant",Biomes.JUNGLE:"verdant",Biomes.DESERT:"sand",
	Biomes.DOOM:"ember",Biomes.FOSEN:"frost",Biomes.BLUELAY:"tide",Biomes.DEEP_DESERT:"sand",
	Biomes.DEEP_DARK:"shadow",Biomes.MOONMOOR:"astral",Biomes.EMBERLEAF:"ember",Biomes.SHATTERPEAKS:"stone",
	Biomes.GOLDSTEPPE:"beast",Biomes.PALE_RUINS:"bone"}
const PLANETS := {"verdance":"verdant","rosamund":"verdant","amberfall":"sand","tidewell":"tide","shardheart":"astral",
	"hollowmoon":"shadow","mawgrave":"fungal","pale_eye":"storm"}
const HABITATS := {"fungal":"swamp","verdant":"woods","ember":"caves","frost":"frozen","tide":"shore","sand":"desert",
	"shadow":"dark","storm":"caves","stone":"caves","holy":"dark","void": "dark","astral":"caves","bone":"dark","beast":"woods"}
# Bosses without a Divine set follow their encounter's physical or magical role.
# Stat units: hp is eight, mp five; the top budget is roughly half a G8 bonus item.
const ROLES := {
	"mad_farmer":["speed","dexterity"],"castle_knight":["defense","hp"],"castle_champion":["attack","defense"],
	"ysolde":["hp","regeneration"],"orsolt":["magic","mp"],"aurik":["dexterity","attack"],
	"ilvane":["magic","mp"],"brannoc":["defense","attack"],"veyl":["magic","hp"],
	"azuryth":["magic","mp"],"hrimgard":["defense","hp"],"morthax":["attack","defense"],
	"sekhara":["defense","hp"],"noctra":["dexterity","speed"],"howlmother":["speed","attack"],
	"wickerfell":["attack","regeneration"],"kaldrith":["defense","hp"],"asharu":["attack","speed"],"aldamar":["magic","defense"],
	"vesperine":["magic","mp"],"malverne":["attack","regeneration"],"ostrael":["defense","hp"],
	"ankhara":["dexterity","speed"],"nhul":["magic","mp"]
}
static var _bosses: Dictionary = {}
static var _stats_cache: Dictionary = {}
static var _families: Dictionary = {}
static var _habitats: Dictionary = {}
static var _dungeon_members: Dictionary = {}

static func bosses() -> Dictionary:
	if _bosses.is_empty():
		for id: String in Enemies.all_ids():
			var def := Enemies.get_def(id)
			if def is BossDef: _bosses[id] = def
	return _bosses

static func all_ids() -> Array[String]:
	var ids: Array[String] = []
	for family: String in Materials.catalog().essences.families: ids.append("E_" + family)
	for id: String in bosses(): ids.append("EB_" + id)
	return ids

static func is_essence(id: String) -> bool:
	if id.begins_with("EB_"): return bosses().has(id.trim_prefix("EB_"))
	return id.begins_with("E_") and id.trim_prefix("E_") in Materials.catalog().essences.families

static func grade(id: String) -> int:
	if not is_essence(id): return 0
	if not id.begins_with("EB_"):
		return 2 if id in ["E_holy","E_void","E_astral","E_storm"] else 1
	var def: BossDef = bosses()[id.trim_prefix("EB_")]
	var rating := int(Loot.BOSS_GRADES.get(def.id, 0))
	if rating == 0:
		rating = 4 if def.hp < 18000 else 5 if def.hp < 28000 else 6 if def.hp < 40000 else 7 if def.hp < 60000 else 8 if def.hp < 80000 else 9 if def.hp < 120000 else 10
	return clampi(ceili(float(rating) / 2.0), 1, 5)

static func stats(id: String) -> Dictionary:
	if not is_essence(id): return {}
	if not id.begins_with("EB_"): return LESSER.get(id.trim_prefix("E_"), {}).duplicate()
	if _stats_cache.has(id): return _stats_cache[id].duplicate()
	var boss_id := id.trim_prefix("EB_")
	var set_name: String = Items.BOSS_DIVINE_SET.get(boss_id, "")
	var preferred: Array = ROLES.get(boss_id, ["attack","hp"])
	if set_name != "":
		var weights := {}
		for stage: Dictionary in DivineSetBonuses.definitions().get(set_name, {}).get("stages", []):
			for stat: String in stage.bonuses:
				var unit := 8.0 if stat == "hp" else 5.0 if stat == "mp" else 1.0
				weights[stat] = float(weights.get(stat,0.0)) + float(stage.bonuses[stat]) / unit
		preferred = weights.keys()
		preferred.sort_custom(func(a: String,b: String) -> bool:
			return float(weights[a]) > float(weights[b]) if weights[a] != weights[b] else a < b)
	var power := grade(id)
	var out := {}
	for i in mini(2, preferred.size()):
		var stat: String = preferred[i]
		var points := mini(4, power + 1) if i == 0 else maxi(1, floori(power / 2.0))
		if stat == "attack": points = mini(points, 3)
		out[stat] = points * (8 if stat == "hp" else 5 if stat == "mp" else 1)
	_stats_cache[id] = out
	return out.duplicate()

static func count_needed(id: String, saving := 0) -> int:
	if not is_essence(id): return 0
	var rules: Dictionary = Materials.catalog().essences
	return int(rules.boss_count) if id.begins_with("EB_") else maxi(2, int(rules.lesser_count) - maxi(0, saving))

static func infuse_cost(id: String) -> int:
	return int(Materials.catalog().essences.infuse_dots[grade(id)]) if is_essence(id) else 0

static func can_infuse(item: Item, essence_id: String) -> String:
	if item == null: return "Choose an item."
	if item.is_story(): return "Story items cannot be infused."
	if item.is_key(): return "Keys cannot be infused."
	if not item.slot in ["weapon","armor","spell","bonus"]: return "Choose a weapon, armor, spell or bonus item."
	if not is_essence(essence_id): return "Choose an essence."
	return ""

static func family_color(id: String) -> Color:
	if id.begins_with("EB_") and bosses().has(id.trim_prefix("EB_")):
		return (bosses()[id.trim_prefix("EB_")] as BossDef).burst_color
	return Color(str(COLORS.get(id.trim_prefix("E_"), "a8dd79")))

static func item_name(id: String) -> String:
	if id == "EB_mother_mycora": return "Sporeheart Essence"
	if id.begins_with("EB_") and bosses().has(id.trim_prefix("EB_")):
		return str(bosses()[id.trim_prefix("EB_")].enemy_name) + " Essence"
	return id.trim_prefix("E_").capitalize() + " Essence"

static func all() -> Array[Item]:
	var out: Array[Item] = []
	for id: String in all_ids():
		var item := Item.new()
		item.id = id
		item.item_name = item_name(id)
		item.slot = "essence"
		item.kind = "Boss essence" if id.begins_with("EB_") else "Lesser essence"
		item.stack_max = 16
		item.drop_bag = "gray"
		item.lore = "A living echo, waiting to be bound into gear at the Soulforge."
		out.append(item)
	return out

static func _add_dungeon(record: Dictionary, family: String, habitat_name: String) -> void:
	var members: Array = record.get("low_enemies", []) + record.get("mid_enemies", [])
	members.append(record.get("boss", ""))
	members.append(record.get("miniboss", ""))
	for id: String in members:
		if id == "": continue
		_families[id] = family
		_habitats[id] = habitat_name
		_dungeon_members[id] = true
	for wing: Dictionary in record.get("wings", []): _add_dungeon(wing, family, habitat_name)

static func _build_families() -> void:
	if not _families.is_empty(): return
	for biome_id: int in BIOMES:
		var biome := Biomes.get_biome(biome_id)
		for entry: Dictionary in biome.enemy_packs:
			var pack := Enemies.pack(str(entry.pack))
			var members: Array = pack.get("members", []).duplicate()
			if pack.has("leader"): members.append(pack.leader)
			for member: Dictionary in members:
				var id := str(member.enemy)
				_families[id] = BIOMES[biome_id]
				_habitats[id] = "caves" if biome_id == Biomes.SHATTERPEAKS else "desert" if biome_id == Biomes.GOLDSTEPPE else "swamp" if biome_id == Biomes.MOONMOOR else HABITATS[_families[id]]
	for id: String in SpaceEnemies.CAST:
		_families[id] = PLANETS.get(str(SpaceEnemies.CAST[id][1]), "astral")
	for id: String in Dungeons.DEFINITIONS:
		var family: String = DUNGEONS.get(id, "shadow")
		_add_dungeon(Dungeons.DEFINITIONS[id], family, "caves" if id == "goblins_cave" else HABITATS[family])
	# Woods has two families: mushroom fauna are fungal, other inhabitants verdant.
	for id: String in ["sporeback","capling","moss_glimmer"]:
		if not _dungeon_members.has(id): _families[id] = "fungal"
	for id: String in ["goblin_treasure"]:
		_families[id] = "verdant"
		_habitats[id] = "caves"
	for id: String in ["thornmaw_bloom", "mad_farmer"]: _families[id] = "verdant"
	_families.vharok = "ember"
	_families.rimeheart_prism = "frost"
	_families.scarab_regent = "sand"
	_families.veil_herald = "astral"
	for id: String in ["blue_genie", "spire_keeper", "blue_dragon"]: _families[id] = "tide"
	for id: String in ["dragonling_red", "dragonling_gold", "dragonling_purple", "dragonling_pink", "dragonling_cyan", "dragonling_blue"]: _families[id] = "verdant"
	for id: String in ["ash_footman", "ember_archer", "cinder_hound", "march_standard"]: _families[id] = "ember"
	for id: String in BiomeLords.LORDS:
		var biome_id := int(BiomeLords.LORDS[id].biome)
		_families[id] = BIOMES[biome_id]
		_habitats[id] = "swamp" if biome_id == Biomes.MOONMOOR else "desert" if biome_id == Biomes.GOLDSTEPPE else HABITATS[_families[id]]
	for id: String in PlanetBosses.BOSSES: _families[id] = PLANETS[str(PlanetBosses.BOSSES[id][1])]
	for id: String in ["spirit_brown","spirit_blue","spirit_purple","star","genie_brown","genie_blue","genie_purple"]:
		_families[id] = "astral"

static func family(enemy_id: String) -> String:
	_build_families()
	if _families.has(enemy_id): return str(_families[enemy_id])
	if enemy_id.begins_with("castle_") or enemy_id == "hollow_king": return "bone"
	if is_beast(enemy_id): return "beast"
	return "shadow"

static func habitat(enemy_id: String) -> String:
	_build_families()
	return str(_habitats.get(enemy_id, HABITATS[family(enemy_id)]))

static func is_beast(id: String) -> bool:
	for word: String in ["wolf","fox","hound","hare","boar","ram","rhino","lion","lizard","jackal","scorpion","bat","beetle","crab","mantis","tortoise","hopper","drake","vulture","owl"]:
		if word in id: return true
	return false
