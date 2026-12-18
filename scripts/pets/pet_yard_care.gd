class_name PetYardCare
extends RefCounted
## Shared care never copies pets into a fellowship save. Live owner accounts
## remain authoritative; food is durably spent before awarding owner XP.
var pets: PetServer
var _busy := {}

func _init(owner: PetServer) -> void:
	pets = owner

func busy(account: int) -> bool:
	return _busy.has(account)

func action(p: Dictionary, args: Array) -> void:
	var actor := int(p.account_id)
	if busy(actor) or args.is_empty() or not args[0] is String: return
	var op := str(args[0])
	var owner := actor
	if op == "yard_feed":
		if args.size() != 4 or not pets._integer(args[1]) or not pets._integer(args[2]) or not args[3] is String: return
		owner = int(args[1])
	elif op == "train":
		if args.size() != 4 or not pets._integer(args[1]) or not pets._integer(args[2]) or not pets._integer(args[3]): return
	elif op == "collect_training":
		if args.size() != 3 or not pets._integer(args[1]) or not pets._integer(args[2]): return
	else: return
	if busy(owner): return
	_busy[actor] = true
	_busy[owner] = true
	if op == "yard_feed": await _feed(p, owner, int(args[2]), str(args[3]))
	elif op == "train": await _train(p, int(args[1]), int(args[2]), int(args[3]))
	else: await _collect(p, int(args[1]), int(args[2]))
	_busy.erase(actor)
	_busy.erase(owner)

func _say(p: Dictionary, message: String) -> void:
	pets.server.social.system(int(p.player_id), message)

func _context(p: Dictionary, post := -1) -> Dictionary:
	if p.get("dead", false) or p.get("switching", false) or not p.get("joined", false): return {}
	var entry: Dictionary = pets.accounts.get(int(p.account_id), {})
	if not entry.get("persistent", false):
		_say(p, "Pet care needs a connected account service.")
		return {}
	return pets.server.fellowship.valley.pet_yard_context(p, post)

func _owner(account: int, fid: int) -> Dictionary:
	for p: Dictionary in pets.server.peers.values():
		if int(p.get("account_id", 0)) != account or int(p.get("fellowship_id", 0)) != fid: continue
		if p.get("joined", false) and not p.get("dead", false) and not p.get("switching", false) and p.has("pets"): return p
	return {}

func _food_place(stats: PlayerStats, p: Dictionary, food: String) -> int:
	for index in stats.backpack.size():
		var item: Item = stats.backpack[index]
		if item != null and item.id == food and item.count > 0 and not item.lent_to(int(p.account_id)): return index
	return -1

func _feed(p: Dictionary, account: int, id: int, food: String) -> void:
	if not PetDefs.YARD_FOOD.has(food): return
	var context := _context(p)
	if context.is_empty(): return
	var owner := _owner(account, int(context.fellowship_id))
	var entry: Dictionary = pets.accounts.get(account, {})
	if owner.is_empty() or not entry.get("persistent", false):
		_say(p, "Their owner must be online on this server to feed them.")
		return
	var displayed := false
	for record: Dictionary in context.pets:
		if int(record.owner_id) == account and int(record.id) == id: displayed = true
	var pet := PetDefs.find(owner.pets, id)
	if not displayed or pet.is_empty() or int(pet.level) >= PetDefs.MAX_LEVEL: return
	var stats := GameServer.character(int(p.player_id))
	if stats == null or p.get("saving", false) or pets.server.fellowship.storage.locked(p): return
	var place := _food_place(stats, p, food)
	if place < 0: return
	# No await between validation, removal and acquiring the ordinary save /
	# fellowship storage lock. A refused save awards no pet XP.
	var item: Item = stats.backpack[place]
	item.count -= 1
	if item.count == 0: stats.backpack[place] = null
	stats.changed.emit()
	var result: Dictionary = await pets.server.save_record(p)
	if not result.get("ok", false):
		# Restore the same stack, retaining every soulbound/loan identity.
		item.count += 1
		stats.backpack[place] = item
		stats.changed.emit()
		_say(p, "Couldn't save the food. Please try again.")
		return
	var bonus := PetDefs.yard_bonus(int(context.level))
	var tonic := 1.0 + stats.buffs.additive("pet_xp", 0.0)
	PetDefs.grant_xp(pet, roundi(int(PetDefs.YARD_FOOD[food]) * PetDefs.BITE_XP * bonus * tonic))
	pets._changed(owner)
	await pets.save_account(owner)
	pets.server.fellowship.valley.fellowship_changed(int(context.fellowship_id))
	_say(p, "%s enjoyed the %s." % [pet.name, "treat" if food == "F_pet_treat" else "feast"])

func _train(p: Dictionary, id: int, hours: int, post: int) -> void:
	if hours not in PetDefs.TRAINING_HOURS or post < 0: return
	var context := _context(p, post)
	if context.is_empty(): return
	var pet := PetDefs.find(p.pets, id)
	if pet.is_empty() or int(pet.level) >= PetDefs.MAX_LEVEL: return
	for other: Dictionary in p.pets.pets:
		if other.has("training"):
			_say(p, "Collect your pet's training before starting another.")
			return
	var now := int(Time.get_unix_time_from_system())
	pet.training = {started = now, ends = now + hours * 3600,
		xp_per_hour = roundi(PetDefs.TRAINING_BITES_PER_HOUR * PetDefs.BITE_XP * PetDefs.yard_bonus(int(context.level)))}
	if int(p.pets.equipped) == id: p.pets.equipped = 0
	pets._changed(p)
	var saved := await pets.save_account(p)
	pets.server.fellowship.valley.fellowship_changed(int(context.fellowship_id))
	_say(p, "%s is training. Collect early for partial XP." % pet.name if saved else "Training is waiting to save. Keep your connection open.")

func _collect(p: Dictionary, id: int, post: int) -> void:
	if post < 0 or _context(p, post).is_empty(): return
	var pet := PetDefs.find(p.pets, id)
	if pet.is_empty() or not pet.has("training"): return
	var xp := _finish(pet, int(Time.get_unix_time_from_system()))
	pets._changed(p)
	await pets.save_account(p)
	pets.server.fellowship.valley.fellowship_changed(int(p.fellowship_id))
	_say(p, "%s gained %d training XP." % [pet.name, xp])

func _finish(pet: Dictionary, now: int) -> int:
	var xp := PetDefs.training_xp(pet.training, now)
	# XP and removal of the timer are saved in the same pet blob. Repeated
	# collection requests cannot pay twice, including after a restart.
	pet.erase("training")
	PetDefs.grant_xp(pet, xp)
	return xp

func collect_ready(p: Dictionary) -> bool:
	if busy(int(p.account_id)): return false
	var now := int(Time.get_unix_time_from_system())
	var changed := false
	for pet: Dictionary in p.pets.get("pets", []):
		if pet.has("training") and int(pet.training.get("ends", now + 1)) <= now:
			_finish(pet, now)
			changed = true
	if changed: pets._changed(p)
	return changed
