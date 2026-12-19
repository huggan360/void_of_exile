class_name Materials
extends RefCounted
## Shared catalogue access without owning or modifying fellowship code.
const NAMES := {
	M_herb="Meadow Herb", M_mushroom="Glowcap", M_wood="Enchanted Wood", M_ore="Iron Ore",
	M_crystal="Mana Crystal", M_gem="Rough Gem", M_bone="Bone Shard", M_hide="Beast Hide",
	M_dust="Magic Dust", M_seed="Rare Seed", M_fragment="Ancient Fragment", M_plank="Lacquered Plank",
	M_ingot="Iron Ingot", M_prism="Cut Prism", M_arcane="Arcane Dust", M_leather="Tanned Leather",
	M_moonpetal="Moonpetal", M_spectral_silk="Spectral Silk", M_whisperwood="Whisperwood",
	M_runeforged_steel="Runeforged Steel", M_ancient_bone="Ancient Bone Dust", M_astral_shard="Astral Shard",
	F_pet_treat="Pet Treat", F_pet_feast="Pet Feast"
}
const LORE := {
	M_herb="A fragrant sprig holding the warmth of the meadow.", M_mushroom="A luminous cap gathered beneath the roots.",
	M_wood="Old timber with a little green magic in its grain.", M_ore="Heavy iron waiting for the refinery's fire.",
	M_crystal="A pale crystal humming with sleeping mana.", M_gem="An uncut stone with a bright heart.",
	M_bone="A weathered shard, still strong enough to shape.", M_hide="A tough pelt salvaged from a wild creature.",
	M_dust="A pinch of magic left behind when a spell fades.", M_seed="A stubborn seed that thrives in a fellowship greenhouse.",
	M_fragment="A broken rune from a forgotten age.", M_plank="Enchanted timber planed and sealed for a lasting home.",
	M_ingot="Refined iron, ready for a builder's hammer.", M_prism="A carefully cut focus that gathers scattered light.",
	M_arcane="Refined dust whose sparks refuse to settle.", M_leather="Supple hide prepared for straps and furnishings.",
	M_moonpetal="A greenhouse flower that opens only in silver light.", M_spectral_silk="Thread carried out of places where shadows weave.",
	M_whisperwood="Rare timber that remembers the voices of the lost.", M_runeforged_steel="Steel tempered in ancient runic fire.",
	M_ancient_bone="The pale remains of something older than the kingdoms.", M_astral_shard="A sliver of the distant sky made solid.",
	F_pet_treat="A small reward saved for a faithful companion.", F_pet_feast="A hearty meal prepared for a treasured companion."
}
const POOLS := {
	woods={M_wood=5.0,M_herb=4.0,M_mushroom=2.0}, caves={M_ore=5.0,M_crystal=3.0,M_gem=1.0},
	desert={M_gem=3.0,M_bone=4.0,M_dust=3.0}, frozen={M_crystal=5.0,M_ore=4.0},
	swamp={M_mushroom=5.0,M_herb=4.0,M_seed=0.3}, dark={M_bone=5.0,M_dust=5.0},
	shore={M_herb=3.0,M_crystal=3.0,M_gem=1.0}
}

static func catalog() -> Dictionary:
	return FellowshipCatalog.data()

static func all() -> Array[Item]:
	var out: Array[Item] = []
	for id: String in catalog().get("materials", {}):
		if id.begins_with("P_"): continue
		if not id.begins_with("M_") and not id.begins_with("F_"): continue
		var item := Item.new()
		item.id = id
		item.item_name = NAMES.get(id, id.trim_prefix("M_").capitalize())
		item.slot = "consumable" if id.begins_with("F_") else "material"
		item.kind = "Pet food" if item.slot == "consumable" else "Crafting material"
		item.stack_max = 8 if item.slot == "consumable" else 16
		item.drop_bag = "gray"
		item.lore = LORE.get(id, "A rare ingredient for fellowship crafts.")
		if PetDefs.YARD_FOOD.has(id):
			var bites := int(PetDefs.YARD_FOOD[id])
			item.abilities = PackedStringArray(["Feed power: %d bites (%d pet XP)" % [bites, bites * PetDefs.BITE_XP],
				"Feed it at your Pet Yard"])
		out.append(item)
	return out

static func used_in(id: String) -> String:
	var names := PackedStringArray()
	for recipe: Dictionary in catalog().get("recipes", {}).values():
		if not recipe.get("inputs", {}).has(id): continue
		var facility: String = FellowshipCatalog.FACILITY_NAMES.get(str(recipe.facility), str(recipe.facility).capitalize())
		if not facility in names: names.append(facility)
	var house := false
	for tier: Dictionary in catalog().get("tiers", []):
		if tier.get("cost", {}).get("items", {}).has(id): house = true
	for construction: Dictionary in catalog().get("constructions", {}).values():
		for level: Dictionary in construction.get("levels", []):
			if level.get("cost", {}).get("items", {}).has(id): house = true
	if house: names.append("House upgrades")
	return "Used in: " + ", ".join(names) if not names.is_empty() else "Used in: No recipes yet" if id.begins_with("M_") else ""

static func drop_pool(def: EnemyDef) -> Dictionary:
	var pool: Dictionary = POOLS.get(Essences.habitat(def.id), POOLS.woods).duplicate()
	if Essences.is_beast(def.id): pool.M_hide = 7.0
	# Seeds and fragments remain a small fraction of normal raw gathering.
	pool.M_seed = 1.0 if def is BossDef or def.is_god else 0.06
	pool.M_fragment = 0.5 if def is BossDef or def.is_god else 0.02
	return pool

static func roll(def: EnemyDef, rng: RandomNumberGenerator) -> Item:
	if rng.randf() >= 0.25: return null
	var pool := drop_pool(def)
	var weight := 0.0
	for value: float in pool.values(): weight += value
	var pick := rng.randf() * weight
	for id: String in pool:
		pick -= float(pool[id])
		if pick > 0.0: continue
		var item := Items.make(id)
		item.count = rng.randi_range(1, 3)
		return item
	return null
