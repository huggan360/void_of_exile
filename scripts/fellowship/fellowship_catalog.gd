@tool
class_name FellowshipCatalog
extends RefCounted
## The shared fellowship catalogue (fellowship_catalog.json, copied verbatim to
## the account service, which validates every cost against it): house tiers,
## slots, constructions, recipes, research and cosmetics. Read-only helpers for
## the UI and the game server; see docs/FELLOWSHIP.md.

const PATH := "res://scripts/fellowship/fellowship_catalog.json"
const RANKS := ["member", "officer", "leader"]  # lowest first
const FACILITY_NAMES := {refinery = "Refinery", cooking = "Cooking", alchemy = "Alchemy",
		greenhouse = "Greenhouse", soulforge = "Soulforge"}
const PARTS := ["wall", "roof", "trim", "door", "window", "banner", "fence", "lights", "floor", "wallpaper", "particles"]
const PART_NAMES := {wall = "Walls", roof = "Roof", trim = "Timber", door = "Door", window = "Windows",
		banner = "Banner", lights = "Lanterns", floor = "Floor", wallpaper = "Wallpaper", particles = "Magic", fence = "Fence"}

static var _data := {}


static func data() -> Dictionary:
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_data = parsed if parsed is Dictionary else {}
	return _data


static func rules() -> Dictionary: return data().get("rules", {})
static func tiers() -> Array: return data().get("tiers", [])
static func constructions() -> Dictionary: return data().get("constructions", {})
static func recipes() -> Dictionary: return data().get("recipes", {})
static func research_defs() -> Dictionary: return data().get("research", {})
static func cosmetics(part: String) -> Array: return data().get("cosmetics", {}).get(part, [])


static func tier(n: int) -> Dictionary:
	var all := tiers()
	return all[n - 1] if n >= 1 and n <= all.size() else {}


static func max_tier() -> int: return tiers().size()


static func rank_value(rank: String) -> int: return RANKS.find(rank)


## Every slot open at house tier `n` (the tiers' lists add up).
static func slots_at(n: int) -> Array[String]:
	var out: Array[String] = []
	for i in clampi(n, 0, tiers().size()):
		for id: String in tiers()[i].get("slots", []): out.append(id)
	return out


## The tier that opens a slot (0 when unknown).
static func slot_tier(slot: String) -> int:
	for i in tiers().size():
		if slot in tiers()[i].get("slots", []): return i + 1
	return 0


static func slot(id: String) -> Dictionary: return data().get("slots", {}).get(id, {})


static func construction(id: String) -> Dictionary: return constructions().get(id, {})


static func level(id: String, lvl: int) -> Dictionary:
	var levels: Array = construction(id).get("levels", [])
	return levels[lvl - 1] if lvl >= 1 and lvl <= levels.size() else {}


static func max_level(id: String) -> int: return construction(id).get("levels", []).size()


## The special places that take only their own construction: the bench, the
## Pet Yard, the Fellowship Vault and the plot's wall. Every other spot takes
## anything of its area (indoors or in the yard), whatever its size.
const SPECIAL_SIZES := ["bench", "yard", "vault", "wall"]

## Whether construction `id` may stand in `slot_id`.
static func fits(id: String, slot_id: String) -> bool:
	var c := construction(id)
	var s := slot(slot_id)
	if c.is_empty() or s.is_empty(): return false
	if str(c.get("area", "inside")) != str(s.get("area", "inside")): return false
	var cs := str(c.get("size", "S"))
	var ss := str(s.get("size", "spot"))
	if cs in SPECIAL_SIZES or ss in SPECIAL_SIZES: return cs == ss
	return true


## Spots a player places things in (not the plot's wall, which is its fence).
static func is_spot(slot_id: String) -> bool:
	return str(slot(slot_id).get("size", "spot")) != "wall"


## How many of `id` a house of tier `n` may hold.
static func max_count(id: String, n: int) -> int:
	var caps: Array = construction(id).get("max_by_tier", [])
	if caps.is_empty(): return 1
	return int(caps[clampi(n - 1, 0, caps.size() - 1)])


## The research effect `key` at its current level in a fellowship's data.
static func research_effect(fdata: Dictionary, key: String) -> float:
	var total := 0.0
	var done: Dictionary = fdata.get("research", {})
	for id: String in done:
		var levels: Array = research_defs().get(id, {}).get("levels", [])
		var lvl := int(done[id])
		if lvl >= 1 and lvl <= levels.size():
			var v: Variant = levels[lvl - 1].get("effect", {}).get(key, 0.0)
			if v is float or v is int: total += float(v)
	return total


static func recipe_unlocked(fdata: Dictionary, recipe_id: String) -> bool:
	var unlock := str(recipes().get(recipe_id, {}).get("unlock", ""))
	if unlock == "": return true
	return int(fdata.get("research", {}).get(unlock, 0)) >= 1


static func recipes_for(facility: String) -> Array[String]:
	var out: Array[String] = []
	for id: String in recipes():
		if str(recipes()[id].get("facility", "")) == facility: out.append(id)
	out.sort_custom(func(a: String, b: String) -> bool:
		var la := int(recipes()[a].get("level", 1))
		var lb := int(recipes()[b].get("level", 1))
		return la < lb if la != lb else a < b)
	return out


static func cosmetic(part: String, id: String) -> Dictionary:
	for c: Dictionary in cosmetics(part):
		if str(c.id) == id: return c
	return {}


## A cosmetic part's colour in a fellowship's data (its first entry by default).
static func cosmetic_color(fdata: Dictionary, part: String) -> Color:
	var id := str(fdata.get("cosmetics", {}).get(part, ""))
	var c := cosmetic(part, id)
	if c.is_empty() and not cosmetics(part).is_empty(): c = cosmetics(part)[0]
	return Color.html(str(c.get("color", "#ffffff")))


## A material's worth in contribution points (and for sorting).
static func value(item_id: String) -> int:
	var v: Variant = data().get("materials", {}).get(item_id)
	if v != null: return int(v)
	var e: Dictionary = data().get("essences", {})
	if item_id.begins_with("EB_"): return int(e.get("boss_value", 250))
	if item_id.begins_with("E_"): return int(e.get("lesser_value", 25))
	return 0


## A cost {dots, items} as one line of text for the UI.
static func cost_text(cost: Dictionary) -> String:
	var parts: Array[String] = []
	if int(cost.get("dots", 0)) > 0: parts.append("%s Dots" % Dots.format(int(cost.dots)))
	var items: Dictionary = cost.get("items", {})
	for id: String in items:
		var item := Items.make(id) if Items.exists(id) else null
		parts.append("%d %s" % [int(items[id]), item.item_name if item else id])
	return ", ".join(parts) if not parts.is_empty() else "Free"


static func duration_text(seconds: float) -> String:
	var s := maxi(0, ceili(seconds))
	if s < 60: return "%ds" % s
	if s < 3600: return "%dm %02ds" % [s / 60, s % 60] if s < 600 else "%dm" % ceili(s / 60.0)
	if s < 86400: return "%dh %02dm" % [s / 3600, (s % 3600) / 60]
	return "%dd %dh" % [s / 86400, (s % 86400) / 3600]


## What starting a project costs: {kind, target, slot} as the House screen asks
## for it (a build, an upgrade of a slot, the next tier, a research level).
static func project_cost(fdata: Dictionary, kind: String, target: Variant, slot_id := "") -> Dictionary:
	match kind:
		"tier": return tier(int(target)).get("cost", {})
		"build": return level(str(target), 1).get("cost", {})
		"upgrade":
			var s: Dictionary = fdata.get("slots", {}).get(slot_id, {})
			return level(str(s.get("c", "")), int(s.get("lvl", 0)) + 1).get("cost", {})
		"research":
			var levels: Array = research_defs().get(str(target), {}).get("levels", [])
			var have := int(fdata.get("research", {}).get(str(target), 0))
			return levels[have].get("cost", {}) if have < levels.size() else {}
	return {}


## The free unlocked slot a new construction would take (the first that fits,
## in catalogue order; the account service picks the same one), or "".
static func free_slot(fdata: Dictionary, id: String) -> String:
	var used: Dictionary = fdata.get("slots", {})
	for slot_id: String in data().get("slots", {}):
		if not slot_id in slots_at(int(fdata.get("tier", 1))): continue
		if used.has(slot_id) or not fits(id, slot_id): continue
		return slot_id
	return ""


## The fellowship's score: what members gave (a tenth of its Dots worth),
## every house tier past the first, every construction level and every
## research level. Worked out from the fellowship view, the same for everyone.
static func score(fview: Dictionary) -> int:
	var fdata: Dictionary = fview.get("data", {})
	var total := 0
	for m: Dictionary in fview.get("members", []): total += int(m.get("contributed", 0)) / 10
	total += 400 * maxi(0, int(fdata.get("tier", 1)) - 1)
	for slot_id: String in fdata.get("slots", {}):
		total += 60 * int((fdata.slots[slot_id] as Dictionary).get("lvl", 0))
	for r: String in fdata.get("research", {}): total += 150 * int(fdata.research[r])
	return total


## The fellowship level grows with the score: level n starts at 100 (n-1)^2.
static func fellowship_level(points: int) -> int:
	return 1 + int(floor(sqrt(maxf(0.0, points) / 100.0)))


static func level_start(lvl: int) -> int:
	return 100 * (lvl - 1) * (lvl - 1)
