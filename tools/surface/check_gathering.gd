extends Node
## Headless data checks only: no game scene, terrain, accounts or sockets.
## godot_voxel_editor --headless --path . tools/surface/check_gathering.tscn -- --dedicated
class CaptureSocial extends SocialServer:
	var sent: Array = []
	func send(pid: int, ev: Array) -> void:
		sent.append([pid, ev])

class CaptureView extends GatheringView:
	var messages: Array[String] = []
	var bursts := 0
	func _say(message: String, _color: Color) -> void:
		messages.append(message)
	func _burst(_at: Vector3) -> void:
		bursts += 1

var failures: Array[String] = []
var checks := 0


func _ready() -> void:
	var record := {id = "gather_check", seed = WorldServer.MAP_SEED, spawn_seed = 81274, destroyed = []}
	# Keep worlds out of the tree: their constructors plan data only.
	var world := IslandWorld.new(record)
	world.server_build = true
	var planner := world.gathering_spots
	var sites: Array[Dictionary] = []
	var kinds := {}
	var biomes := {}
	var started := Time.get_ticks_msec()
	for z in range(-26, 26):
		for x in range(-26, 26):
			var cell := Vector2i(x, z)
			var site := planner.in_cell(cell)
			if site.is_empty(): continue
			sites.append(site)
			kinds[site.kind] = int(kinds.get(site.kind, 0)) + 1
			biomes[site.biome] = int(biomes.get(site.biome, 0)) + 1
			_expect(planner.generator.enemies_allowed(Vector2(site.pos.x, site.pos.z)), "protected area " + site.id)
			_expect(absf(planner._ground(Vector2(site.pos.x, site.pos.z)) - site.pos.y - 0.06) < 0.01, "invalid ground " + site.id)
			planner._cache.clear()
			_expect(planner.resolve(site.id) == site, "nondeterministic cell " + site.id)
	_expect(sites.size() > 200, "too few gather sites")
	_expect(kinds.size() == 7, "missing gathering kind")
	_expect(biomes.size() == Biomes.COUNT - 2, "missing land biome")
	var nearest_total := 0.0
	for site in sites:
		var nearest := INF
		for other in sites:
			if site.id == other.id: continue
			nearest = minf(nearest, (site.pos as Vector3).distance_to(other.pos))
		nearest_total += nearest
	var spacing := nearest_total / maxf(1, sites.size())
	_expect(spacing >= 55.0 and spacing <= 120.0, "gather spacing outside target: %.1f" % spacing)
	print("GATHER census sites=%d mean_nearest=%.1fm kinds=%s biomes=%s time=%dms" % [sites.size(), spacing, kinds, biomes, Time.get_ticks_msec() - started])
	for invalid in ["", "hello", "0", "0_0_0", "01_2", "999999999999999999999_0", "999_999"]:
		_expect(planner.resolve(invalid).is_empty(), "accepted invalid id: " + invalid)
	_test_rewards()
	_test_capacity()
	if not sites.is_empty():
		_test_authority(world, sites[0])
		_test_view(world, sites[0])
	_test_art()
	world.enemy_director.free()
	world.gates.free()
	world.free()
	print("GATHER %s checks=%d failures=%d" % ["PASS" if failures.is_empty() else "FAIL", checks, failures.size()])
	for failure in failures: push_error(failure)
	get_tree().quit(0 if failures.is_empty() else 1)


func _test_rewards() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	var seen := {}
	for tier in range(1, 4):
		for kind: String in GatheringSpots.KINDS:
			for i in 300:
				var reward := GatheringSpots.rewards({kind = kind, tier = tier, beast = true}, rng)
				var total := 0
				for id: String in reward:
					total += int(reward[id])
					seen[id] = true
					_expect(Items.make(id) != null, "unknown item " + id)
				_expect(total >= 1 and total <= 3, "invalid reward size")
				_expect(kind != "glimmer" or tier > 1 or not reward.has("M_fragment"), "early fragment")
	_expect(seen.size() == 11, "missing raw material reward")


func _test_capacity() -> void:
	var stats := PlayerStats.new()
	stats.backpack = [null]
	_expect(GatheringServer.fits(stats, {M_herb = 3}), "empty slot rejected")
	_expect(not GatheringServer.fits(stats, {M_herb = 1, M_seed = 1}), "two materials fit one slot")
	var herb := Items.make("M_herb")
	herb.count = 15
	stats.backpack = [herb]
	_expect(not GatheringServer.fits(stats, {M_herb = 2}), "partial merge accepted")
	_expect(herb.count == 15, "capacity check mutated items")
	_expect(GatheringServer.fits(stats, {M_herb = 1}), "stack room rejected")
	stats.backpack = []
	_expect(not GatheringServer.fits(stats, {M_herb = 1}), "no backpack accepted")


func _test_authority(world: IslandWorld, site: Dictionary) -> void:
	var net := NetServer.new()
	var social := CaptureSocial.new()
	net.social.free()
	net.social = social
	var realm := RealmInstance.new(world._record)
	realm.world = world
	net.realms[world.realm_id] = realm
	var gather := net.gathering
	gather.server = net
	gather._rng.seed = 929
	var stats := PlayerStats.new()
	stats.backpack = [null, null, null]
	var pid := GameServer.add_player(stats)
	var p := {player_id = pid, account_id = 672, realm = world.realm_id, pos = site.pos, joined = true, dead = false, switching = false}
	net.peers[7] = p
	var xp := [0]
	stats.xp_gained.connect(func(n: int) -> void: xp[0] += n)
	var take := ["take", world.realm_id, str(site.id)]
	p.pos = site.pos + Vector3(20, 0, 0)
	gather.on_action(p, take)
	_expect(gather._depleted.is_empty() and stats.backpack.count(null) == 3, "remote gather paid")
	p.gather_next = 0.0
	p.pos = site.pos
	gather.on_action(p, ["take", "wrong_realm", str(site.id)])
	_expect(gather._depleted.is_empty(), "cross realm paid")
	p.gather_next = 0.0
	stats.backpack = []
	gather.on_action(p, take)
	_expect(gather._depleted.is_empty(), "full backpack depleted spot")
	_expect(social.sent.back()[1][5] == "Your backpack is full.", "missing full message")
	stats.backpack = [null, null, null]
	p.gather_next = 0.0
	gather.on_action(p, take)
	_expect(gather._depleted.has(672) and xp[0] == 3 and stats.backpack.count(null) < 3, "valid gather unpaid")
	var entry: Dictionary = gather._depleted[672].values()[0]
	var remaining := float(entry.until) - Net.now()
	_expect(remaining > 479.0 and remaining <= 900.0, "invalid respawn time")
	var before := Net.encode_items(stats.backpack)
	p.gather_next = 0.0
	gather.on_action(p, take)
	_expect(Net.encode_items(stats.backpack) == before and xp[0] == 3, "duplicate gather paid")
	# A second account can independently harvest the same spot.
	p.gather_next = 0.0
	p.account_id = 673
	gather.on_action(p, take)
	_expect(gather._depleted.has(673) and xp[0] == 6, "depletion leaked to another player")
	# Reconnect/new player record for the original account restores its cooldown.
	var reconnect := p.duplicate()
	reconnect.account_id = 672
	reconnect.gather_next = 0.0
	gather.on_action(reconnect, ["sync", world.realm_id, ""])
	_expect(social.sent.back()[1][4].has(site.id), "reconnect lost depletion")
	entry.until = Net.now() - 1.0
	gather._process(1.0)
	_expect(not gather._depleted.has(672) and gather._depleted.has(673), "regrowth removed wrong owner")
	GameServer.remove_player(pid)
	realm.bullets.free()
	realm._bag_spots.free()
	realm.free()
	net.fellowship.valley.free()
	net.fellowship.storage.free()
	for child: Node in [net.api, net.social, net.dungeons, net.realm_close, net.travel, net.campaigns,
		net.economy, net.pets, net.fellowship, net.progression, net.surface_port, net.fleet, net.gathering]: child.free()
	net.free()


func _test_view(world: IslandWorld, site: Dictionary) -> void:
	var old_mode: int = Net.mode
	var old_client := Net.client
	Net.mode = Net.Mode.CLIENT
	Net.client = NetClient.new()
	Net.client.world = world
	world.server_build = false
	var view := CaptureView.new()
	view.world = world
	add_child(view)
	# update streams one cell each frame, never a world-wide node list.
	for i in 30: view.update(site.pos)
	_expect(view._sites.size() <= 25 and view._queue.is_empty(), "unbounded stream ring")
	var own: Dictionary = view._sites[site.cell]
	_expect(not own.target.enabled and own.target.hold and own.target.instant, "gather target is not a held action")
	view._receive(["gathering", world.realm_id, world.generator.realm_seed, "sync", {}])
	_expect(own.target.enabled, "sync did not enable fresh target")
	view._receive(["gathering", "other_realm", world.generator.realm_seed, "taken", site.id, 600.0, {M_herb = 2}])
	_expect(own.target.enabled, "stale realm event applied")
	view._receive(["gathering", world.realm_id, world.generator.realm_seed, "taken", site.id, 600.0, {M_herb = 2}])
	_expect(not own.target.enabled and not own.parts[1].visible, "depleted target remained live/glowing")
	_expect(own.parts[0].get_instance_shader_parameter("tint") != Color.WHITE, "depleted prop not dimmed")
	_expect(view.messages == ["+2 Herbs"] and view.bursts == 1, "missing client gather feedback")
	view._receive(["gathering", world.realm_id, world.generator.realm_seed, "grown", site.id])
	_expect(own.target.enabled and own.parts[1].visible, "regrowth did not restore target/glow")
	view._pending[site.id] = Net.now() + 4.0
	view._receive(["gathering", world.realm_id, world.generator.realm_seed, "error", site.id, "Your backpack is full.", 0.0])
	_expect(own.target.enabled and not view._pending.has(site.id), "capacity refusal left target stuck")
	view.update(site.pos + Vector3(900, 0, 900))
	_expect(not view._sites.has(site.cell), "distant site not retired")
	view.free()
	Net.client.free()
	Net.client = old_client
	Net.mode = old_mode
	world.server_build = true
	var server_view := GatheringView.new()
	server_view.world = world
	add_child(server_view)
	_expect(server_view._meshes.is_empty(), "server loaded gathering visuals")
	server_view.free()


func _test_art() -> void:
	for kind: String in GatheringSpots.KINDS:
		var dimensions := Vector3i.ZERO
		for suffix: String in ["", "_glow"]:
			var path := "res://props/surface/gathering/" + kind + suffix + ".vox"
			var data := VoxModel.load_vox(path)
			_expect(data.size() == 2, "invalid prop " + path)
			if data.size() != 2: continue
			var size: Vector3i = data[0].get_size()
			if suffix == "": dimensions = size
			else: _expect(size == dimensions, "mismatched glow frame " + kind)
			var mesh := VoxModel.mesh_from_buffer(data[0], data[1])
			_expect(mesh != null and mesh.get_surface_count() > 0, "empty prop " + path)


func _expect(condition: bool, message: String) -> void:
	checks += 1
	if not condition: failures.append(message)
