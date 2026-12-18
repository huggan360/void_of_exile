extends Node
## Headless only, no game scene, sockets, artwork or live account service.
## godot --headless --path . res://tools/fellowship/check_pet_care.tscn
var _checks := 0
var _failures := 0

class RecordingSocial:
	extends SocialServer
	var messages: Array = []
	func send(pid: int, event: Array) -> void:
		messages.append([pid, event.duplicate(true)])

class MemoryApi:
	extends AccountApi
	signal release
	var saved := {}
	var calls: Array = []
	var reject_character := false
	var hold_character := false
	func call_api(_method: String, path: String, body: Dictionary = {}) -> Dictionary:
		calls.append([path, body.duplicate(true)])
		if path == "/server/pets/load":
			return {ok = true, data = {pets = saved.get(int(body.character_id), PetDefs.empty_state()).duplicate(true)}}
		if path == "/server/save":
			if hold_character: await release
			if reject_character: return {ok = false, data = {}, error = "test refusal"}
		if path == "/server/pets/save": saved[int(body.character_id)] = body.pets.duplicate(true)
		return {ok = true, data = {}}

func _ready() -> void:
	_run.call_deferred()

func check(ok: bool, message: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error(message)

func total_xp(pet: Dictionary) -> int:
	var total := int(pet.xp)
	for level in range(1, int(pet.level)): total += PetDefs.xp_to_next(level)
	return total

func _run() -> void:
	await get_tree().process_frame
	GameAudio._disabled = true
	GameServer.set_physics_process(false)
	var server := NetServer.new()
	server.config = ServerConfig.new()
	server.config.test_mode = false
	server.api.free()
	var api := MemoryApi.new()
	api.base_url = "memory://pets"
	server.api = api
	server.social.free()
	var social := RecordingSocial.new()
	server.social = social
	social.server = server
	server.pets.server = server
	server.fellowship.server = server
	add_child(server)
	server.set_process(false)
	server.set_physics_process(false)
	# Parent the systems under test; free unused systems before their ready
	# hooks can build unrelated worlds or artwork.
	var needed: Array[Node] = [api, social, server.economy, server.pets, server.fellowship]
	for property: Dictionary in server.get_property_list():
		var value: Variant = server.get(property.name)
		if value is Node and value != server and value.get_parent() == null:
			if value in needed:
				if "server" in value: value.server = server
				server.add_child(value)
				value.set_process(false)
				value.set_physics_process(false)
			else: value.free()
	server.fellowship.valley.set_process(false)
	server.fellowship.storage.set_process(false)
	var valley := server.fellowship.valley
	valley.homes[7] = ["fvl_1", 0]
	valley.instances["fvl_1"] = {world = null, plots = {0: 7}}
	server.fellowship.views[7] = {id = 7, members = [{account_id = 99}, {account_id = 100}],
		data = {tier = 5, slots = {pet_yard = {c = "pet_yard", lvl = 5}}}}
	var anchor: Array = FellowshipHouse.layout(5).slots.pet_yard
	var yard_frame := FellowshipValleyWorld.plot_transform(0) * Transform3D(Basis(Vector3.UP, float(anchor[3])), Vector3(anchor[0], anchor[1], anchor[2]))
	var yard_size := PetYardFence.yard_size(5, Vector2(anchor[4], anchor[5]))
	var feeder := server._new_record(71, 101, "Feeder")
	var owner := server._new_record(72, 102, "Owner")
	var ids: Array[int] = []
	for p: Dictionary in [feeder, owner]:
		var player := GameServer.add_player(PlayerStats.new())
		ids.append(player)
		p.merge({account_id = 99 if p.peer_id == 71 else 100, player_id = player,
			joined = true, fellowship_id = 7, realm = "fvl_1", pos = yard_frame.origin}, true)
		server.peers[p.peer_id] = p
		await server.pets.load_account(p)
	var rng := RandomNumberGenerator.new()
	for p: Dictionary in [feeder, owner]:
		var pet := PetDefs.random_pet(rng)
		pet.id = 1
		p.pets.pets.append(pet)
		p.pets.next_id = 2
	var stats := GameServer.character(int(feeder.player_id))
	var food := Items.make("F_pet_treat")
	food.count = 8
	stats.backpack[0] = food
	var pet: Dictionary = owner.pets.pets[0]
	check(not valley.pet_yard_context(feeder).is_empty(), "own yard geometry accepted")
	feeder.realm = "fvl_2"
	check(valley.pet_yard_context(feeder).is_empty(), "another realm refused")
	feeder.realm = "fvl_1"
	feeder.fellowship_id = 8
	check(valley.pet_yard_context(feeder).is_empty(), "nonmember refused")
	feeder.fellowship_id = 7
	feeder.pos = yard_frame * Vector3(0, 0, yard_size.y)
	check(valley.pet_yard_context(feeder).is_empty(), "outside fence refused")
	feeder.pos = yard_frame.origin
	var start := api.calls.size()
	await server.pets.yard_care.action(feeder, ["yard_feed", 100, 1, "F_pet_treat"])
	check(food.count == 7 and total_xp(pet) == 225, "member feeds another owner's pet with level 5 bonus")
	check(api.calls[start][0] == "/server/save" and api.calls[start + 1][0] == "/server/pets/save", "food is durably spent before owner XP")
	check(total_xp(api.saved[102].pets[0]) == 225, "XP saved to the owner's account")
	stats.buffs.add("pet_xp", 60, 0.5, "test")
	await server.pets.yard_care.action(feeder, ["yard_feed", 100, 1, "F_pet_treat"])
	check(total_xp(pet) == 563, "Pet Tonic amplifies immediate food XP")
	stats.buffs.remove("pet_xp", "test")
	var xp_before := total_xp(pet)
	api.reject_character = true
	await server.pets.yard_care.action(feeder, ["yard_feed", 100, 1, "F_pet_treat"])
	check(food.count == 6 and total_xp(pet) == xp_before, "failed character save restores food and grants no XP")
	api.reject_character = false
	server.peers.erase(72)
	await server.pets.yard_care.action(feeder, ["yard_feed", 100, 1, "F_pet_treat"])
	check(food.count == 6 and total_xp(pet) == xp_before, "offline owner cannot be fed from a stale yard snapshot")
	server.peers[72] = owner
	food.soulbound_owner = 100
	await server.pets.yard_care.action(feeder, ["yard_feed", 100, 1, "F_pet_treat"])
	check(food.count == 6, "borrowed food cannot be consumed")
	food.soulbound_owner = 0
	api.hold_character = true
	server.pets.on_action(feeder, "pet_feed", ["yard_feed", 100, 1, "F_pet_treat"])
	check(server.pets.yard_care.busy(99) and server.pets.yard_care.busy(100) and feeder.saving, "both pet accounts and inventory lock during save")
	server.pets.on_action(feeder, "pet_feed", ["yard_feed", 100, 1, "F_pet_treat"])
	check(food.count == 5, "overlapping requests cannot consume another food")
	api.hold_character = false
	api.release.emit()
	await get_tree().process_frame
	check(total_xp(pet) == xp_before + 225 and not server.pets.yard_care.busy(100), "one award after delayed save")
	var feast := Items.make("F_pet_feast")
	stats.backpack[1] = feast
	xp_before = total_xp(pet)
	await server.pets.yard_care.action(feeder, ["yard_feed", 100, 1, "F_pet_feast"])
	check(stats.backpack[1] == null and total_xp(pet) == xp_before + 1800, "last feast consumes exactly one item for 120 boosted bites")
	# Real valley saves include the shared chests and both characters.
	server.fellowship.storage.open[7] = {realm = "fvl_1", plot = 0, bags = {},
		ready = true, dirty = false, saving = false, participants = {},
		lease_until = Time.get_ticks_msec() + 110000}
	start = api.calls.size()
	xp_before = total_xp(pet)
	await server.pets.yard_care.action(feeder, ["yard_feed", 100, 1, "F_pet_treat"])
	check(api.calls[start][0] == "/server/fellowship" and api.calls[start][1].op == "store"
		and api.calls[start][1].args.characters.size() == 2, "feeding respects the atomic fellowship chest save path")
	check(food.count == 4 and total_xp(pet) == xp_before + 225, "shared storage feeding spends once and awards once")
	server.fellowship.storage.open.erase(7)
	for level in range(1, 6):
		server.fellowship.views[7].data.slots.pet_yard.lvl = level
		xp_before = total_xp(pet)
		await server.pets.yard_care.action(feeder, ["yard_feed", 100, 1, "F_pet_feast"])
		check(total_xp(pet) == xp_before, "missing food refused at yard level %d" % level)
		stats.backpack[1] = Items.make("F_pet_feast")
		await server.pets.yard_care.action(feeder, ["yard_feed", 100, 1, "F_pet_feast"])
		check(total_xp(pet) == xp_before + roundi(1200 * PetDefs.yard_bonus(level)), "food bonus at yard level %d" % level)
		var size := PetYardFence.yard_size(level, Vector2(anchor[4], anchor[5]))
		owner.pos = yard_frame * PetYardFence.training_post_position(0, size)
		check(valley.pet_yard_context(owner, 0).is_empty() == (level == 1), "training posts unlock at level 2")
	server.fellowship.views[7].data.slots.pet_yard.lvl = 5
	# Training uses the owner's own pet, and a real post position.
	owner.pos = yard_frame * PetYardFence.training_post_position(0, yard_size)
	owner.pets.equipped = 1
	await server.pets.yard_care.action(owner, ["train", 1, 4, 0])
	check(pet.has("training") and int(owner.pets.equipped) == 0, "training unequips the owner's pet")
	check(api.saved[102].pets[0].training.ends - api.saved[102].pets[0].training.started == 14400, "authoritative four hour timer persisted in pet record")
	check(not server.pets.equip(owner, 1), "training pet cannot be equipped")
	var original: Dictionary = pet.training.duplicate(true)
	await server.pets.yard_care.action(owner, ["train", 1, 8, 0])
	check(pet.training == original, "repeated training cannot replace the timer")
	var second := pet.duplicate(true)
	second.id = 2
	second.erase("training")
	owner.pets.pets.append(second)
	check(PetDefs.merge(pet, second).is_empty(), "training pet cannot be merged")
	await server.pets.yard_care.action(owner, ["train", 2, 1, 0])
	check(not second.has("training"), "only one training session per account")
	pet.training.started -= 1800
	pet.training.ends -= 1800
	xp_before = total_xp(pet)
	await server.pets.yard_care.action(owner, ["collect_training", 1, 0])
	check(not pet.has("training") and total_xp(pet) == xp_before + 450, "early claim grants only elapsed half-hour XP")
	xp_before = total_xp(pet)
	await server.pets.yard_care.action(owner, ["collect_training", 1, 0])
	check(total_xp(pet) == xp_before, "duplicate collection grants no XP")
	await server.pets.yard_care.action(owner, ["train", 1, 2, 0])
	check(not pet.has("training"), "unsupported duration refused")
	await server.pets.yard_care.action(owner, ["train", 1, 1, -1])
	check(not pet.has("training"), "negative post refused")
	await server.pets.yard_care.action(owner, ["train", 1, 1, 4])
	check(not pet.has("training"), "nonexistent post refused")
	await server.pets.yard_care.action(owner, ["train", 1, 1, 0])
	var saved_pet: Dictionary = api.saved[102].pets[0]
	saved_pet.training.started -= 7200
	saved_pet.training.ends -= 7200
	xp_before = total_xp(saved_pet)
	server.pets.accounts.erase(100)
	owner.erase("pets")
	await server.pets.load_account(owner)
	pet = owner.pets.pets[0]
	check(not pet.has("training") and total_xp(pet) == xp_before + 900, "restart/login auto-collects one hour and caps at the end")
	check(not api.saved[102].pets[0].has("training"), "auto-collection and XP saved together")
	xp_before = total_xp(pet)
	server.pets.accounts.erase(100)
	owner.erase("pets")
	await server.pets.load_account(owner)
	check(total_xp(owner.pets.pets[0]) == xp_before, "another reload cannot claim the same session twice")
	# The same geometry helpers also work for rotated plots without art.
	valley.homes[7] = ["fvl_1", 1]
	var rotated := FellowshipValleyWorld.plot_transform(1) * Transform3D(Basis(Vector3.UP, float(anchor[3])), Vector3(anchor[0], anchor[1], anchor[2]))
	owner.pos = rotated * PetYardFence.training_post_position(0, yard_size)
	check(not valley.pet_yard_context(owner, 0).is_empty(), "post proximity works on a rotated valley plot")
	var training := {started = 1000, ends = 4600, xp_per_hour = 600}
	check(PetDefs.training_xp(training, 999) == 0 and PetDefs.training_xp(training, 2800) == 300 and PetDefs.training_xp(training, 99999) == 600, "training bounds include clock rollback and end cap")
	var cap := {level = 49, xp = 0}
	PetDefs.grant_xp(cap, 100000)
	check(cap.level == 50 and cap.xp == 0, "new XP path retains the existing level cap")
	# Build the modal content without a player scene or an interactive window.
	var dialog := PetTrainingDialog.new()
	dialog.body.add_child(dialog._picker)
	dialog.body.add_child(dialog._details)
	dialog.body.add_child(dialog._actions)
	dialog._picker.add_item("Test pet", 1)
	var old_client_state := PetsClient.state
	PetsClient.state = owner.pets.duplicate(true)
	dialog._refresh()
	check(dialog._actions.get_child_count() == 3, "modal offers 1, 4 and 8 hours")
	var first_button := dialog._actions.get_child(0)
	dialog._refresh()
	check(dialog._actions.get_child(0) == first_button, "countdown refresh preserves button focus and hover")
	PetsClient.state.pets[0].training = training
	dialog._refresh()
	check(dialog._actions.get_child_count() == 1 and "XP earned" in dialog._details.text, "training modal offers early collection and elapsed XP")
	dialog.free()
	PetsClient.state = old_client_state
	var old_mode := Net.mode
	Net.mode = Net.Mode.SERVER
	var fence := PetYardFence.new(5, anchor)
	add_child(fence)
	check(fence.get_child_count() == 0, "dedicated server builds no fence, pet or post artwork")
	fence.free()
	Net.mode = old_mode
	for id: int in ids: GameServer.remove_player(id)
	server.free()
	print("[pet care] %d checks, %d failures" % [_checks, _failures])
	get_tree().quit(1 if _failures else 0)
