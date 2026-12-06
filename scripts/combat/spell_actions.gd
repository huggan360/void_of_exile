class_name SpellActions
extends RefCounted

const PERIOD := 0.2
const REACH := 9.0
const COST := 3.0
const BEAMS := ["G7_spell", "L_spell_stormfilament", "D_spell_ofstorm", "D_spell_ofmadness", "D_spell_ofsatan", "D_spell_ofdragonfire"]
const CHAINS := {"G3_spell": 1, "G4_spell": 2, "D_spell_ofstorm": 3, "D_spell_ofthestormeye": 4, "L_spell_stormfilament": 4}
const WAVES := ["D_spell_ofsaltmourn", "D_spell_offrost", "D_spell_ofthebarrow"]
const MEND := ["D_spell_ofthedivine", "D_spell_ofmycelium", "D_spell_oftheunmade", "D_spell_offallenwood", "D_spell_ofcindrella"]
const FAMILIARS := ["D_spell_ofspirit", "D_spell_ofrequiem", "D_spell_oftheafterlife"]
const DRAGONS := ["L_spell_wyrmcall"]
const SANCTUARIES := ["L_spell_sanctuary"]

static func beam(item: Item) -> bool:
	return item != null and item.id in BEAMS

static func description(item: Item) -> String:
	if CHAINS.has(item.id):
		return "Double-tap Space: chain lightning hits up to %d enemies, nearest first. %d base damage per target. %s" % [CHAINS[item.id], item.ring.damage, "Hold to channel plasma." if beam(item) else "Hold for a ward."]
	if beam(item): return "Hold Space to steer plasma. 9 m reach, 10-20 base damage per 0.2 s, 3 MP per tick."
	if item.id in DRAGONS: return "Hold for a ward. Double-tap to call a spirit dragon for 10 seconds; it breathes on the nearest enemy."
	if item.id in SANCTUARIES: return "Hold for a ward. Double-tap to raise a rune dome for 5.6 seconds (300 MP): blocks attacks entering from outside; attacks born inside pass freely."
	if item.id in FAMILIARS: return "Hold for a ward. Double-tap to call a wisp for 10 seconds."
	if item.id in WAVES: return "Hold for a ward. Double-tap for a 90 degree wave toward the cursor."
	if item.id in MEND: return "Hold for a ward. Double-tap for a mending ring and 4 seconds of regeneration."
	if item.id == "D_spell_ofjade": return "Double-tap for a ring and +5 speed for 4 seconds."
	if SpellFX.hex_armour(item): return "Hold for hex armour. Takes 40% less projectile damage than a ward. Half of magic passes through."
	return "Hold Space for a ward." if item.ring.is_empty() else "Hold for a ward. Double-tap for a shockwave."

static func trace(caster: Node3D, origin: Vector3, direction: Vector3) -> Dictionary:
	var end := origin + direction.normalized() * REACH
	var sanctuary := SpellSanctuary.intercept(caster, origin, end, origin)
	if not sanctuary.is_empty(): end = sanctuary.position
	var ray := PhysicsRayQueryParameters3D.create(origin, end, Player.ENEMY_LAYER | Player.TERRAIN_LAYER | Player.OBSTACLE_LAYER)
	var result := caster.get_world_3d().direct_space_state.intersect_ray(ray)
	if result.is_empty(): return {position = end}
	return result

static func strike(caster: Node3D, hit: Dictionary, dir: Vector3, spell: Item, stats: PlayerStats) -> void:
	var enemy := hit.get("collider") as Enemy
	if enemy:
		var damage := roundi(randi_range(10, 20) * stats.spell_multiplier(spell))
		enemy.receive_weapon_hit(hit.position, dir, damage, spell, false, caster)
