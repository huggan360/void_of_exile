class_name HouseSounds
extends Node
## Proximity-driven ambience and completion cues for a fellowship house.

const CHECK_INTERVAL := 0.25
const REACH := 14.0
const FACILITY_EVENTS := {
	alchemy = "fellowship.alchemy_loop",
	refinery = "fellowship.refinery_loop",
	cooking = "fellowship.cooking_loop",
	greenhouse = "fellowship.greenhouse_loop",
	soulforge = "fellowship.soulforge_loop"
}

var house: FellowshipHouse
var _elapsed := 0.0
var _loops := {}
var _building := {}


func _init(p_house: FellowshipHouse) -> void:
	house = p_house
	name = "HouseSounds"


func _ready() -> void:
	if not Net.is_client():
		set_process(false)
		return
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_scan()


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed < CHECK_INTERVAL: return
	_elapsed = fposmod(_elapsed, CHECK_INTERVAL)
	if not is_instance_valid(house):
		_stop_all()
		set_process(false)
		return
	_scan()


func _exit_tree() -> void:
	_stop_all()


func _scan() -> void:
	var player := get_tree().get_first_node_in_group("local_player") as Node3D
	var near_house := is_instance_valid(player) and is_instance_valid(house) \
			and player.global_position.distance_to(house.global_position) <= REACH
	var near := is_instance_valid(player) and is_instance_valid(house) \
			and player.global_position.distance_to(house.global_position) <= REACH + 30.0
	var now := FellowshipClient.now()
	var desired := {}
	var active := {}
	var data: Dictionary = FellowshipClient.data() if house.mine else {}
	var slots: Dictionary = house.wire.get("slots", {})

	if near:
		for slot_id_variant: Variant in slots:
			var slot_id := str(slot_id_variant)
			var slot: Dictionary = slots[slot_id_variant]
			var holder := _holder(slot_id)
			if not is_instance_valid(holder): continue
			if player.global_position.distance_to(holder.global_position) > REACH: continue
			var project: Variant = slot.get("project")
			var state := _project_state(project, now)
			var c := str(slot.get("c", ""))
			if state == "building":
				active["slot:" + slot_id] = true
				if int(slot.get("lvl", 0)) <= 0 or float((project as Dictionary).get("started", 0.0)) > 0.0:
					desired["construction:" + slot_id] = {event = "fellowship.construction_loop", node = holder}
			elif state == "ready":
				_claim_on_transition("slot:" + slot_id, active, holder)

			var construction: Dictionary = FellowshipCatalog.construction(c)
			var facility := str(construction.get("facility", ""))
			var event := str(FACILITY_EVENTS.get(facility, ""))
			if event != "" and house.mine:
				for job_variant: Variant in data.get("jobs", []):
					if str((job_variant as Dictionary).get("slot", "")) != slot_id: continue
					var job: Dictionary = job_variant
					var job_key := "job:" + str(job.get("id", "%s:%s" % [slot_id, job.get("recipe", "")]))
					var job_state := _job_state(job, now)
					if job_state == "building":
						active[job_key] = true
						desired["facility:" + slot_id] = {event = event, node = holder}
					elif job_state == "ready":
						_claim_on_transition(job_key, active, holder)

			if str(construction.get("kind", "")) == "research":
				var research_project: Variant = data.get("research_project") if house.mine else house.wire.get("research_project")
				var research_state := _project_state(research_project, now)
				if research_state == "building":
					active["research"] = true
					desired["research"] = {event = "fellowship.research_loop", node = holder}
				elif research_state == "ready":
					_claim_on_transition("research", active, holder)

		if near_house:
			var tier_project: Variant = data.get("tier_project") if house.mine else house.wire.get("tier_project")
			var tier_state := _project_state(tier_project, now)
			if tier_state == "building":
				active["tier"] = true
				desired["tier"] = {event = "fellowship.construction_loop", node = house}
			elif tier_state == "ready":
				_claim_on_transition("tier", active, house)

	_update_loops(desired)
	_building = active


func _claim_on_transition(key: String, active: Dictionary, source: Node3D) -> void:
	if _building.has(key) and is_instance_valid(source):
		GameAudio.play("fellowship.claim", source.global_position)


func _project_state(value: Variant, now: float) -> String:
	if not value is Dictionary or (value as Dictionary).is_empty(): return ""
	var project: Dictionary = value
	var started := float(project.get("started", 0.0))
	if started <= 0.0: return ""
	return "ready" if float(project.get("ends", 0.0)) <= now else "building"


func _job_state(job: Dictionary, now: float) -> String:
	var started := float(job.get("started", 0.0))
	var ends := float(job.get("ends", 0.0))
	if started <= 0.0: return ""
	return "building" if started <= now and now < ends else "ready" if now >= ends else ""


func _holder(slot_id: String) -> Node3D:
	var node: Variant = house.props.get(slot_id)
	return node as Node3D if is_instance_valid(node) else null


func _update_loops(desired: Dictionary) -> void:
	for key_variant: Variant in _loops.keys():
		var key := str(key_variant)
		var old: Dictionary = _loops[key]
		var next: Dictionary = desired.get(key, {})
		var same: bool = not next.is_empty() and is_instance_valid(old.get("node")) \
				and is_instance_valid(next.get("node")) \
				and old.node.get_instance_id() == next.node.get_instance_id() \
				and str(old.event) == str(next.event)
		if same: continue
		GameAudio.stop(old.handle, 0.8)
		_loops.erase(key)
	for key_variant: Variant in desired:
		var key := str(key_variant)
		if _loops.has(key): continue
		var entry: Dictionary = desired[key_variant]
		var node: Node3D = entry.node
		if not is_instance_valid(node): continue
		var handle: Dictionary = GameAudio.loop(str(entry.event), node)
		if not handle.is_empty(): _loops[key] = {event = entry.event, node = node, handle = handle}


func _stop_all() -> void:
	for item: Dictionary in _loops.values():
		GameAudio.stop(item.handle, 0.8)
	_loops.clear()
