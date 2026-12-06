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

## What holding Space does with this spell, in plain words.
static func hold_text(item: Item) -> String:
	if beam(item): return "a plasma beam toward the cursor, %d m long, %d-%d damage every %.1f s (%d MP a tick)" % [REACH, 10, 20, PERIOD, COST]
	return SpellFX.ward_text(item)


## What a double-tap does with this spell ("" if nothing).
static func tap_text(item: Item, multiplier := 1.0) -> String:
	if item.ring.is_empty(): return ""
	var dmg := roundi(float(item.ring.damage) * multiplier)
	if CHAINS.has(item.id):
		var more := int(CHAINS[item.id]) - 1
		if more == 0: return "a bolt of lightning: %d damage to the nearest enemy" % dmg
		return "chain lightning: %d damage to the nearest enemy, then jumps to %d more within 6 m (never the same one twice)" % [dmg, more]
	if item.id in DRAGONS: return "a spirit dragon flies with you for 10 s and breathes on the nearest enemy"
	if item.id in SANCTUARIES: return "a dome of runes for %.1f s: shots and magic from outside stop at it, allies inside are warded, your own shots fly out freely" % SpellSanctuary.DURATION
	if item.id in FAMILIARS: return "a wisp circles you for 10 s and lashes the nearest enemy within %d m for %d every %.1f s (up to %d wisps)" % [SpellWisp.REACH, roundi(dmg * SpellWisp.SHARE), SpellWisp.PERIOD, SpellWisp.MAX_PER_CASTER]
	if item.id in MEND: return "heals you and every ally within %d m by %d at once, then regenerates for 4 s; a ring on the ground shows the reach" % [int(GameServer.HEAL_RADIUS), int(GameServer.HEAL_BURST)]
	if item.id == "D_spell_ofjade": return "a ring of %d damage and +5 speed for 4 s" % dmg
	var pulses := int(item.ring.get("pulses", 1))
	var shape := "a 90 degree wave toward the cursor" if item.id in WAVES else "a ring around you"
	return "%s, %d-%d damage (more up close), %s m%s" % [shape, roundi(dmg * MagicRing.MIN_DAMAGE_SHARE), dmg, str(item.ring.range), " x%d pulses" % pulses if pulses > 1 else ""]


## One line for places with no room for both (old callers).
static func description(item: Item) -> String:
	var tap := tap_text(item)
	return "Hold Space: %s.%s" % [hold_text(item), (" Double-tap: %s." % tap) if tap != "" else ""]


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
