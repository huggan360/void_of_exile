class_name PetTrainingDialog
extends UIModal
## A small HUD modal, built here to avoid touching the shared fellowship UI.
var _actor: Player
var _target: InteractionTarget
var _post := 0
var _level := 1
var _locked_before := false
var _closing := false
var _picker := OptionButton.new()
var _details := UIStyle.label("", 18, UIStyle.TEXT_DIM)
var _actions := HBoxContainer.new()
var _refresh_clock := 0.0
var _waiting_until := 0
var _actions_key := ""

func _init() -> void:
	super("Pet training", 520.0)

static func open_for(actor: Player, target: InteractionTarget, post: int, level: int) -> void:
	if not actor.get_tree().get_nodes_in_group("pet_training_dialogs").is_empty(): return
	var host: Node = actor
	while host != null and not "hud" in host: host = host.get_parent()
	if host == null or not is_instance_valid(host.hud): return
	var dialog := PetTrainingDialog.new()
	dialog._actor = actor
	dialog._target = target
	dialog._post = post
	dialog._level = level
	host.hud.add_dialog(dialog)

func _ready() -> void:
	super._ready()
	add_to_group("pet_training_dialogs")
	_locked_before = _actor.input_locked
	_actor.begin_interaction(get_instance_id())
	_actor.input_locked = true
	body.add_child(UIStyle.label("One pet at a time. Training continues offline.", 18))
	body.add_child(_picker)
	_picker.item_selected.connect(func(_index: int) -> void: _refresh())
	body.add_child(_details)
	_details.custom_minimum_size = Vector2(460, 64)
	_details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_actions.add_theme_constant_override("separation", 10)
	body.add_child(_actions)
	buttons([UIModal.button("Close", close)])
	PetsClient._events.changed.connect(_rebuild)
	_rebuild()

func _rebuild() -> void:
	var chosen := _picker.get_selected_id() if _picker.item_count > 0 else 0
	_picker.clear()
	for pet: Dictionary in PetsClient.state.get("pets", []):
		var caption := "%s - Lv %d%s" % [pet.name, int(pet.level), " - Training" if pet.has("training") else ""]
		_picker.add_item(caption, int(pet.id))
		if int(pet.id) == chosen: _picker.select(_picker.item_count - 1)
	_refresh()

func _refresh() -> void:
	if _picker.item_count == 0:
		_set_actions_key("empty")
		_details.text = "Hatch a pet at your Pet Yard first."
		return
	var id := _picker.get_selected_id()
	var pet := PetDefs.find(PetsClient.state, id)
	if pet.is_empty(): return
	var waiting := Time.get_ticks_msec() < _waiting_until
	if pet.has("training"):
		var now := int(Time.get_unix_time_from_system())
		var remaining := maxi(0, int(pet.training.ends) - now)
		_details.text = "%d XP earned. %s" % [PetDefs.training_xp(pet.training, now),
			"Ready to collect." if remaining == 0 else "%d min left. Collect early for partial XP." % ceili(remaining / 60.0)]
		if not _set_actions_key("collect:%d:%s" % [id, waiting]): return
		var collect := UIModal.button("Collect training", _collect.bind(id))
		collect.disabled = waiting or not Net.is_client()
		_actions.add_child(collect)
		return
	var occupied := false
	for other: Dictionary in PetsClient.state.get("pets", []):
		if other.has("training"): occupied = true
	_details.text = "Collect your training pet before starting another." if occupied else \
		"%d XP per hour. Your pet stays here until collected. You can collect early." % roundi(PetDefs.TRAINING_BITES_PER_HOUR * PetDefs.BITE_XP * PetDefs.yard_bonus(_level))
	if int(pet.level) >= PetDefs.MAX_LEVEL: _details.text = "This pet has reached max level."
	if not _set_actions_key("train:%d:%s:%s:%s" % [id, waiting, occupied, int(pet.level) >= PetDefs.MAX_LEVEL]): return
	for hours: int in PetDefs.TRAINING_HOURS:
		var button := UIModal.button("%d h" % hours, _train.bind(id, hours))
		button.disabled = waiting or occupied or int(pet.level) >= PetDefs.MAX_LEVEL or not Net.is_client()
		_actions.add_child(button)

func _set_actions_key(key: String) -> bool:
	if _actions_key == key: return false
	_actions_key = key
	for child in _actions.get_children():
		_actions.remove_child(child)
		child.queue_free()
	return true

func _train(id: int, hours: int) -> void:
	_waiting_until = Time.get_ticks_msec() + 3000
	PetsClient.train(id, hours, _post)
	_refresh()

func _collect(id: int) -> void:
	_waiting_until = Time.get_ticks_msec() + 3000
	PetsClient.collect_training(id, _post)
	_refresh()

func _process(delta: float) -> void:
	if _closing: return
	if not is_instance_valid(_actor) or not is_instance_valid(_target) or not _target.available(_actor):
		close()
		return
	_refresh_clock -= delta
	if _refresh_clock <= 0.0:
		_refresh_clock = 1.0
		_refresh()

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("menu"):
		close()
		get_viewport().set_input_as_handled()

func close() -> void:
	if _closing: return
	_closing = true
	super.close()

func _exit_tree() -> void:
	if is_instance_valid(_actor):
		_actor.end_interaction(get_instance_id())
		_actor.input_locked = _locked_before
