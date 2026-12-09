class_name LegacyRules
extends RefCounted
## Sandbox/test mirror. Live account mutations are always made by the service.
static func initial(level := 1) -> Dictionary:
	return {selected = [], earned = LegacyDefs.earned(level), spent = 0, available = LegacyDefs.earned(level), maximum = int(LegacyDefs.data().maximum), revision = 0, active = "", cooldowns = {}, catalog_version = int(LegacyDefs.data().version)}

static func apply(state: Dictionary, operation: String, body: Dictionary, now: float) -> Dictionary:
	var s := state.duplicate(true)
	var selected: Array = s.selected
	var activated := ""
	match operation:
		"choose":
			if int(body.get("revision", -1)) != int(s.revision): return {error = "Legacy choices changed. Refresh the tree."}
			var id := str(body.get("node", ""))
			var problem := LegacyDefs.choice_error(selected, id, int(s.available))
			if problem != "": return {error = problem}
			var n := LegacyDefs.node(id)
			var old := LegacyDefs.selected_at(selected, n.branch, int(n.tier))
			if old != "": selected.erase(old)
			selected.append(id)
			s.spent = LegacyDefs.spent(selected)
			s.available = maxi(0, int(s.earned) - int(s.spent))
			var abilities := unlocked_abilities(selected)
			if not str(s.active) in abilities: s.active = abilities[0] if not abilities.is_empty() else ""
		"equip":
			if int(body.get("revision", -1)) != int(s.revision): return {error = "Legacy choices changed. Refresh the tree."}
			var ability := str(body.get("ability", ""))
			if ability != "" and not ability in unlocked_abilities(selected): return {error = "Unlock this ability first."}
			s.active = ability
		"activate", "dash":
			activated = "dash" if operation == "dash" else str(s.active)
			if activated == "" or not selected.any(func(id: Variant) -> bool: return LegacyDefs.node(str(id)).get("ability", "") == activated): return {error = "Unlock an ability first."}
			if float(s.cooldowns.get(activated, 0.0)) > now: return {error = "This ability is still cooling down."}
			var cooldown := float(LegacyDefs.data().abilities[activated].cooldown)
			if activated == "dash" and selected.has("void_void_ascendant"): cooldown = 10.0
			s.cooldowns[activated] = now + cooldown
	s.revision = int(s.revision) + 1
	return {legacy = s, activated = activated}

static func unlocked_abilities(selected: Array) -> Array[String]:
	var result: Array[String] = []
	for id: Variant in selected:
		var ability := str(LegacyDefs.node(str(id)).get("ability", ""))
		if ability != "" and ability != "dash": result.append(ability)
	return result
