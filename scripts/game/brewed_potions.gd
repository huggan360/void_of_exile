class_name BrewedPotions
extends RefCounted
## House brews share the existing status timers and temporary modifier sources.
const DEFINITIONS := {
	P_regen={name="Potion of Mending",effect="regeneration",amount=1.5,duration=600,description="50% faster health regeneration for 10 minutes."},
	P_focus={name="Potion of Focus",effect="mana_regeneration",amount=1.5,duration=600,description="50% faster mana regeneration for 10 minutes."},
	P_swift={name="Potion of Swiftness",effect="speed",amount=5,duration=600,description="+5 Speed for 10 minutes."},
	P_pet={name="Pet Tonic",effect="pet_xp",amount=0.5,duration=1800,description="+50% pet XP for 30 minutes."},
	P_might={name="Potion of Might",effect="damage",amount=0.15,duration=600,description="+15% damage for 10 minutes."},
	P_ward={name="Potion of Warding",effect="defense",amount=5,duration=600,description="+5 Defence for 10 minutes."},
	P_fortune={name="Potion of Fortune",effect="loot_chance",amount=0.1,duration=900,description="10% better loot chances for 15 minutes."}
}

static func all() -> Array[Item]:
	var out: Array[Item] = []
	for id: String in DEFINITIONS:
		var def: Dictionary = DEFINITIONS[id]
		var item := Item.new()
		item.id = id
		item.item_name = def.name
		item.slot = "consumable"
		item.kind = "Fellowship brew"
		item.stack_max = 8
		item.drop_bag = "gray"
		item.consumable = {brew=id}
		item.abilities = PackedStringArray(["Effect: " + def.description, "Use: double-click or quickslot"])
		item.lore = "Brewed with care at the fellowship house's Alchemy Table."
		out.append(item)
	return out

static func apply(stats: PlayerStats, id: String) -> bool:
	if not DEFINITIONS.has(id): return false
	var def: Dictionary = DEFINITIONS[id]
	var applied := stats.buffs.add(str(def.effect), float(def.duration), def.amount, id)
	if applied and def.effect == "damage":
		stats.grant_modifier_source(id, [{stat="damage",value=0.15}], float(def.duration))
	return applied
