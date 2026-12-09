class_name CharacterModifiers
extends RefCounted
## Reusable sources for Legacy, blessings, future equipment and timed fortunes.
## Fractional bonuses add within a source group, then obey group and total caps.
## Stat points use <stat>_flat; <stat> itself is a fraction of unmodified points.
var sources: Dictionary = {}
var revision := 0

func set_source(id: String, group: String, modifiers: Array, expires := 0.0) -> void:
	sources[id] = {group = group, modifiers = modifiers.duplicate(true), expires = expires}
	revision += 1

func remove_source(id: String) -> void:
	if sources.erase(id): revision += 1

func value(stat: String, context: Dictionary = {}) -> float:
	var groups := {}
	var now := Time.get_unix_time_from_system()
	for source: Dictionary in sources.values():
		if float(source.expires) > 0.0 and float(source.expires) <= now: continue
		for m: Dictionary in source.modifiers:
			if str(m.stat) != stat or not matches(m.get("when", {}), context): continue
			groups[source.group] = float(groups.get(source.group, 0.0)) + float(m.value)
	var legacy_cap := float(LegacyDefs.data().legacy_caps.get(stat, INF))
	var total := 0.0
	for group: String in groups:
		total += minf(float(groups[group]), legacy_cap) if group == "legacy" else float(groups[group])
	return clampf(total, -0.75, float(LegacyDefs.data().total_caps.get(stat, INF))) if not stat.ends_with("_flat") else clampf(total, -1000.0, 1000.0)

static func matches(when: Dictionary, context: Dictionary) -> bool:
	for key: String in when:
		var wanted: Variant = when[key]
		match key:
			"hp_above":
				if float(context.get("hp", 0.0)) <= float(wanted): return false
			"hp_below":
				if float(context.get("hp", 1.0)) >= float(wanted): return false
			"mp_above":
				if float(context.get("mp", 0.0)) <= float(wanted): return false
			"mp_below":
				if float(context.get("mp", 1.0)) >= float(wanted): return false
			"enemy_hp_above":
				if float(context.get("enemy_hp", 0.0)) <= float(wanted): return false
			"enemy_hp_below":
				if float(context.get("enemy_hp", 1.0)) >= float(wanted): return false
			"unharmed":
				if float(context.get("since_hurt", 0.0)) < float(wanted): return false
			"out_combat":
				if minf(float(context.get("since_hurt", 0.0)), float(context.get("since_attack", 0.0))) < float(wanted): return false
			_:
				if not context.has(key) or context[key] != wanted: return false
	return true


func wire_temporary() -> Array:
	var result: Array = []
	var now := Time.get_unix_time_from_system()
	for id: String in sources:
		var source: Dictionary = sources[id]
		if source.group in ["legacy", "blessing", "active"] or float(source.expires) <= now: continue
		result.append({id = id, modifiers = source.modifiers.duplicate(true), left = float(source.expires)-now})
	return result

func replace_temporary(data: Array) -> void:
	for id: String in sources.keys():
		if sources[id].group not in ["legacy", "blessing", "active"]: sources.erase(id)
	for row: Variant in data.slice(0, 32):
		if not row is Dictionary or not row.get("modifiers", []) is Array: continue
		var left := clampf(float(row.get("left", 0.0)), 0.0, 86400.0)
		if not is_finite(left) or left <= 0.0: continue
		set_source("temporary:" + str(row.get("id", "effect")).trim_prefix("temporary:").left(80), "temporary", row.modifiers, Time.get_unix_time_from_system()+left)
