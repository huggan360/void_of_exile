extends Node3D
## CPU regression checks under the dummy renderer. This explicitly builds the
## real beam meshes/materials; headless play normally skips cosmetic effects.

var failures := 0
var checks := 0

class TestModel:
	extends Node3D
	func animate(_speed: float, _delta: float) -> void: pass

class TestPlayer:
	extends Player
	func _ready() -> void:
		model = TestModel.new()
		camera = Camera3D.new()
		for node in [model, camera, shield, aura, charge_effect, status_visuals, aim_marker, _torch]: add_child(node)
		set_process(false)
		set_physics_process(false)

class TestRemote:
	extends RemotePlayer
	func _ready() -> void:
		model.free()
		model = TestModel.new()
		for node in [model, shield, aura, status_visuals]: add_child(node)
		set_process(false)
		set_physics_process(false)

class TestClient:
	extends NetClient
	var target := Vector3.ZERO
	func player_state(_player_id: int) -> Array:
		return [target, 0.0, 0.0, 0]

func expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	GameAudio._disabled = true
	var player := TestPlayer.new()
	player.stats = PlayerStats.new()
	player.stats.gear.spell = Items.make("G7_spell")
	player.stats.mp = 100.0
	player.player_id = GameServer.add_player(player.stats)
	add_child(player)
	player._aim_point = Vector3(0, 0, -20)
	Input.action_press("magic")
	player._update_magic(1.0 / 60.0)
	var beam := player._beam_visual
	expect(is_instance_valid(beam), "Holding a beam spell creates its visual")
	beam._build_visuals()
	beam.set_process(false)
	var continuous := true
	var follows_hand := true
	var geometry_matches := true
	var previous_open := 0.0
	for i in 65:
		await get_tree().physics_frame
		player._update_magic(1.0 / 60.0)
		player._phys_prev = player.global_position
		player.position.x += 0.025
		player._smooth_ok = true
		# Exercise more than one render update per damage/movement tick.
		for frame in 2:
			player._process(1.0 / 120.0)
			beam._process(1.0 / 120.0)
			continuous = continuous and beam == player._beam_visual and beam.visible and beam._open >= previous_open
			previous_open = beam._open
			follows_hand = follows_hand and beam.global_position.is_equal_approx(player.model.to_global(Player.BOW_HAND))
			geometry_matches = geometry_matches and beam._tube.to_global(Vector3(0, -0.5, 0)).is_equal_approx(beam._from)
			geometry_matches = geometry_matches and beam._tube.to_global(Vector3(0, 0.5, 0)).is_equal_approx(beam._to)
	expect(continuous and is_equal_approx(beam._open, 1.0), "Walking and payment ticks never restart the opening animation")
	expect(follows_hand, "Every render frame starts the beam at the smoothed hand")
	expect(geometry_matches, "Tube transform spans the endpoints throughout movement")
	expect(beam._embers.emitting and beam._swings.any(func(s: MeshInstance3D) -> bool: return s.visible), "An open channel emits embers and displays swing arcs")
	var cast_origin := player.model.global_position + player.up_direction * Player.SHOT_HEIGHT
	expect(is_equal_approx(cast_origin.distance_to(beam._to), SpellActions.REACH), "An unobstructed channel reaches the spell's full range")
	expect(player.stats.mp < 97.0, "Channel continues paying for damage ticks")
	# A real obstacle must clip the visual ray from the rendered hand.
	var wall := StaticBody3D.new()
	wall.collision_layer = Player.OBSTACLE_LAYER
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(30, 5, 0.5)
	collider.shape = box
	wall.add_child(collider)
	wall.position = Vector3(0, 1, -3)
	add_child(wall)
	await get_tree().physics_frame
	await get_tree().physics_frame
	player._process(1.0 / 60.0)
	expect(is_equal_approx(beam._to.z, -2.75) and beam._length < SpellActions.REACH, "Beam ends at the obstacle it hits")
	Input.action_release("magic")
	player._update_magic(1.0 / 60.0)
	expect(not beam.visible and player._beam_until == 0, "Releasing magic stops the channel immediately")
	await get_tree().physics_frame
	Input.action_press("magic")
	GameServer._players[player.player_id].beam_ready = 0
	player._update_magic(1.0 / 60.0)
	player._process(1.0 / 60.0)
	expect(beam == player._beam_visual and beam._open == 0.0, "A new hold reuses the beam and opens once again")
	beam._process(1.0 / 60.0)
	player.stats.mp = 0.0
	player._beam_until = Time.get_ticks_msec() - 1
	player._update_magic(1.0 / 60.0)
	player._process(1.0 / 60.0)
	expect(not beam.visible, "A channel expires when its next tick cannot be paid")
	Input.action_release("magic")
	# The real event dispatcher must refresh the same remote beam per caster.
	var client := TestClient.new()
	Net.client = client
	var remote := TestRemote.new()
	remote.player_id = 123
	add_child(remote)
	client._remote[123] = remote
	client._apply([Net.now(), "beam", Vector3.UP, Vector3(0, 1, -9), Color.CYAN, 123])
	var remote_beam := remote._beam_visual
	remote_beam._build_visuals()
	remote_beam.set_process(false)
	var remote_continuous := true
	previous_open = 0.0
	for i in 40:
		await get_tree().physics_frame
		client.target.x += 0.03
		if i % 12 == 0:
			client._apply([Net.now(), "beam", Vector3.UP, Vector3(client.target.x, 1, -9), Color.CYAN, 123])
		remote._process(1.0 / 60.0)
		remote_beam._process(1.0 / 60.0)
		remote_continuous = remote_continuous and remote._beam_visual == remote_beam and remote_beam.visible and remote_beam._open >= previous_open
		previous_open = remote_beam._open
	expect(remote_continuous and remote_beam._open == 1.0, "Remote damage events retain one fully open beam while walking")
	expect(remote_beam._from.is_equal_approx(remote.model.to_global(Player.BOW_HAND)), "Remote beam follows the interpolated hand")
	remote._beam_until = Time.get_ticks_msec() - 1
	remote._process(1.0 / 60.0)
	expect(not remote_beam.visible, "Remote beam stops when channel events cease")
	client.free()
	Net.client = null
	GameServer.remove_player(player.player_id)
	player.queue_free()
	remote.queue_free()
	wall.queue_free()
	await get_tree().process_frame
	print("BEAM CHANNEL: %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)
