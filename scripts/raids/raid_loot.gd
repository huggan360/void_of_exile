class_name RaidLoot
extends RefCounted
## What a raid chest holds (docs/RAIDS.md). Mostly essences and the place's own
## material, sometimes gear, pet food, potions and keys. Hoards hold 5 or 6 things
## and are where the best of it lives. Rolled by the server when a chest opens.

## Small chests by rarity, then hoards. [bag type, chance, items min, items max]
const CACHES := [["cache", 0.62, 2, 3], ["cache_silver", 0.29, 3, 4], ["cache_gilded", 0.09, 4, 5]]
const HOARDS := [["hoard", 0.62, 5, 5], ["hoard_royal", 0.29, 5, 6], ["hoard_ancient", 0.09, 6, 6]]
## Each place's essence families and exclusive material.
const PLACES := {
	raid_manor = {families = ["shadow", "holy", "verdant"], material = "M_spectral_silk"},
	raid_maze = {families = ["verdant", "beast", "fungal"], material = "M_whisperwood"},
	raid_fortress = {families = ["frost", "stone", "bone"], material = "M_runeforged_steel"},
	raid_catacombs = {families = ["bone", "shadow", "void"], material = "M_ancient_bone"},
	raid_observatory = {families = ["astral", "storm", "void"], material = "M_astral_shard"},
}
const RARE_MATERIALS := ["M_gem", "M_fragment", "M_seed", "M_prism", "M_arcane", "M_moonpetal"]
const POTIONS := ["P_regen", "P_focus", "P_swift", "P_pet", "P_might", "P_ward", "P_fortune"]


## A chest's bag type: `hoard` for the big ones.
static func roll_type(hoard: bool, rng: RandomNumberGenerator) -> String:
	var table: Array = HOARDS if hoard else CACHES
	var r := rng.randf()
	for row: Array in table:
		r -= float(row[1])
		if r <= 0.0: return row[0]
	return table[0][0]


static func is_hoard(bag_type: String) -> bool:
	return bag_type.begins_with("hoard")


## 0 plain, 1 silver/royal, 2 gilded/ancient.
static func grade(bag_type: String) -> int:
	if bag_type.ends_with("gilded") or bag_type.ends_with("ancient"): return 2
	if bag_type.ends_with("silver") or bag_type.ends_with("royal"): return 1
	return 0


static func roll(dungeon: String, bag_type: String, rng: RandomNumberGenerator) -> Array:
	var definition := Dungeons.definition(dungeon)
	var place: Dictionary = PLACES.get(dungeon, PLACES.raid_manor)
	var tier := int(definition.get("common_tier", 4))
	var hoard := is_hoard(bag_type)
	var level := grade(bag_type) + (2 if hoard else 0)  # 0..4
	var count := 2
	for row: Array in HOARDS + CACHES:
		if row[0] == bag_type: count = rng.randi_range(int(row[2]), int(row[3]))
	var items: Array = []
	# Always something to show for it: an essence stack and, from silver up, the place's material.
	_add(items, _essence(place, rng, 2 + level * 2))
	if level >= 1: _add(items, _stack(str(place.material), rng.randi_range(1, 1 + level)))
	if hoard: _add(items, _boss_essence(place, rng, 1 + grade(bag_type)))
	var tries := 0
	while items.size() < count and tries < 60:
		tries += 1
		var r := rng.randf()
		var gear := 0.12 + level * 0.07
		if r < gear:
			var item := Items.from_pool({tier = clampi(tier - 1 + (rng.randi_range(0, 1) if hoard else 0) + int(level >= 3), 1, 8)}, rng)
			_add(items, item)
		elif r < gear + 0.24: _add(items, _essence(place, rng, 2 + level))
		elif r < gear + 0.36: _add(items, _stack(RARE_MATERIALS[rng.randi() % RARE_MATERIALS.size()], rng.randi_range(1, 2 + level)))
		elif r < gear + 0.46: _add(items, _stack("F_pet_feast" if rng.randf() < 0.25 + level * 0.1 else "F_pet_treat", rng.randi_range(1, 2 + level)))
		elif r < gear + 0.54: _add(items, _stack(POTIONS[rng.randi() % POTIONS.size()], 1))
		elif r < gear + 0.60: _add(items, _stack(str(place.material), rng.randi_range(1, 2)))
		elif r < gear + 0.64 + level * 0.02: _add(items, Items.make("hoard_key"))
		elif r < gear + 0.68 + level * 0.02: _add(items, Items.make("pet_egg"))
		elif level >= 2 and r < gear + 0.74: _add(items, Items.stat_elixir(Items.STAT_ELIXIRS.keys()[rng.randi() % Items.STAT_ELIXIRS.size()]))
		else: _add(items, _essence(place, rng, 1 + level))
	# The ancient hoard's crown: a legendary now and then, a divine piece very rarely.
	if bag_type == "hoard_ancient" or (hoard and rng.randf() < 0.05):
		var pick := rng.randf()
		if pick < 0.08:
			var divine := Items.divine()
			if not divine.is_empty(): items[items.size() - 1] = divine[rng.randi() % divine.size()].duplicate(true)
		elif pick < 0.45:
			var legendary := Items.legendary()
			if not legendary.is_empty(): items[items.size() - 1] = legendary[rng.randi() % legendary.size()].duplicate(true)
	return items


## Adds a found thing, onto a stack of the same when it fits.
static func _add(items: Array, item: Item) -> void:
	if item == null: return
	for other: Item in items:
		if other.id == item.id and other.stack_max > 1 and other.count + item.count <= other.stack_max:
			other.count += item.count
			return
	items.append(item)


static func _stack(id: String, count: int) -> Item:
	var item := Items.make(id)
	if item == null: return null
	item.count = clampi(count, 1, maxi(1, item.stack_max))
	return item


static func _essence(place: Dictionary, rng: RandomNumberGenerator, count: int) -> Item:
	var families: Array = place.families
	return _stack("E_" + str(families[rng.randi() % families.size()]), count)


## A boss essence of one of the place's families (any boss if none matches).
static func _boss_essence(place: Dictionary, rng: RandomNumberGenerator, count: int) -> Item:
	var mine: Array = []
	var all: Array = []
	for id: String in Essences.bosses():
		if not Items.exists("EB_" + id): continue
		all.append(id)
		if Essences.family(id) in place.families: mine.append(id)
	var pool := mine if not mine.is_empty() else all
	if pool.is_empty(): return _essence(place, rng, count * 3)
	return _stack("EB_" + str(pool[rng.randi() % pool.size()]), count)


## How rare a found thing feels: 0 common, 1 fine, 2 rare, 3 epic, 4 legendary.
## Picks the reveal's colour and sound (ChestReveal).
static func rarity(item: Item) -> int:
	if item == null: return 0
	if item.is_divine() or item.is_legendary() or item.is_artifact(): return 4
	if item.id.begins_with("EB_") or item.id.begins_with("elixir_of_") or item.id in ["hoard_key", "pet_egg"]: return 3
	if item.id in ["M_spectral_silk", "M_whisperwood", "M_runeforged_steel", "M_ancient_bone", "M_astral_shard"]: return 2
	var bag := item.bag_type()
	if bag in ["purple"]: return 3
	if bag in ["red", "blue"]: return 2
	if bag == "green" or item.id.begins_with("P_") or item.id == "F_pet_feast" or item.id in RARE_MATERIALS: return 1
	return 0


const RARITY_COLORS := [Color("c8ccd4"), Color("7fd36a"), Color("5aa8ff"), Color("b47aff"), Color("ffc84a")]
const RARITY_SOUNDS := ["raid.reveal_common", "raid.reveal_fine", "raid.reveal_rare", "raid.reveal_epic", "raid.reveal_legendary"]
