class_name LegacyDefs
extends RefCounted
## The same versioned catalogue is shipped with the account service.
const PATH := "res://scripts/progression/catalog.json"
static var _data: Dictionary = {}
static var _nodes: Dictionary = {}

static func data() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		for node: Dictionary in _data.nodes: _nodes[str(node.id)] = node
	return _data

static func node(id: String) -> Dictionary:
	data()
	return _nodes.get(id, {})

static func blessing(id: String) -> Dictionary:
	for offer: Dictionary in data().blessings:
		if str(offer.id) == id: return offer
	return {}

static func earned(level: int, point_floor := 0) -> int:
	var milestones: int = data().milestones.filter(func(v: float) -> bool: return v <= level).size()
	return mini(int(data().maximum), maxi(milestones, point_floor))

static func spent(selected: Array) -> int:
	var total := 0
	for id: Variant in selected: total += int(node(str(id)).get("cost", 0))
	return total

static func branch_nodes(branch: String, tier: int) -> Array:
	return data().nodes.filter(func(n: Dictionary) -> bool: return n.branch == branch and int(n.tier) == tier)

static func selected_at(selected: Array, branch: String, tier: int) -> String:
	for id: Variant in selected:
		var n := node(str(id))
		if n.get("branch", "") == branch and int(n.get("tier", 0)) == tier: return str(id)
	return ""

static func choice_error(selected: Array, id: String, available: int) -> String:
	var n := node(id)
	if n.is_empty(): return "Unknown Legacy perk."
	var tier := int(n.tier)
	if selected.has(id): return "Already chosen."
	if selected_at(selected, n.branch, tier + 1) != "": return "Locked by the next tier."
	if tier > 1 and selected_at(selected, n.branch, tier - 1) == "": return "Requires the previous tier in this branch."
	if n.has("requires") and not selected.has(str(n.requires)): return "Requires Void Step at Tier III."
	if selected_at(selected, n.branch, tier) == "" and available < int(n.cost): return "Earn more Legacy Points to unlock this perk."
	return ""

static func blessing_modifiers(offer: Dictionary) -> Array:
	var mods: Array = []
	for entry: Dictionary in offer.get("bad", []) + offer.get("good", []):
		mods.append({stat = entry.stat, value = entry.value, when = entry.get("when", {})})
	return mods
