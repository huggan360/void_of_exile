class_name PetsClient
extends RefCounted
## Account state is shared by all client worlds, including the Pet Yard.
class Events:
	extends RefCounted
	signal changed
static var _events := Events.new()
static var changed: Signal = _events.changed
static var state := PetDefs.empty_state()

static func receive(data: Dictionary) -> void:
	state = data.duplicate(true)
	changed.emit()

static func hatch() -> void: _request("pet_hatch", [])
static func feed(id: int, bites: int) -> void: _request("pet_feed", [id, bites])
static func merge(a: int, b: int) -> void: _request("pet_merge", [a, b])
static func equip(id: int) -> void: _request("pet_equip", [id])

## Yard subcommands share the existing pet action route.
static func yard_feed(owner: int, id: int, food: String) -> void:
	_request("pet_feed", ["yard_feed", owner, id, food])

static func train(id: int, hours: int, post: int) -> void:
	_request("pet_feed", ["train", id, hours, post])

static func collect_training(id: int, post: int) -> void:
	_request("pet_feed", ["collect_training", id, post])

static func _request(kind: String, args: Array) -> void:
	if Net.is_client(): Net.client.send_action(kind, args)
