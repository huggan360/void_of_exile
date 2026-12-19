class_name Exchanges
extends RefCounted
## Trading folk (docs/NPCS.md): you give them things (and sometimes Dots), they give you
## something back. Each trade is a row: {id, give: [[item id, count]], cost (Dots), get:
## [[item id, count]], dots (Dots you get)}. TradePanel shows the rows, TradeServer
## checks and makes the trade.
##
## The Hunter's six bounties change every hour (UTC, by the account service's clock):
## both the game server and the client roll them from the hour, so every server shows
## the same board. Most rows elsewhere are fixed; the Distiller's and the Keymaster's
## boss essences turn with the hour too.

const NPCS := {
	hunter = {name = "Hunter Vael", title = "Bounties, new every hour", model = "npc_traveler", color = "c8a070",
		hello = ["Six bounties on the board. They change on the hour.", "Bring me what's asked, take what's offered.",
			"Good hunting pays. Very good hunting pays very well."]},
	butcher = {name = "Butcher Grete", title = "Essences by the stack", model = "npc_baker", color = "e88a7a",
		hello = ["Everything that falls leaves something behind. I sell it by the stack.", "Hides and bones? I'll take them.",
			"Fresh essence, cut to order."]},
	distiller = {name = "The Distiller", title = "Lesser essences into boss essence", model = "npc_gardener", color = "b8a0ff",
		hello = ["Twelve of the lesser kind make one of the great.", "Same family in, same family out.",
			"The still never sleeps down here."]},
	keymaster = {name = "Keymaster Odila", title = "Hoard Keys", model = "npc_registrar", color = "ffc84a",
		hello = ["One key fits every hoard. It isn't cheap. It is worth it.", "Keys for Dots, or for the right essences.",
			"Mind the wards before you turn it."]},
	delver = {name = "Old Hesk", title = "Raid materials traded", model = "npc_villager", color = "9ad8c8",
		hello = ["I've been in all five. Came out of four of them twice.", "Silk for wood, steel for bone. Three for one.",
			"Snuff the candles first. Trust me."]},
}
const HOUR := 3600.0
const KEY_PRICE := 2400
const KEY_BUNDLE := [3, 6400]
const ESSENCE_STACK := [8, 180]  # Butcher: eight lesser essences for Dots
const DISTILL := 12
const RAID_MATERIALS := ["M_spectral_silk", "M_whisperwood", "M_runeforged_steel", "M_ancient_bone", "M_astral_shard"]

static var _boss_cache := {}


static func families() -> Array:
	var out: Array = Essences.LESSER.keys()
	out.sort()
	return out


## The hour a board belongs to (account service clock on clients, the system clock on servers).
static func hour_now() -> int:
	var t := Shops.now() if Net.is_client() and not Shops.state.is_empty() else Time.get_unix_time_from_system()
	return floori(t / HOUR)


static func seconds_left() -> int:
	var t := Shops.now() if Net.is_client() and not Shops.state.is_empty() else Time.get_unix_time_from_system()
	return int(HOUR - fmod(t, HOUR))


## Boss essences of a family that exist as items, sorted.
static func bosses_of(family: String) -> Array:
	if _boss_cache.has(family): return _boss_cache[family]
	var out: Array = []
	for id: String in Essences.bosses():
		if Essences.family(id) == family and Items.exists("EB_" + id): out.append(id)
	out.sort()
	_boss_cache[family] = out
	return out


static func _all_bosses() -> Array:
	var out: Array = []
	for f: String in families(): out.append_array(bosses_of(f))
	return out


static func _rng(npc: String, hour: int, salt := 0) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = ("exchange:%s:%d:%d" % [npc, hour, salt]).hash()
	return rng


## Every row the NPC offers in `hour`.
static func offers(npc: String, hour: int) -> Array:
	match npc:
		"hunter": return _hunter(hour)
		"butcher": return _butcher()
		"distiller": return _distiller(hour)
		"keymaster": return _keymaster(hour)
		"delver": return _delver()
	return []


static func offer(npc: String, hour: int, id: String) -> Dictionary:
	for o: Dictionary in offers(npc, hour):
		if str(o.id) == id: return o
	return {}


static func _hunter(hour: int) -> Array:
	var out: Array = []
	var templates := ["pelts", "bundle", "keys", "gear", "trophy", "feast", "essence_dots", "materials", "divine"]
	var weights := [3.0, 2.0, 2.0, 2.0, 1.0, 1.2, 2.0, 1.0, 0.25]
	var bosses := _all_bosses()
	var fams := families()
	var used := {}
	for slot in 6:
		var rng := _rng("hunter", hour, slot)
		var pick := ""
		for attempt in 8:
			var total := 0.0
			for w: float in weights: total += w
			var r := rng.randf() * total
			for i in templates.size():
				r -= weights[i]
				if r <= 0.0:
					pick = templates[i]
					break
			if not used.has(pick) or pick in ["bundle", "essence_dots"]: break
		used[pick] = true
		var fam: String = fams[rng.randi() % fams.size()]
		var boss: String = bosses[rng.randi() % bosses.size()] if not bosses.is_empty() else ""
		var row := {id = "h%d_%s" % [slot, pick], give = [], cost = 0, get = [], dots = 0}
		match pick:
			"pelts":
				row.give = [["M_hide", 4 + rng.randi() % 4], ["M_bone", 3 + rng.randi() % 4]]
				row.dots = 300 + 50 * (rng.randi() % 7)
			"bundle":
				var mine := bosses_of(fam)
				if mine.is_empty(): mine = bosses
				row.give = [["E_" + fam, 20 + 4 * (rng.randi() % 3)]]
				row.get = [["EB_" + str(mine[rng.randi() % mine.size()]), 2]]
			"keys":
				var other: String = bosses[rng.randi() % bosses.size()]
				row.give = [["EB_" + boss, 3], ["EB_" + other, 3]] if other != boss else [["EB_" + boss, 6]]
				row.get = [["hoard_key", 1]]
			"gear":
				var item := Items.from_pool({tier = 6 + int(rng.randf() < 0.3)}, rng)
				row.give = [["E_" + fam, 10 + rng.randi() % 6], [RAID_MATERIALS[rng.randi() % RAID_MATERIALS.size()], 3]]
				row.get = [[item.id if item else "G6_bow", 1]]
			"trophy":
				var legendary := Items.legendary()
				row.give = [["EB_" + boss, 8]]
				row.get = [[legendary[rng.randi() % legendary.size()].id if not legendary.is_empty() else "hoard_key", 1]]
			"feast":
				row.give = [["F_pet_feast", 4 + rng.randi() % 3]]
				row.get = [["pet_egg", 1]]
			"essence_dots":
				row.give = [["E_" + fam, 16 + 4 * (rng.randi() % 3)]]
				row.dots = 220 + 40 * (rng.randi() % 5)
			"materials":
				var a: String = RAID_MATERIALS[rng.randi() % RAID_MATERIALS.size()]
				row.give = [[a, 4], ["M_fragment", 3]]
				row.get = [["hoard_key", 2]]
			"divine":
				var divine := Items.divine()
				row.give = [["EB_" + boss, 12], ["M_astral_shard", 3], ["M_ancient_bone", 3]]
				row.get = [[divine[rng.randi() % divine.size()].id if not divine.is_empty() else "hoard_key", 1]]
		out.append(row)
	return out


static func _butcher() -> Array:
	var out: Array = []
	out.append({id = "hides", give = [["M_hide", 4], ["M_bone", 2]], cost = 0, get = [["E_beast", 6]], dots = 0})
	for fam: String in families():
		out.append({id = "buy_" + fam, give = [], cost = ESSENCE_STACK[1], get = [["E_" + fam, ESSENCE_STACK[0]]], dots = 0})
	return out


static func _distiller(hour: int) -> Array:
	var out: Array = []
	for fam: String in families():
		var mine := bosses_of(fam)
		if mine.is_empty(): continue
		var boss: String = mine[_rng("distiller", hour, fam.hash()).randi() % mine.size()]
		out.append({id = "d_" + fam, give = [["E_" + fam, DISTILL]], cost = 0, get = [["EB_" + boss, 1]], dots = 0})
	return out


static func _keymaster(hour: int) -> Array:
	var rng := _rng("keymaster", hour)
	var bosses := _all_bosses()
	var fams := families()
	var boss: String = bosses[rng.randi() % bosses.size()] if not bosses.is_empty() else ""
	var fam: String = fams[rng.randi() % fams.size()]
	return [
		{id = "key", give = [], cost = KEY_PRICE, get = [["hoard_key", 1]], dots = 0},
		{id = "keys3", give = [], cost = KEY_BUNDLE[1], get = [["hoard_key", KEY_BUNDLE[0]]], dots = 0},
		{id = "key_boss", give = [["EB_" + boss, 4]], cost = 0, get = [["hoard_key", 1]], dots = 0},
		{id = "key_lesser", give = [["E_" + fam, 24], ["M_fragment", 2]], cost = 300, get = [["hoard_key", 1]], dots = 0},
	]


static func _delver() -> Array:
	var out: Array = []
	for i in RAID_MATERIALS.size():
		var a: String = RAID_MATERIALS[i]
		var b: String = RAID_MATERIALS[(i + 1) % RAID_MATERIALS.size()]
		out.append({id = "swap_%d" % i, give = [[a, 3]], cost = 0, get = [[b, 1]], dots = 0})
	for i in RAID_MATERIALS.size():
		out.append({id = "sell_%d" % i, give = [[RAID_MATERIALS[i], 2]], cost = 0, get = [], dots = 140})
	return out


# --- Inventory ----------------------------------------------------------------------

## How many of `id` the character carries (backpack and quickslots), leaving out loans.
static func count(stats: PlayerStats, id: String) -> int:
	var n := 0
	var account := stats.account_id()
	for item: Item in stats.backpack + stats.quick:
		if item and item.id == id and not item.lent_to(account) and item.infusion == "": n += item.count
	return n


## Whether they carry everything a row asks (Dots are checked apart).
static func can_give(stats: PlayerStats, row: Dictionary) -> bool:
	for pair: Array in row.give:
		if count(stats, str(pair[0])) < int(pair[1]): return false
	return true


## Takes `n` of `id` out of the backpack and quickslots (server side).
static func remove(stats: PlayerStats, id: String, n: int) -> void:
	var account := stats.account_id()
	for list: Array in [stats.backpack, stats.quick]:
		for i in list.size():
			var item: Item = list[i]
			if n <= 0: return
			if item == null or item.id != id or item.lent_to(account) or item.infusion != "": continue
			var take := mini(n, item.count)
			item.count -= take
			n -= take
			if item.count <= 0: list[i] = null
	stats.changed.emit()


static func rewards(row: Dictionary) -> Array:
	var out: Array = []
	for pair: Array in row.get:
		var item := Items.make(str(pair[0]))
		if item == null: continue
		item.count = int(pair[1])
		out.append(item)
	return out
