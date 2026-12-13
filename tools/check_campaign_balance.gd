extends Node3D
## Focused checks for campaign anchors and the regular god damage budget.
var failed := false
func verify(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		push_error(message)

func check_damage(value: Variant) -> void:
	if value is Dictionary:
		# Later combat tuning added explicitly lobbed bombs after the ordinary
		# god-shot clamp. Keep the 80 limit on normal shots and nested bursts.
		var limit := 260 if value.has("lob") else 80
		for key in value:
			if key in ["damage_min", "damage_max"]: verify(value[key] <= limit, "God attack exceeds its ordinary-shot or lobbed-bomb budget")
			else: check_damage(value[key])
	elif value is Array:
		for part in value: check_damage(part)

func _ready() -> void:
	GameServer.set_physics_process(false)
	var gods := {}
	for id in Enemies.all_ids():
		var def := Enemies.get_def(id)
		if def.is_god and not def is BossDef:
			verify(def.hp <= 1600, "God HP exceeds budget: " + id)
			check_damage(def.attacks)
			gods[id] = def.hp
	var nested: Dictionary = Enemies.scale_attack_damage({damage_min = 45, damage_max = 55, terminal = {attack = {damage_min = 70, damage_max = 85}}}, 1.3)
	verify(nested.damage_max == 72 and nested.terminal.attack.damage_max == 111, "Prism shot scaling includes nested bursts")
	var world := IslandWorld.new({id = "campaign_anchor_probe", seed = 20261031, destroyed = []})
	# Terrain planning alone is enough; avoid streaming or rendering the realm.
	var town_checks := 0
	for id in Campaigns.NPCS:
		var info: Dictionary = Campaigns.NPCS[id]
		if not info.has("at") or not info.at is Dictionary or not info.at.has("village"): continue
		var pos := Campaigns.resolve(info.at, world)
		for town in world.generator.villages:
			if town.display_name != info.at.village: continue
			verify(Vector2(pos.x, pos.z).distance_to(Vector2(town.center)) < town.radius - 2.0, "NPC outside town: " + id)
			verify(Campaigns.spawn_clear(pos, world), "NPC obstructed: " + id)
			town_checks += 1
	var summit := Campaigns.resolve({summit = "Snowbell"}, world)
	var cabin := Campaigns.resolve({cabin = "Snowbell"}, world)
	var mountain := world.generator._mountain_center
	verify(summit.is_finite() and summit.y >= world.ground_height(mountain.x, mountain.y), "Chest must be at the mountain summit")
	# A camera may use the northern summit, but the guarded ice chest now
	# explicitly uses the open tundra past the cabin, never a structure roof.
	verify(Campaigns.spawn_clear(summit, world), "Northern summit anchor must be clear")
	var shrine := Campaigns.resolve(Campaigns.step_def("frozen_whisper", Campaigns.step_index("frozen_whisper", "summit")).at, world)
	verify(Campaigns.spawn_clear(shrine, world), "Ice shrine chest must be on clear ground")
	verify(cabin.is_finite() and Vector2(cabin.x, cabin.z).distance_to(mountain) < world.generator._mountain_radius * 1.3, "Cabin must be at the mountain foot")
	verify(Campaigns.spawn_clear(cabin, world, 3.3, 4.0), "Cabin footprint must be clear and level")
	verify(Campaigns.spawn_clear(Campaigns.resolve(Campaigns.NPCS.halvard.at, world), world), "Halvard must have a clear spot beside the cabin")
	print("Campaign anchors: ", town_checks, " town NPCs; summit ", summit, "; cabin ", cabin, "; mountain ", mountain)
	var config := ServerConfig.load_from("res://server_config")
	config.apply()
	for id in gods:
		verify(Enemies.get_def(id).hp == gods[id], "Saved config must use the reduced god HP: " + id)
		check_damage(Enemies.get_def(id).attacks)
	print("God budgets: ", gods.size(), "; failures: ", failed)
	world.gates.free()
	world.enemy_director.free()
	world.free()
	get_tree().quit(1 if failed else 0)
