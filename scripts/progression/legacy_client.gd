extends Node
## UI-facing state. Real Singleplayer uses the same server/service as online play.
## The editor's offline sandbox has its own local save, never an account write.
signal changed
signal answered(operation: String, success: bool, message: String)
signal unlocked(node_id: String)
signal activated(ability: String)
var state: Dictionary = {}
var offer: Dictionary = {}
var blessing: Dictionary = {}
var busy := false
var problem := ""
var _clock := 0.0
var _stamp := 0.0
var _sequence := 0
var _pending := 0
var _pending_since := 0.0
var _offline_character := 0
const SANDBOX_PATH := "user://legacy_sandbox.json"

func _ready() -> void:
	state = LegacyRules.initial()
	_stamp = Time.get_ticks_msec() / 1000.0
	_clock = Time.get_unix_time_from_system()

func now() -> float:
	return _clock + Time.get_ticks_msec() / 1000.0 - _stamp

func available() -> int:
	return int(state.get("available", 0))

func receive(data: Dictionary) -> void:
	if data.has("legacy"): state = data.legacy.duplicate(true)
	if data.has("blessing"): blessing = data.blessing.duplicate(true)
	if data.has("offer"):
		offer = data.offer.duplicate(true)
		_clock = float(offer.get("now", Time.get_unix_time_from_system()))
		_stamp = Time.get_ticks_msec() / 1000.0
	var confirmed := busy and _pending>0 and int(data.get("request",-1)) == _pending
	if confirmed:
		busy = false
		problem = str(data.get("error", ""))
		var operation := str(data.get("operation", "state"))
		var success := problem == ""
		answered.emit(operation, success, problem)
		if success and operation == "choose":
			GameAudio.play("buy")
			GameAudio.play("notification.campaign_complete", Vector3.INF, {volume_db = -9.0})
			unlocked.emit(str(data.get("node", "")))
		elif success and operation == "claim": GameAudio.play("magic.shield_hit")
	if Net.is_client() and Net.client.stats:
		Net.client.stats.set_identity(state.get("selected", []), blessing)
		if data.has("effect"):
			Net.client.stats.activate_legacy(str(data.effect), Time.get_unix_time_from_system() + float(data.get("effect_left", 0.0)))
		if data.has("dash_mp"): Net.client.stats.mp = clampf(float(data.dash_mp), 0.0, Net.client.stats.max_mp)
		if confirmed and problem == "" and data.has("dash_to") and is_instance_valid(Net.client.player):
			if Net.client.player.start_legacy_dash(data.dash_to): activated.emit("dash")
	if confirmed and problem == "" and data.has("effect"):
		var ability := str(data.effect)
		GameAudio.play("legacy."+ability)
		activated.emit(ability)
	changed.emit()

func request(operation: String, extra: Dictionary = {}) -> void:
	if busy: return
	_sequence += 1
	_pending = _sequence
	busy = true
	problem = ""
	_pending_since = Time.get_ticks_msec() / 1000.0
	var body := {operation = operation, request = _pending, revision = int(state.get("revision", 0)), catalog_version = int(LegacyDefs.data().version)}
	body.merge(extra, true)
	if Net.is_client():
		Net.client.send_action("legacy", [body])
	else:
		_sandbox_action(body)
	changed.emit()

func ensure_sandbox(stats: PlayerStats) -> void:
	if Net.is_client() or Net.is_server() or _offline_character == stats.player_id: return
	_offline_character = stats.player_id
	state = LegacyRules.initial(int(Account.progress().get("level", 1)))
	blessing = stats.blessing.duplicate(true)
	if FileAccess.file_exists(SANDBOX_PATH):
		var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(SANDBOX_PATH))
		if saved is Dictionary and saved.get("catalog_version", 0) == LegacyDefs.data().version:
			state = saved.get("legacy", state)
			blessing = saved.get("blessing", {})
	stats.set_identity(state.selected, blessing)
	# Sandbox offers are explicitly local; live accounts never use this path.
	var window := floori(now() / 7200.0)
	offer = LegacyDefs.data().blessings[posmod(window, LegacyDefs.data().blessings.size())].duplicate(true)
	offer.merge({window = window, ends = (window + 1) * 7200.0, now = now()})
	changed.emit()

func _sandbox_action(body: Dictionary) -> void:
	var result := {legacy = state, blessing = blessing, offer = offer, operation = body.operation, request = body.request, node = body.get("node", "")}
	if body.operation in ["claim", "remove"]:
		result.blessing = {id = offer.id, window = offer.window, claimed = now()} if body.operation == "claim" else {}
	elif body.operation != "state":
		result.merge(LegacyRules.apply(state, str(body.operation), body, now()), true)
		if str(result.get("activated", "")) not in ["", "dash"]:
			result.effect = result.activated
			result.effect_left = LegacyDefs.data().abilities[result.activated].duration
	receive(result)
	_save_sandbox()
	var actor := get_tree().get_first_node_in_group("local_player") as Player
	if actor:
		actor.stats.set_identity(state.selected, blessing)
		if result.has("effect"): actor.stats.activate_legacy(result.effect, Time.get_unix_time_from_system() + float(result.effect_left))

func _process(_delta: float) -> void:
	if busy and Time.get_ticks_msec() / 1000.0 - _pending_since > 20.0:
		busy = false
		problem = "The progression service did not answer. Refresh before trying again."
		answered.emit("timeout", false, problem)
		changed.emit()


func _save_sandbox() -> void:
	var file := FileAccess.open(SANDBOX_PATH, FileAccess.WRITE)
	if file: file.store_string(JSON.stringify({catalog_version = LegacyDefs.data().version, legacy = state, blessing = blessing}))

func sandbox_death() -> void:
	blessing = {}
	_save_sandbox()
	changed.emit()
