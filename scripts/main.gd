extends Node3D
## Runs the game: opens on a static start screen, then
## travels between worlds through a quick fade and loading screen,
## keeps the atmosphere and fog of war in step with
## the biome, and connects the character's stats to the HUD (levels, XP, damage).
##
## Main is the client: it joins the server (GameServer) as a player, sends
## where the player is and what they do, and shows what the server says.
## Characters, loot, XP and rewards are the server's; nothing here changes
## them directly. Nothing pauses: the game menu only locks your input.
##
## Everything needs a Void Realms account (Account): Singleplayer starts a
## server of your own on this computer and joins it; Servers joins a
## dedicated server (see Net). Either way the character is the account's,
## every trip goes through the server, enemies are the server's (shown here
## as mirrors), and dying ends the character for good: its record shows,
## then you pick or make another one. Characters are changed in the Tavern
## (the picker top left). The offline mode only remains for debug runs.
##
## Keys: C toggles the stats tab, Tab (hold) opens the backpack, Escape opens
## the game menu.
## Development: F3 toggles SDFGI, F4 toggles
## fog of war, F6 gives 100 XP, F7 deals a test hit of 25, F9 throws Realm 1
## away so the server generates a new one.
## Debug: run with  -- --shot=/path/out.png [--world=realm] [--biome=Name]
## [--feature=type] [--pos=X,Y,Z] [--closeup] [--zoom=N] [--walk=X,Y]
## [--aim=DX,DZ] [--aim-obstacle] [--shoot] [--nofog] [--destroy-test] [--shield] [--levelup]
## [--stats] [--tooltip] [--equip=G5_bow,...] [--ring] [--inventory]
## [--charge=SECONDS] [--after=SECONDS] (hold right click; shot taken
## `after` seconds after release, default 0.12)
## [--charging=SECONDS] (shot taken while still holding)
## [--goblins] (stand near the closest goblin pack) [--pack=ID] [--near=M]
## (stand M meters from the closest pack of that type; use with --biome)
## [--fight=SECONDS] (shoot the nearest enemy for a while)
## [--ripple=METERS] (an enemy warp ripple starts that far away; shot taken
## `after` seconds later; add --shield to see the shield brace)
## [--bags] (one loot bag of every color around you, standing on a gray one)
## [--clash=METERS] (also casts your ring at the same time, to see the rings
## clash; --ripple-damage=N sets the ripple's strength; needs a tier 4+ spell)
## [--title] [--menu] (the start screen / game menu) [--servers [--login=U:P]] (the server list) [--loading] (the loading
## screen) [--jump=SECONDS] [--jump-out=SECONDS] (partway into / out of
## the loading fade) [--travel=DEST] (a whole trip, e.g. realm_1; shot on arrival)
## [--boss[=blue|frost|lava|desert|dark]] (stand near that stronghold's boss;
## default Blue Dragon) [--boss-hp=N] (its base health, for quick tests)
## [--hatch] (break its shell at once) [--boss-phase=N] (skip to phase N: 1-3)
## [--interact=smith|magician|baker] [--accept-interaction] (home service review)
## [--prompts] (beside a Tavern bench: the small prompt, saved as <shot>_single.png,
## then seated on it with the seat menu, a tap challenge and some key help)
## [--godmode] (take no damage) [--wait=SECONDS] (before the shot; default 4)
## to save a screenshot after the world loads and quit. Debug runs skip the
## start screen and travel without the transition.
## Online test: -- --online=HOST[:PORT] --login=USER:PASS [--account=URL]
## [--realm] [--goblins] [--fight=SECONDS] [--online-wait=SECONDS] [--online-shot=PATH]
## logs in, joins, optionally goes into a realm and fights, prints a report and quits.

const DEBUG_FIRE_DELAY := 0.36
const XP_PER_OBSTACLE := 3
## Demo: start with a Backpack strapped on, one of every gear item in it,
## and a few elixirs in the quickslots.
const DEMO_ALL_ITEMS := true

var world: GameWorld
var player := Player.new()
var fog_of_war := FogOfWar.new()
var _pipeline_warmup := preload("res://scripts/effects/pipeline_warmup.gd").new()
var atmosphere := Atmosphere.new()
var arrows := Arrows.new()
var stats: PlayerStats  # our character, as the server has it (read only)
var enemy_bullets := EnemyBullets.new()
var xp_orbs := XpOrbs.new()
var loot_bags := LootBags.new()
var hud: Hud
var transition := Transition.new()
var _world_loader := WorldLoader.new()
var _preparing_world := false
var _menu_only := false
var _world_generation := 0
var _async_world_build := false
var low_health := LowHealthOverlay.new()
var menus := Menus.new()
var _traveling := false
var _unstuck_at := -100.0
var _dead := false  # online: our character died, waiting for the next one
var _switching := false
var _creating_character := false
var _connecting := false
## Bumped by Cancel on the join screen: a join in progress checks it after
## every wait and stops if it changed.
var _join_token := 0
var _join_singleplayer := false
var _singleplayer_pid := 0
var _beat_at := 0  # next singleplayer heartbeat (msec)
var _death_record := {}

var _args := {}


var boss_introduction := BossIntroduction.new()
## Chat, friends, the party (see SocialClient), and its campaign in the world.
var social := SocialClient.new()
var campaign := CampaignClient.new()
var _name_timer := 0.0

func _ready() -> void:
	# The game started as a Singleplayer server (see _start_singleplayer):
	# exported builds can't be given another scene on the command line.
	if "--dedicated" in OS.get_cmdline_user_args() or OS.get_executable_path().get_file().to_lower().begins_with("voidofexileserver"):
		set_process(false)
		set_process_unhandled_input(false)
		get_tree().change_scene_to_file.call_deferred("res://scenes/server/dedicated.tscn")
		return
	# The project is still called "Voxel Realms" (its data folder keeps that name); players see the game's.
	get_window().title = "Void of Exile"
	get_tree().node_added.connect(_readable_world_label)
	add_child(WorldLabels.new())
	_setup_input()
	_parse_args()

	add_child(atmosphere)
	player.player_id = GameServer.join(DEMO_ALL_ITEMS)
	stats = GameServer.character(player.player_id)
	player.stats = stats
	add_child(player)
	add_child(player.aim_marker)
	add_child(GameCursor.new())
	add_child(fog_of_war)
	add_child(arrows)
	add_child(enemy_bullets)
	add_child(xp_orbs)
	add_child(loot_bags)
	loot_bags.local_player = player
	enemy_bullets.players = [player]
	xp_orbs.player = player
	atmosphere.fog_of_war = fog_of_war
	atmosphere.attach_particles(player)
	arrows.exclude = [player.get_rid()]
	player.shot.connect(_on_shot)
	player.ring_cast.connect(_on_ring_cast)
	arrows.hit.connect(_on_projectile_hit)
	arrows.ended.connect(_on_shot_burst)
	stats.changed.connect(player.refresh_gear)
	player.refresh_gear()

	hud = Hud.new(stats, player)
	hud.loot = loot_bags
	add_child(hud)
	stats.consumed.connect(_on_consumed)
	stats.leveled_up.connect(_on_level_up)
	GameServer.player_died.connect(_on_died)

	low_health.stats = stats
	add_child(low_health)
	add_child(menus)
	add_child(boss_introduction)
	add_child(social)
	campaign.social = social
	campaign.main = self
	add_child(campaign)
	hud.add_social(social, _body_of)
	hud.quest_markers = campaign.markers
	social.goto.connect(func(place: String, at: Vector3) -> void:
		if _dead: return
		# Already there: move within the world instead of loading it again.
		if at.is_finite() and is_instance_valid(world) and world.realm_id == place: _warp.call_deferred(at)
		else: travel.call_deferred(place, at))
	social.warp.connect(_warp)
	AppSettings.graphics_changed.connect(func() -> void:
		if is_instance_valid(world) and world is IslandWorld and is_instance_valid(player.terrain_viewer):
			player.terrain_viewer.view_distance = roundi(128 * GraphicsSettings.view_scale()))
	social.space_unlocked.connect(func() -> void:
		hud.toasts.push("The way to Space is open! Find the Skyward Launch Pad south of Hearthwick.", UIStyle.GOLD, 10.0))
	social.join_requested.connect(join_friend)
	# Moderation (ModerationServer): reports, gifts and messages from the developers.
	social.report_requested.connect(_open_report)
	social.report_done.connect(func(ok: bool, text: String) -> void: if ok: hud.toasts.push(text, UIStyle.GOOD, 6.0))
	social.gift_received.connect(func(gift: Dictionary) -> void: GiftDialog.offer(hud, social, player.stats, gift))
	social.gift_done.connect(func(_id: int, ok: bool, _text: String) -> void: if ok: hud.toasts.push("Gift claimed. It's in your backpack.", UIStyle.GOOD, 5.0))
	social.dev_message.connect(func(from: String, text: String) -> void: hud.toasts.push("%s: %s" % [from, text], UIStyle.ACCENT, 12.0))
	add_child(transition)
	add_child(_world_loader)
	add_child(_pipeline_warmup)
	add_child(FrameBudget.new())  # streaming budgets follow the frame rate
	_world_loader.progress_changed.connect(transition.set_progress)
	menus.singleplayer_pressed.connect(_start_singleplayer)
	menus.join_requested.connect(_join_server)
	menus.joining.cancel_requested.connect(_cancel_join)
	menus.leave_pressed.connect(func() -> void: _return_offline("You left."))
	menus.quit_pressed.connect(_quit)
	menus.unstuck_pressed.connect(_unstuck)
	menus.report_pressed.connect(func() -> void:
		await menus.close()
		_open_report(""))
	menus.closed.connect(func() -> void: player.input_locked = _traveling or _dead)
	get_tree().auto_accept_quit = false
	hud.picker.switch_requested.connect(_switch_character)
	hud.picker.new_requested.connect(_new_character)
	hud.picker.record_requested.connect(func(record: Dictionary) -> void:
		hud.add_dialog(DeathRecord.new(record, true, "Close")))

	if _args.has("play-winter"):
		_start_winter_play()
		return
	if _args.has("play-dungeon"):
		_start_dungeon_play()
		return
	if _args.has("play-space"):
		_prepare_manual_archer()
		_load_world(SpaceWorld.REALM, {id = SpaceWorld.REALM, seed = 0, destroyed = [], space = true, intro = _args.has("intro")})
		hud.toasts.push("Space (offline preview). Command table: launch a ship.", UIStyle.GOOD, 7.0)
		return
	if _args.has("watch-dungeon"):
		GameServer.debug_godmode = true
		var watched := str(_args["watch-dungeon"])
		if not Dungeons.DEFINITIONS.has(watched) or watched == "theory_of_everything": watched = "goblins_cave"
		var preview := "dng_%s_preview" % watched
		_load_world(preview, Dungeons.record(preview, watched, int(_args.get("seed", "4217"))))
		var watcher = load("res://tools/boss_watch/goblin_watcher.gd").new()
		watcher.game = self
		add_child(watcher)
		return
	if _args.has("watch-boss"):
		var key: String = str(_args["watch-boss"])
		if not BOSS_ARGS.has(key) and not BiomeLords.LORDS.has(key): key = "blue"
		WorldServer.save_dir = "user://boss_watch/"
		WorldServer.reset_realm("boss_watch_"+key)
		_load_world("boss_watch_"+key)
		var watcher = load("res://tools/boss_watch/fight_watcher.gd").new()
		watcher.game = self
		watcher.key = key
		add_child(watcher)
		return
	if _args.has("watch-cutscene"):
		var cutscene_watcher = load("res://tools/cutscene_watch/cutscene_watcher.gd").new()
		cutscene_watcher.game = self
		cutscene_watcher.key = str(_args["watch-cutscene"])
		add_child(cutscene_watcher)
		return
	if _args.has("online"):
		_load_world("hall")
		_debug_online()
		return
	if _args.has("shot"):
		_load_world("realm_1" if _args.get("world", "") == "realm" else "hall")
		_take_screenshot()
		return
	# The start menu is entirely 2D. Build a world only after joining a game.
	_set_menu_only(true)
	# The intro compiles every shader and effect (PipelineWarmup) behind a
	# loading bar before the logo moves into the menu.
	var intro := preload("res://scripts/ui/launch_intro.gd").new()
	intro.warmup = _pipeline_warmup
	add_child(intro)
	menus.prepare_startup()
	intro.play(menus)
	await intro.finished
	if not await Account.refresh():
		menus.show_login(false)


## Disable gameplay processing and the viewport's 3D pass behind static menus.
func _set_menu_only(active: bool) -> void:
	_menu_only = active
	get_viewport().disable_3d = active
	atmosphere.set_world_visible(not active)
	var mode := Node.PROCESS_MODE_DISABLED if active else Node.PROCESS_MODE_INHERIT
	for node: Node in [player, player.aim_marker, atmosphere, fog_of_war, arrows,
			enemy_bullets, xp_orbs, loot_bags, hud, low_health, campaign]:
		node.process_mode = mode
	if active:
		player.input_locked = true
		hud.hide()
		GameAudio.clear_world_context()


## A human-controlled development session, isolated by its launcher data folder.
func _prepare_manual_archer() -> void:
	GameServer.debug_godmode = false
	stats.class_id = "archer"
	stats.reset()
	stats.gear = {weapon = Items.make("G8_bow"), armor = Items.make("D_cloak_ofiron"),
		spell = Items.make("D_spell_oftheblue"), bonus = Items.make("G8_bonus_flame")}
	stats.add_backpack()
	stats.give(["D_bow_offrost", "D_bow_ofstorm", "D_bow_ofiron", "D_bow_dragon", "D_bow_Fallenwoods",
		"G8_cloak", "D_cloak_silvershield", "D_spell_ofthedivine", "D_spell_ofstorm",
		"D_bonus_crucifix_ofiron", "G8_bonus_eye", "G8_bonus_crystal"].map(func(id: String) -> Item: return Items.make(id)).filter(func(item: Item) -> bool: return item != null))
	for index in PlayerStats.QUICKSLOTS:
		stats.quick[index] = Items.make("elixir_hp" if index == 0 else "elixir_mp")
		stats.quick[index].count = stats.quick[index].stack_max
	stats.level = PlayerStats.MAX_LEVEL
	stats.developer_max_stats()
	player.refresh_gear()
	menus.hide_all()
	hud.show()
	player.input_locked = false


func _start_dungeon_play() -> void:
	_prepare_manual_archer()
	var id := str(_args.get("play-dungeon", "goblins_cave"))
	if not Dungeons.DEFINITIONS.has(id): id = "goblins_cave"
	var realm := "dng_%s_manual" % id
	_load_world(realm, Dungeons.record(realm, id, int(_args.get("seed", "4217"))))
	hud.toasts.push("Level 50 archer - maxed stats and endgame gear. Tab: spare gear, F/G: potions.", UIStyle.GOOD, 7.0)
	print("[play] Ready in ", id, " as a maxed archer; gear ", stats.gear.values().map(func(item: Item) -> String: return item.id))


## Chapter-two checkpoint for a human-controlled local play session.
func _start_winter_play() -> void:
	_prepare_manual_archer()
	stats.home = "Snowbell"
	stats.give([Items.make("key_crown_of_the_rime"), Items.make("story_clue"), Items.make("story_ice_card")])
	var realm := Campaigns.realm_id(0, "frozen_whisper")
	WorldServer.reset_realm(realm)
	var chapter := Campaigns.get_def("frozen_whisper")
	social.party_at = Time.get_ticks_msec() / 1000.0
	social.party = {id = 1, leader = social.my_name, members = [{player_id = player.player_id,
		name = social.my_name, leader = true, class_id = "archer", level = 50, dead = false, place = "Crown of the Rime"}],
		campaign = {id = "frozen_whisper", title = chapter.title, owner = 0, status = "active", realm = realm,
			tavern = Campaigns.tavern_id(0, "frozen_whisper"), step = Campaigns.step_index("frozen_whisper", "stronghold"),
			count = 0, needed = 1, side_step = 0, side_done = true, done_objects = [], elapsed = 0.0, deaths = 0,
			revealed = ["tobias", "halvard"], objective = {}, side_objective = {}, links = []}}
	social.local_campaign_requested.connect(_manual_winter_action)
	stats.changed.connect(_manual_winter_inventory)
	_load_world(realm, {}, _winter_gate_spawn)
	(world as IslandWorld).enemy_director.enemy_killed.connect(_manual_winter_killed)
	hud.toasts.push("Chapter 2 - the Crown of the Rime key is in your backpack. E: talk to the gate lock.", UIStyle.GOOD, 8.0)
	print("[play] Chapter 2 ready outside winter gate at ", player.global_position, "; level ", stats.level,
		"; key ", not stats.find_item("key_crown_of_the_rime").is_empty())


func _winter_gate_spawn(place: GameWorld) -> Vector3:
	var island := place as IslandWorld
	for fort in island.generator.strongholds:
		if fort.biome_id != Biomes.FOSEN: continue
		var gate: Node3D = island.gates.entries[fort.center].root
		var at := gate.to_global(Vector3(0.5, 0, -38.0))
		at.y = island.ground_height(at.x, at.z)
		return at
	return place.spawn_point


func _manual_winter_killed(enemy: Enemy) -> void:
	var checkpoint := social.campaign_state()
	if enemy.def.id != "rimeheart_prism" or int(checkpoint.step) != Campaigns.step_index(checkpoint.id, "stronghold"): return
	checkpoint.step = Campaigns.step_index(checkpoint.id, "shard")
	checkpoint.chest = GameServer.spawn_bag(world.realm_id, [Items.make("story_clue")], enemy.global_position, GameServer.PUBLIC, "story")
	var chest := GameServer.bag(int(checkpoint.chest))
	checkpoint.objective = {world = world.realm_id, pos = chest.pos}
	social.party_changed.emit()


func _manual_winter_inventory() -> void:
	var checkpoint := social.campaign_state()
	if checkpoint.is_empty() or int(checkpoint.step) != Campaigns.step_index(checkpoint.id, "shard"): return
	var piece := stats.find_item("story_clue")
	if piece.is_empty() or stats.item_at(piece).count < 2: return
	checkpoint.step = Campaigns.step_index(checkpoint.id, "return")
	checkpoint.objective = {}
	social.party_changed.emit()


func _manual_winter_action(args: Array) -> void:
	var checkpoint := social.campaign_state()
	if args.size() < 2 or args[0] != "quest" or args[1] != "npc:halvard": return
	if int(checkpoint.step) != Campaigns.step_index(checkpoint.id, "return"): return
	if is_instance_valid(hud.interaction.target):
		hud.interaction.target.response = str(Campaigns.step_def(checkpoint.id, int(checkpoint.step)).say)
	checkpoint.status = "done"
	hud.toasts.push("Chapter 2 complete!", UIStyle.GOOD, 5.0)
	social.party_changed.emit()


## What the loading screen calls a place.
static func place_name(destination: String) -> String:
	if Dungeons.is_dungeon(destination):
		for id: String in Dungeons.DEFINITIONS:
			if destination.begins_with("dng_" + id + "_"): return Dungeons.definition(id).name
		return "Dungeon"
	if Campaigns.is_tavern(destination):
		return "The Tavern"
	if PetYardWorld.is_pet_yard(destination):
		return "Pet Yard"
	if FellowshipValleyWorld.is_valley(destination):
		return "Fellowship Valley"
	if ChambersWorld.is_chambers(destination):
		return "Chambers"
	if destination == TravelMapServer.PLACE:
		return "The Travel Map"
	if SpaceWorld.is_space(destination):
		return "The Space"
	if destination == "castle" or Campaigns.is_castle(destination):
		return "The Hollow Castle"
	# A tale's private realm is still the Surface to the player.
	return "The Surface"


## Travel fades directly through loading, then reveals the prepared destination.
## An explicit `at` places the player at a teleport destination.
## A ship boarding or exit is under way behind a black screen: fade back up
## once we have moved (or after a moment, if the move was refused).
var _ship_move_until := 0
var _ship_moved := false
var _was_aboard := false

func expect_ship_move() -> void:
	_ship_move_until = Time.get_ticks_msec()+2500
	_ship_moved = false
	_ship_move_from = player.global_position

var _ship_move_from := Vector3.ZERO

func _update_ship_fade() -> void:
	var aboard := SpaceLayout.pocket_at(player.global_position)>=0
	if aboard!=_was_aboard:
		_ship_moved = true
		# The ground may still be building where we arrived: give it time.
		if _ship_move_until!=0: _ship_move_until = maxi(_ship_move_until, Time.get_ticks_msec()+4000)
	_was_aboard = aboard
	# Moved within the same place (the Lantern Spire's attendant).
	if _ship_move_until!=0 and player.global_position.distance_to(_ship_move_from)>20.0: _ship_moved = true
	if _ship_move_until==0 or not transition.is_black(): return
	if (_ship_moved and not player.frozen) or Time.get_ticks_msec()>_ship_move_until:
		_ship_move_until = 0
		transition.fade_from_black(0.45)

## Set by the launch pad or a descending ship just before travelling: which
## arrival this is ("launch" up to Space, "descend" down to the pad).
var _port_arrival := ""
var _ship_travel := false
var _ship_view_state := {}
var _offline_ship_transfer := {}

func set_port_arrival(kind: String) -> void:
	_port_arrival = kind
	if player.spatial_controller is SpaceTraversal:
		var view := player.spatial_controller as SpaceTraversal
		_ship_view_state = {yaw = player.camera_yaw, pitch = view.look_pitch, mode = view.camera_mode, cockpit = view._cockpit}
	if not Net.is_client():
		var source: SpaceWorld = world if world is SpaceWorld else world.surface_ships if world is IslandWorld else null
		var vessel := source.ship_in_slot(SpaceLayout.pocket_at(player.global_position)) if source else null
		if vessel:
			_offline_ship_transfer = {cups = Leisure.ship_tables(source.realm_id, vessel), wire = vessel.wire().duplicate(true), smoking = vessel.smoking.duplicate(),
				imported = {}, passengers = {player.player_id: player.global_position-SpaceLayout.pocket_origin(vessel.slot)}}

## A gate was walked into. The Tavern's realm gate and the valley's waygate
## lead onto the travel map (TravelMapScreen): online the character leaves its
## world through the loading screen (TravelMapWorld, realm "map"); offline the
## map opens over the world. Every other gate leads straight on.
func _on_portal(dest: String) -> void:
	if dest == TravelMapServer.PLACE or (world is HallWorld and dest == "realm_1" and not (world as HallWorld).campaign_tavern):
		if _traveling or _dead or world is TravelMapWorld: return
		_map_from = world.realm_id if is_instance_valid(world) else "hall"
		if Net.is_client():
			travel.call_deferred(TravelMapServer.PLACE)
		elif get_tree().get_nodes_in_group("travel_map_screen").is_empty():
			TravelMapScreen.open(self, _map_from, true)
		return
	travel.call_deferred(dest)

## Where the player stepped onto the travel map from (Esc goes back there).
var _map_from := ""

func travel(destination: String, at := Vector3.INF, cinematic_departure := false) -> void:
	if _traveling or _dead:
		return
	if PetYardWorld.is_pet_yard(destination) and not Net.is_client():
		hud.toasts.push("The Pet Yard opens when you play online or in Singleplayer.", UIStyle.HP_LIGHT, 3.0)
		return
	if ChambersWorld.is_chambers(destination) and not Net.is_client():
		hud.toasts.push("The Chambers open when you play online or in Singleplayer.", UIStyle.HP_LIGHT, 3.0)
		return
	if FellowshipValleyWorld.is_valley(destination) and not Net.is_client():
		hud.toasts.push("Fellowship Valley opens when you play online or in Singleplayer.", UIStyle.HP_LIGHT, 3.0)
		return
	_traveling = true
	if Campaigns.is_tavern(destination):
		GameServer.set_tavern_escape(player.player_id, true)
		if Net.is_client(): Net.client.send_action("tavern_escape", [true])
	_ship_travel = cinematic_departure or _port_arrival in ["launch", "descend"]
	boss_introduction.cancel()
	if world is CastleWorld and is_instance_valid(world.encounter): world.encounter._restore_camera()
	player.input_locked = true
	if menus.is_open(): menus.hide_all()
	hud.visible = false
	var original_client := Net.client
	var original_generation := _world_generation
	if not _args.has("qa-quick"):
		# The realm gate and public worlds lead a party in an active tale into
		# its own Surface or Space (CampaignServer.private_destination).
		var shown := destination
		var camp := social.campaign_state()
		if destination in ["realm_1", "campaign"] and str(camp.get("status", "")) == "active":
			shown = CampaignClient.gate_world(camp)
		await transition.fade_in(place_name(shown))
	if original_client!=Net.client or original_generation!=_world_generation: return
	var record := {}
	if Net.is_client():
		record = await Net.client.enter(destination)
		if record.has("error"):
			hud.visible = true
			if not _args.has("qa-quick"): await transition.reveal()
			_end_tavern_escape()
			player.input_locked = false
			hud.toasts.push(record.error, UIStyle.HP_LIGHT, 3.0)
			_traveling = false
			_ship_travel = false
			_port_arrival = ""
			boss_introduction.clear_world()
			return
	if not await _load_world_async(destination,record):
		_preparing_world = false
		if is_instance_valid(world): world.process_mode = Node.PROCESS_MODE_INHERIT
		hud.visible = true
		if not _args.has("qa-quick"): await transition.reveal()
		_end_tavern_escape()
		player.input_locked = _dead
		_traveling = false
		_ship_travel = false
		_port_arrival = ""
		return
	var port := str(record.get("port", _port_arrival))
	if cinematic_departure and not Net.is_client(): port = "rocket"
	_port_arrival = ""
	if not Net.is_client() and not _offline_ship_transfer.is_empty():
		var target: SpaceWorld = world if world is SpaceWorld else world.surface_ships if world is IslandWorld else null
		if target:
			var vessel := target.accept_transfer(_offline_ship_transfer, "surface_landing" if target is SurfaceShipWorld else "flying")
			if vessel: record.arrival_pos = target.pocket_point(vessel.slot, _offline_ship_transfer.passengers[player.player_id])
		_offline_ship_transfer = {}
	if record.has("arrival_pos"): at = record.arrival_pos
	elif port=="rocket" and world is IslandWorld:
		at = (world as IslandWorld).home_point(stats.home)
		if not at.is_finite(): at = world.spawn_point
	if world is IslandWorld and SpaceLayout.pocket_at(at)>=0 and is_instance_valid(world.surface_ships):
		player.set_spatial_world(world.surface_ships)
	if at != Vector3.INF and (world.is_walkable(at) or (world is IslandWorld and SpaceLayout.pocket_at(at)>=0)):
		_place_player(at if record.has("arrival_pos") else Vector3(at.x, world.ground_height(at.x, at.z), at.z))
	if _ship_travel and player.spatial_controller is SpaceTraversal:
		var view := player.spatial_controller as SpaceTraversal
		player.camera_yaw = float(_ship_view_state.get("yaw", player.camera_yaw))
		view.look_pitch = float(_ship_view_state.get("pitch", view.look_pitch))
		view.camera_mode = int(_ship_view_state.get("mode", view.camera_mode))
		view._cockpit = bool(_ship_view_state.get("cockpit", true))
	if port=="descend" and world is IslandWorld and is_instance_valid(world.surface_ships):
		world.surface_ships.begin_arrival(player.player_id)
	await _arrive()


func _end_tavern_escape() -> void:
	GameServer.set_tavern_escape(player.player_id, false)
	if Net.is_client(): Net.client.send_action("tavern_escape", [false])


## Wait for presentation readiness, then reveal the destination.
func _arrive() -> void:
	await get_tree().process_frame
	while player.frozen or (is_instance_valid(world) and not world.is_presentation_ready()):
		await get_tree().process_frame
	await _pipeline_warmup.prepare(transition.set_progress)
	await _pipeline_warmup.settle()
	# Complete progress only after terrain and presentation are ready.
	transition.set_progress(0.95)
	if not _args.has("qa-quick"):
		await transition.reveal()
	_ship_travel = false
	# On the travel map the character waits unseen and still under the map.
	var on_map := world is TravelMapWorld
	hud.visible = not on_map
	player.visible = not on_map
	_async_world_build = false
	if is_instance_valid(world): world.set_meta("asynchronous_load",false)
	GameServer.grant_arrival_protection(player.player_id)
	GameServer.set_tavern_escape(player.player_id, false)
	if Net.is_client(): Net.s_action.rpc_id(1, "arrived", [])
	player.input_locked = _dead or on_map
	_traveling = false


## Builds every creature's meshes once, while the loading screen is up (the
## Blue Dragon alone is a few hundred thousand voxels).
func _preload_creatures() -> void:
	for id in Enemies.all_ids():
		CreatureModel.preload_creature(Enemies.get_def(id).model,true)


## Swaps in another world (no transition).
## online_record: the place the server gave us (online only).
func _load_world_async(destination: String, online_record := {}) -> bool:
	_world_generation += 1
	var generation := _world_generation
	_preparing_world = true
	if is_instance_valid(world): world.process_mode = Node.PROCESS_MODE_DISABLED
	var record: Dictionary = online_record if Net.is_client() or online_record.has("dungeon") else GameServer.enter_realm(player.player_id,destination)
	var actual_destination := str(record.get("id",destination)) if Net.is_client() else destination
	var prepared := await _world_loader.prepare(actual_destination,record)
	if generation!=_world_generation or not is_instance_valid(prepared):
		if is_instance_valid(prepared): _world_loader.retire(prepared)
		if generation==_world_generation:
			_preparing_world = false
			if is_instance_valid(world): world.process_mode = Node.PROCESS_MODE_INHERIT
		return false
	_async_world_build = true
	transition.set_destination_name(prepared.display_name)
	_load_world(actual_destination,record,Callable(),prepared)
	_preparing_world = false
	transition.set_progress(0.9)
	return true


func _load_world(destination: String, online_record := {}, spawn_resolver := Callable(), prepared: GameWorld = null) -> void:
	_set_menu_only(false)
	_world_generation += 1
	_world_loader.cancel_prepare()
	player.set_spatial_world(null)
	boss_introduction.clear_world()
	if world:
		_world_loader.retire(world)
	arrows.clear()
	enemy_bullets.clear()
	xp_orbs.clear()
	var record: Dictionary = online_record if prepared!=null or Net.is_client() else GameServer.enter_realm(player.player_id,destination)
	if online_record.has("dungeon"): record = online_record
	if Net.is_client():
		destination = str(record.get("id", destination))
	if prepared==null and not Campaigns.is_tavern(destination) and not record.get("pet_yard", false) and not record.get("chambers", false) and not record.get("space", false) and str(record.get("dungeon",""))!="theory_of_everything":
		_preload_creatures()
	if prepared!=null:
		world = prepared
	elif Campaigns.is_tavern(destination):
		world = load("res://scenes/home/tavern.tscn").instantiate()
		if destination != "hall":  # a campaign's own Tavern
			(world as HallWorld).campaign_tavern = true
			world.realm_id = destination
			world.display_name = str(record.get("name", world.display_name))
	elif record.get("pet_yard", false) or PetYardWorld.is_pet_yard(destination):
		world = PetYardWorld.new(record)
	elif record.get("valley", false) or FellowshipValleyWorld.is_valley(destination):
		world = FellowshipValleyWorld.new(record)
	elif record.get("chambers", false):
		world = ChambersWorld.new(record)
	elif record.get("space", false):
		world = SpaceWorld.new(record)
	elif record.get("castle", false):
		world = CastleWorld.new(record)
	elif record.has("dungeon"):
		world = Dungeons.create_world(record)
	else:
		world = IslandWorld.new(record)
	add_child(world)
	Leisure.enter_world(world, player, record.get("leisure_state", {}))
	world.portal_entered.connect(_on_portal)
	world.obstacle_broken.connect(func(o: Obstacle) -> void:
		if Net.is_client():
			Net.client.obstacle_broken(o)
			return
		GameServer.drop_xp(world.realm_id, o.global_position + Vector3.UP * minf(o.prefab.height * 0.5, 1.5),
				XP_PER_OBSTACLE))
	if world is IslandWorld:
		var island := world as IslandWorld
		island.enemy_director.setup(player, enemy_bullets, island.cleared_packs(), island.pack_survivors())
	if world is DungeonWorld or world is TheoryWorld or world is SpaceWorld:
		world.enemy_director.setup(player, enemy_bullets, [], {})
	if world is IslandWorld and is_instance_valid((world as IslandWorld).launchpad):
		# Offline previews: open, and the shipwright's battleship is free.
		(world as IslandWorld).launchpad.set_state(bool(record.get("astral_unlocked", not Net.is_client())), bool(record.get("ship_owned", false)))
	if Net.is_client():
		Net.client.attach_world(world, enemy_bullets, arrows, player)

	GameServer.set_environment(world)
	loot_bags.show_realm(world.realm_id, world)
	xp_orbs.realm_id = world.realm_id
	player.ground_height = world.ground_height
	if world is IslandWorld:
		player.ground_height = func(x: float, z: float) -> float:
			return (world as IslandWorld).walking_height(Vector3(x, player.global_position.y, z))
	player.smooth_ground = world is IslandWorld
	player.hazard = world.is_hazard
	player.road = world.is_road
	player.deck_floor = (world as IslandWorld).cave_deck if world is IslandWorld else Callable()
	xp_orbs.ground_height = world.ground_height
	fog_of_war.regional = world is IslandWorld
	if world is SpatialWorld or world is CastleWorld: fog_of_war.setup(32)
	else: fog_of_war.setup(world.half_extent,world.biome_at,world.ground_height,world.get_meta("prepared_fog",{}))
	world.remove_meta("prepared_fog")
	if world is IslandWorld: fog_of_war.set_strongholds((world as IslandWorld).generator.strongholds)
	var arrive := world.spawn_point
	if world is IslandWorld and stats.home != "":
		var home := (world as IslandWorld).home_point(stats.home)
		if home != Vector3.INF:
			arrive = home  # the town you call home
	if spawn_resolver.is_valid():
		var requested: Vector3 = spawn_resolver.call(world)
		if requested.is_finite(): arrive = requested
	if Net.is_client():  # online, don't all land on the same spot
		var off := Vector2.from_angle(randf() * TAU) * randf_range(0.8, 2.2)
		var spot := arrive + Vector3(off.x, 0.0, off.y)
		if world.is_walkable(spot):
			arrive = Vector3(spot.x, maxf(arrive.y, world.ground_height(spot.x, spot.z)), spot.z)
	# View distance (Options -> Graphics) trims the Surface's terrain; small places keep it all.
	player.terrain_viewer.view_distance = roundi(256 * GraphicsSettings.view_scale()) if world is CastleWorld else roundi(128 * GraphicsSettings.view_scale()) if world is IslandWorld else 128
	_place_player(arrive)
	player.set_spatial_world(world)
	player.facing = PI  # face the camera on arrival
	atmosphere.day_cycle = world is IslandWorld or world is HallWorld or world is PetYardWorld or world is FellowshipValleyWorld
	atmosphere.snap_to(world.biome_at(world.spawn_point))
	hud.set_world(world, fog_of_war)
	hud.picker.enabled = Net.is_client() and Campaigns.is_tavern(world.realm_id)
	hud.quest_banner.place = world.realm_id
	# The Hollow Castle is meant to be seen whole: no fog of war inside it.
	atmosphere.fog_of_war_hidden = world is CastleWorld or world is ChambersWorld or world is PetYardWorld or world is SpatialWorld or world is FellowshipValleyWorld
	campaign.set_world(world)
	hud.toasts.push("Entered %s" % world.display_name, Color(0.75, 0.55, 1.0), 2.5)


func _on_shot(origin: Vector3, direction: Vector3, damage: int, weapon: Item, phase: float,
		mods: Dictionary) -> void:
	GameAudio.weapon_shot(weapon,origin)
	var trail: Variant = stats.effect("trail", "")
	arrows.spawn(origin, direction, damage, weapon, phase, trail if trail == "gold" else "", mods)
	if Net.is_client():
		Net.client.send_shot(origin, direction, weapon, phase, mods)


## Charged shots that end in a burst: Dark Matter collapses into a warp ring,
## Dragonbreath bursts into a ring of fire and leaves flames behind.
func _on_shot_burst(pos: Vector3, burst: String, weapon: Item, hit_object: bool) -> void:
	if hit_object: GameAudio.play("magic_explosion", pos, {cooldown = 0.12})
	var c: Dictionary = weapon.charge
	if burst in ["signature", "signature_primary"]:
		var up: Vector3 = (world as SpatialWorld).surface_frame(pos).basis.y if world is SpatialWorld else Vector3.UP
		# The projectile's own weapon supplies the budget even if the player
		# changed weapons while a slow firework was still in flight.
		var base_damage := roundi(randi_range(weapon.damage_min, weapon.damage_max) * stats.weapon_damage_multiplier())
		for entry: Dictionary in SignaturePatterns.burst(weapon, up, burst == "signature"):
			_on_shot(pos + entry.direction * 0.3, entry.direction, maxi(1, roundi(base_damage * float(entry.share))),
				weapon, entry.phase, entry.mods)
		return
	if burst == "refract":
		# The prism splits into a ring of shards, every one a share of a shot.
		var count := int(c.get("count", 10))
		for i in count:
			var dir := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / count + randf() * 0.2)
			_on_shot(pos + dir * 0.4, dir, int(round(stats.roll_damage() * float(c.get("shard_mult", 0.5)))), weapon, PI * (i % 2),
				{secondary = true, speed = 0.9, size = 0.9, range = 0.45})
		return
	var blast := Item.new()  # a one-off "spell" describing the ring
	blast.ring = {damage = c.get("ring_damage", 150), range = c.get("ring_range", 6.0), speed = 14.0}
	blast.id = weapon.id
	blast.secondary_effects = weapon.attack_effects(true)
	blast.tier = Item.DIVINE
	blast.shield_tint = weapon.projectile.get("color2", Color.BLACK)
	blast.shield_arcs = weapon.projectile.get("color", Color.WHITE)
	blast.shield_rainbow = 0.1
	blast.warp = 0.12 if burst == "singularity" else 0.06
	var ground := Vector3(pos.x, world.ground_height(pos.x, pos.z), pos.z)
	var ring := MagicRing.cast(world, ground, blast)
	ring.hit.connect(func(_t: Node, _d: int) -> void:
			if not _t is TheorySurface: _heal_from_hit())
	if burst == "inferno":
		var fire := VoxelFire.new(2.0)
		world.add_child(fire)
		fire.global_position = ground
		get_tree().create_timer(2.5).timeout.connect(fire.queue_free)


## A warp ring per pulse (Divine spells can send several, one after another).
func _on_ring_cast(spell: Item) -> void:
	if SpellActions.CHAINS.has(spell.id):
		if not Net.is_client(): SpellChain.cast(player, spell, stats.spell_multiplier(spell))
		return
	if spell.id in SpellActions.FAMILIARS:
		SpellWisp.spawn(world, player, spell, not Net.is_client())
		return
	if spell.id in SpellActions.DRAGONS:
		SpellDragon.spawn(world, player, spell, not Net.is_client())
		return
	if spell.id in SpellActions.SANCTUARIES:
		SpellSanctuary.raise(world, player.global_position)
		return
	if spell.id in SpellActions.MEND or spell.ring.get("heal", 0) > 0:
		MagicEffects.heal_area(world, player.global_position, spell.shield_arcs)
	for i in spell.ring.get("pulses", 1):
		var ring := MagicRing.cast(world, player.global_position, spell, i * 0.18, stats.spell_multiplier(spell), player._aim_origin_and_direction()[1])
		ring.hit.connect(func(_t: Node, _d: int) -> void: _heal_from_hit())


## Drinking an elixir: the amount floats up over the character.
func _on_consumed(item: Item) -> void:
	GameAudio.play("equip" if item.consumable.has("backpack") else "potion")
	if item.consumable.has("hp"): GameAudio.play("heal",Vector3.INF,{volume_db=-6})
	var origin := player.global_position + Vector3.UP * 2.3
	if item.consumable.has("stat"):
		var stat: String = item.consumable.stat
		FloatingText.spawn(self, origin, "+%d %s" % [item.consumable.amount,
				PlayerStats.STAT_NAMES.get(stat, stat)], UIStyle.MAGIC_LIGHT, true)
		return
	if item.consumable.has("backpack"):
		FloatingText.spawn(self, origin, "Backpack equipped", UIStyle.GOOD, true)
		return
	for key in ["hp", "mp"]:
		if item.consumable.has(key):
			var color := UIStyle.HP_LIGHT if key == "hp" else UIStyle.MAGIC_LIGHT
			FloatingText.spawn(self, origin, "+%d" % item.consumable[key], color, true)


func _on_projectile_hit(_target: Node, _damage: int, _weapon: Item) -> void:
	if not _target is TheorySurface: _heal_from_hit()


## Lifesteal from gear (Blood items): the server heals us for the hit.
func _heal_from_hit() -> void:
	GameServer.report_hit_landed(player.player_id)


func _on_level_up(level: int, gains: Dictionary) -> void:
	GameAudio.play("heal",Vector3.INF,{volume_db=-4})
	LevelUpEffect.play(player)
	hud.toasts.push("Level %d!" % level, Color(1.0, 0.85, 0.4))
	for stat in gains:
		hud.toasts.push("+%d %s" % [gains[stat], PlayerStats.STAT_NAMES[stat]], UIStyle.GOOD, 3.5)


## Offline: the character died for good (the server has already replaced it
## with a fresh one): back to the Tavern. Online deaths come from the server
## (_on_online_death).
func _on_died(player_id: int, items_lost: int) -> void:
	if player_id != player.player_id or Net.is_online():
		return
	Leisure.forget_player(player_id)
	GameAudio.shield(false)
	GameAudio.player_died()
	hud.toasts.push("You died. Your character is gone, with everything it carried.", UIStyle.HP)
	if items_lost > 0:
		hud.toasts.push("%d items lost. A new adventurer wakes in the Tavern." % items_lost, UIStyle.HP, 3.5)
	travel.call_deferred("hall")


# --- Online ------------------------------------------------------------------------

## Singleplayer: a server of our own on this computer, for this account (it
## plays exactly like any server: the same characters and items). It stops
## by itself when we leave or the game closes.
func _start_singleplayer() -> void:
	if not await _ensure_character():
		return
	_join_token += 1
	var token := _join_token
	_join_singleplayer = true
	menus.show_joining("Singleplayer", "Starting your world")
	player.input_locked = true
	_traveling = true
	var key := await Account.singleplayer_key()
	if token != _join_token: return
	var port := 24600 + randi() % 300
	var args := PackedStringArray()
	if not OS.has_feature("template"):
		args.append_array(["--headless", "--path", ProjectSettings.globalize_path("res://")])
	else:
		args.append("--headless")
	# Parent and child must not write/rotate the same Godot log file.
	args.append_array(["--log-file", ProjectSettings.globalize_path("user://logs/singleplayer-server.log")])
	args.append_array(["--", "--dedicated", "--singleplayer", "--key=" + key,
			"--port=%d" % port, "--parent=%d" % OS.get_process_id(), "--accounts=" + Account.url()])
	_beat_singleplayer()
	_singleplayer_pid = OS.create_process(OS.get_executable_path(), args) if key != "" else 0
	if _singleplayer_pid <= 0:
		_join_failed("Singleplayer couldn't start.")
		return
	# The first start on a computer builds the world's caches (minutes on a slow disk); later ones are quick.
	menus.show_joining("Singleplayer", "Starting your world (the first time on this computer takes a while)")
	var started := await _wait_for_server(port, 180.0, _singleplayer_pid)
	if token != _join_token: return
	if not started:
		_join_failed("Singleplayer didn't start." if OS.is_process_running(_singleplayer_pid)
				else "Singleplayer's server closed while starting. Its log is in the logs folder of the game's data.")
		return
	_traveling = false
	_join_server("127.0.0.1", port, token)


## Tells our singleplayer server we still run (it can't ask the system about
## its parent everywhere): DedicatedServer.HEARTBEAT, every 2 s while it runs.
func _beat_singleplayer() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://singleplayer"))
	var file := FileAccess.open(preload("res://scripts/net/dedicated_server.gd").HEARTBEAT, FileAccess.WRITE)
	if file: file.store_string("%d %d" % [OS.get_process_id(), int(Time.get_unix_time_from_system())])
	_beat_at = Time.get_ticks_msec() + 2000


## Waits until a server answers its status ping (it's starting up); gives up
## at once if its process (`pid`, when known) is gone.
func _wait_for_server(port: int, timeout: float, pid := 0) -> bool:
	var udp := PacketPeerUDP.new()
	udp.set_dest_address("127.0.0.1", port + Net.STATUS_PORT_OFFSET)
	var until := Time.get_ticks_msec() + int(timeout * 1000.0)
	while Time.get_ticks_msec() < until:
		if pid > 0 and not OS.is_process_running(pid):
			break
		udp.put_packet("VRPING 1".to_utf8_buffer())
		await get_tree().create_timer(0.25).timeout
		if udp.get_available_packet_count() > 0:
			udp.close()
			return true
	udp.close()
	return false


## The account needs a character to play: make one first if it has none.
func _ensure_character() -> bool:
	if not Account.is_logged_in():
		menus.show_login()
		return false
	if Account.character_id() != 0:
		return true
	var dialog := NewCharacterDialog.new()
	menus.add_dialog(dialog)
	var made := [false]
	dialog.created.connect(func(_id: int) -> void: made[0] = true)
	await dialog.closed
	return made[0]


## Social travel keeps the selected character and waits for its old server to save.
func join_friend(target: Dictionary) -> void:
	if _traveling or _switching or _dead or _connecting or not target.get("joinable", false):
		return
	var session := Account.token()
	var character_id := Account.character_id()
	if Net.is_client():
		_return_offline("Joining %s..." % str(target.username))
	menus.close()
	player.input_locked = true
	_traveling = true
	await transition.fade_in("Joining %s" % str(target.username))
	var released := await Account.wait_for_release(character_id, session)
	_traveling = false
	if not released or Account.token() != session:
		await transition.reveal()
		menus.show_servers("Your previous server is still saving, or the character is unavailable. Try joining again.", UIStyle.HP_LIGHT)
		return
	Account.choose(character_id)
	social.join_target = ""  # joining a server always starts in its Tavern
	_join_server(str(target.address), int(target.port))


## A server was picked: connect with our login and the character we play.
## `token`: the singleplayer start that leads here (0: a fresh join).
func _join_server(address: String, port: int, token := 0) -> void:
	if _connecting:
		return
	if token == 0:
		_join_token += 1
		_join_singleplayer = false
	token = _join_token
	_connecting = true
	var place := menus.servers.server_name(address, port)
	menus.show_joining(place, "Connecting")
	if not await _ensure_character() or token != _join_token:
		if token == _join_token:
			_connecting = false
			menus.show_servers()
		return
	menus.show_joining(place, "Connecting")
	var client := Net.join(address, port, Account.token(), Account.character_id(), Account.username())
	social.attach(client)
	Account.friends()
	client.refused.connect(func(reason: String) -> void:
		if token != _join_token: return
		# Sent away while playing (a developer, a suspension, the host): the
		# reason shows on the way back to the menu.
		if not _connecting:
			_return_offline(reason, UIStyle.HP_LIGHT)
			return
		Net.leave()
		_join_failed(reason), CONNECT_ONE_SHOT)
	client.welcomed.connect(_on_welcomed, CONNECT_ONE_SHOT)
	client.lost.connect(func(reason: String) -> void:
		if _connecting and token == _join_token:
			# Never got in: back to where the join started.
			Net.leave()
			_join_failed(reason)
		elif token == _join_token: _return_offline(reason, UIStyle.HP_LIGHT))
	client.died.connect(_on_online_death)
	client.switched.connect(_on_switched)
	client.switch_failed.connect(_on_switch_failed)
	client.account_xp.connect(Account.set_total_xp)


## Cancel on the join screen: stop at once. Singleplayer's own server is
## stopped and we go back to the main menu; a server's join drops and we go
## back to the server list.
func _cancel_join() -> void:
	_join_token += 1
	if Net.is_client() or _connecting: Net.leave()
	if _singleplayer_pid > 0:
		OS.kill(_singleplayer_pid)
		_singleplayer_pid = 0
	_connecting = false
	_traveling = false
	if _join_singleplayer: menus.show_start()
	else: menus.show_servers()
	_join_singleplayer = false


## A join that didn't work: back where it started from, saying why.
func _join_failed(reason: String) -> void:
	_join_token += 1
	if _singleplayer_pid > 0:
		OS.kill(_singleplayer_pid)
		_singleplayer_pid = 0
	_connecting = false
	_traveling = false
	if _join_singleplayer:
		menus.show_start()
		Account.problem.emit(reason)
	else: menus.show_servers(reason, UIStyle.HP_LIGHT)
	_join_singleplayer = false


## The server took us in: play our character, starting in its Tavern.
func _on_welcomed(info: Dictionary) -> void:
	if not _connecting: return  # cancelled meanwhile
	_connecting = false
	_singleplayer_pid = 0  # its server stops by itself when we leave
	_join_singleplayer = false
	menus.joining.set_detail("Entering the Tavern")
	GameServer.adopt(player.player_id, int(info.player_id))
	player.player_id = int(info.player_id)
	Net.client.stats = stats
	Net.client.player = player
	stats.load_data(info.data)
	Account.set_total_xp(int(info.get("account_xp", Account.progress().xp)))
	Account.set_dots(int(info.get("dots", Account.dots())))
	player.collision_mask = Player.TERRAIN_LAYER | Player.OBSTACLE_LAYER \
			| (Player.PLAYER_LAYER if info.get("player_collision", false) else 0)
	menus.close()
	_dead = false
	_traveling = true
	var record: Dictionary = await Net.client.enter("hall")
	await transition.fade_in(place_name("hall"))
	if not await _load_world_async("hall",record): return
	await _arrive()
	social.arrived()
	if not info.get("singleplayer", false):
		hud.toasts.push("Welcome to %s" % info.get("server_name", "the server"), Color(0.75, 0.55, 1.0), 3.0)
		if str(info.get("motd", "")) != "":
			hud.toasts.push(str(info.motd), UIStyle.TEXT_DIM, 4.0)


## The picker (in the Tavern, or after dying): play another character.
func _switch_character(character_id: int) -> void:
	if not Net.is_client() or _switching or _traveling:
		return
	_switching = true
	_traveling = true
	player.input_locked = true
	hud.picker.close_drop()
	hud.visible = false
	var client := Net.client
	if not _args.has("qa-quick"):
		await transition.fade_in(place_name("hall"))
	if not Net.is_client() or Net.client != client:
		return
	client.switch_character(character_id)


func _new_character() -> void:
	if _creating_character or _switching:
		return
	_creating_character = true
	var dialog := NewCharacterDialog.new()
	hud.add_dialog(dialog)
	var made := [0]
	dialog.created.connect(func(id: int) -> void: made[0] = id)
	await dialog.closed
	_creating_character = false
	if not Net.is_client():
		return
	if made[0] != 0:
		_switch_character(made[0])
	elif _dead:
		_death_choice(_death_record)


## The switch completes under the loading screen; only the Tavern reveals
## the new character. Keep the dead model hidden until the old world is gone.
## Switching in the Tavern keeps the Tavern: the server leaves us where we
## stand, so only the character changes (no world rebuild).
func _on_switched(character_id: int, class_id: String) -> void:
	Account.choose(character_id)
	Account.refresh()
	var client := Net.client
	if not _dead and is_instance_valid(world) and Campaigns.is_tavern(world.realm_id):
		player.velocity = Vector3.ZERO
		await _arrive()
		_switching = false
		hud.toasts.push("Now playing your %s" % PlayerClasses.display_name(class_id), PlayerClasses.get_def(class_id).color, 2.5)
		return
	var record: Dictionary = await client.enter("hall")
	if not Net.is_client() or Net.client != client:
		return
	if record.has("error"):
		_return_offline(str(record.error), UIStyle.HP_LIGHT)
		return
	if not await _load_world_async("hall",record): return
	_dead = false
	_death_record = {}
	low_health.dead = false
	player.model.visible = true
	await _arrive()
	_switching = false
	hud.toasts.push("Now playing your %s" % PlayerClasses.display_name(class_id), PlayerClasses.get_def(class_id).color, 2.5)


func _on_switch_failed(reason: String) -> void:
	if not _switching:
		return
	hud.visible = true
	if not _args.has("qa-quick"): await transition.reveal()
	_switching = false
	_traveling = false
	player.input_locked = _dead
	hud.toasts.push(reason, UIStyle.HP_LIGHT, 3.0)
	if _dead:
		_death_choice(_death_record)


## The server says our character died. It's gone for good (the account
## service moved it to the dead table, and the account got its share): its
## record shows, then we pick or make another character and go home.
func _on_online_death(info: Dictionary) -> void:
	if _dead: return
	Leisure.forget_player(player.player_id)
	GameAudio.shield(false)
	GameAudio.player_died()
	_dead = true
	player.input_locked = true
	low_health.dead = true
	player.model.visible = false  # its gravestone rises where it stood
	Account.set_total_xp(int(info.get("total_account_xp", Account.progress().xp)))
	var client := Net.client
	var reveal := get_tree().create_timer(1.6)
	await Account.refresh()
	if reveal.time_left > 0.0:
		await reveal.timeout
	if not _dead or not Net.is_client() or Net.client != client:
		return
	var record := info.duplicate()
	record.class = str(info.data.get("class_id", stats.class_id))
	record.id = int(info.character_id)
	_death_record = record
	_death_choice(record)


## The death screen: play another character, or make a new one (backing out
## of either brings the death screen back).
func _death_choice(record: Dictionary) -> void:
	var screen := DeathRecord.new(record, false, "", true)
	hud.add_dialog(screen)
	var choice: String = await screen.chosen
	if not _dead or not Net.is_client():
		return
	if choice == "new":
		_new_character()
		return
	hud.picker.enabled = true
	hud.picker.open()
	await get_tree().process_frame
	while _dead and hud.picker.is_open():
		await get_tree().process_frame
	if _dead and not _switching and not _creating_character:
		_death_choice(record)


## Leaves (or lost) the server: back to the start screen.
## The report menu (/report <name>, Esc menu): only on a server.
func _open_report(target: String) -> void:
	if not Net.is_client():
		hud.toasts.push("Reports need a server: join one first.", UIStyle.BAD, 5.0)
		return
	if hud.chat.is_open(): hud.chat.close()
	ReportDialog.open_for(hud, player, social, target)


func _return_offline(message: String, color := UIStyle.TEXT_DIM) -> void:
	if not Net.is_client():
		return
	var was_singleplayer: bool = Net.client.info.get("singleplayer", false)
	GiftDialog.forget()
	print("[client] back to the main menu: ", message)
	Net.leave()
	_switching = false
	_death_record = {}
	social.reset()
	GameServer.forget_world()
	player.collision_mask = Player.TERRAIN_LAYER | Player.OBSTACLE_LAYER
	_traveling = true
	_dead = false
	_world_generation += 1
	_world_loader.cancel_prepare()
	while _world_loader.is_preparing(): await get_tree().process_frame
	while transition.is_animating(): await get_tree().process_frame
	await transition.fade_in("Main menu")
	_set_menu_only(true)
	boss_introduction.clear_world()
	player.set_spatial_world(null)
	player.ground_height = Callable()
	player.hazard = Callable()
	player.road = Callable()
	player.deck_floor = Callable()
	player.terrain = null
	player.walkable = Callable()
	hud.minimap._finish_tasks()
	hud.minimap.world = null
	hud._world = null
	campaign._world = null
	arrows.clear()
	enemy_bullets.clear()
	xp_orbs.clear()
	if is_instance_valid(world): _world_loader.retire(world)
	world = null
	GameServer.report_position(player.player_id, "", Vector3.ZERO)
	_preparing_world = false
	_async_world_build = false
	_traveling = false
	Account.refresh()
	if was_singleplayer:
		menus.show_start()
	else:
		menus.show_servers(message, color)
	await transition.reveal()


## Unstuck (game menu): hop to the nearest free spot. Not while seated,
## travelling, dead or out on the jetpack.
func _unstuck() -> void:
	var controller := player.spatial_controller
	var place: GameWorld = controller.get("world") if is_instance_valid(controller) and controller.get("world") is GameWorld else world
	var busy := _traveling or _dead or player.frozen or player.stats.hp<=0.0 or place==null
	if controller is SpaceTraversal:
		var space := controller as SpaceTraversal
		busy = busy or space.seat!="" or space.city_seat!="" or space.spacewalk or space.cinematic
	if busy or not Leisure.seat_spec(player.player_id).is_empty():
		hud.toasts.push("You can't use Unstuck right now.", UIStyle.BAD, 4.0)
		return
	if Time.get_ticks_msec()/1000.0-_unstuck_at<Unstuck.COOLDOWN:
		hud.toasts.push("Unstuck is cooling down. Try again in a few seconds.", UIStyle.BAD, 4.0)
		return
	var spot := Unstuck.find_spot(player, place)
	if not spot.is_finite():
		hud.toasts.push("No free spot nearby. Try Escape to the Tavern.", UIStyle.BAD, 5.0)
		return
	_unstuck_at = Time.get_ticks_msec()/1000.0
	player.global_position = spot
	player.velocity = Vector3.ZERO
	if Net.is_client(): Net.client.send_action("unstuck", [spot])
	menus.close()


## Quit Game: say goodbye to the server first (so it saves at once).
func _quit() -> void:
	if _args.has("campaign-test") or _args.has("party-test") or _args.has("boss-sync-test"):
		print("[qa] quit requested: ", get_stack())
	if Net.is_client():
		Net.leave()
		await get_tree().create_timer(0.3).timeout
	get_tree().quit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_quit()


## Places the player and requests nearby content. Animated travel waits for
## the bounded build queue under the loader; synchronous preview tools build now.
func _place_player(pos: Vector3) -> void:
	player.place(pos, world.terrain, world.is_walkable)
	if world is TravelMapWorld: player.frozen = false  # no terrain to wait for: a bare floor
	if world is IslandWorld:
		(world as IslandWorld).update_streaming(pos,not _async_world_build)


## Same-world party travel fades through the loading screen.
func _warp(at: Vector3) -> void:
	if _traveling or _dead or not is_instance_valid(world):
		return
	_traveling = true
	player.input_locked = true
	var had_hud := hud.visible
	hud.visible = false
	_async_world_build = true
	world.set_meta("asynchronous_load",true)
	await transition.fade_in(world.display_name)
	# Spatial worlds (Space, the Theory) give a full position; flat ones a spot on the ground.
	var aboard := world is IslandWorld and SpaceLayout.pocket_at(at) >= 0 and is_instance_valid(world.surface_ships)
	if aboard: player.set_spatial_world(world.surface_ships)
	_place_player(at if world is SpatialWorld or aboard else Vector3(at.x, world.ground_height(at.x, at.z), at.z))
	await _arrive()
	hud.visible = had_hud


## The body of a player (for speech bubbles): ours or one we see online.
func _body_of(player_id: int) -> Node3D:
	if player_id == player.player_id:
		return player
	return Net.client._remote.get(player_id) if Net.is_client() else null


## Names over heads in their colors: you, your party, your friends.
func _color_names() -> void:
	player.status_visuals.nameplate.modulate = SocialClient.SELF_COLOR
	for remote: RemotePlayer in get_tree().get_nodes_in_group("remote_players"):
		remote.status_visuals.nameplate.modulate = social.name_color(remote.status_visuals.player_name)


func _process(delta: float) -> void:
	if _singleplayer_pid > 0 and Time.get_ticks_msec() >= _beat_at: _beat_singleplayer()
	if not is_instance_valid(world) or _preparing_world:
		if is_instance_valid(world): GameAudio.set_context(player,world)
		return
	if is_instance_valid(player.terrain_viewer): player.terrain_viewer.position = Vector3.ZERO
	var profile_started := Time.get_ticks_usec() if FrameTrace.enabled else 0
	_name_timer -= delta
	if _name_timer <= 0.0:
		_name_timer = 0.5
		_color_names()
	boss_introduction.update(player,world,delta,not _traveling and not _dead and not _args.has("watch-boss"))
	_update_ship_fade()
	if not _traveling:
		GameServer.report_position(player.player_id, world.realm_id, player.global_position)
	if menus.is_open() and not menus.is_game_menu_open():
		player.camera_yaw += delta * 0.08  # the start screen's world turns slowly
	if world is IslandWorld:
		var dock := (world as IslandWorld).surface_ships
		if is_instance_valid(dock):
			dock.local_player = player
			var aboard := SpaceLayout.pocket_at(player.global_position)>=0
			if aboard and is_instance_valid(player.terrain_viewer): player.terrain_viewer.global_position = world.launchpad_center()
			if aboard and not is_instance_valid(player.spatial_controller): player.set_spatial_world(dock)
			elif not aboard and is_instance_valid(player.spatial_controller):
				player.set_spatial_world(world)
				player.global_basis = Basis.IDENTITY
				# Off the ship: stand still until the ground there is built again.
				_place_player(player.global_position)
				player.model.visible = true
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		# A film streams the Surface round its own camera (CampaignCinematic).
		var focus := campaign.cinematic.stream_point()
		(world as IslandWorld).update_streaming(focus if focus.is_finite() else player.global_position)
	GameAudio.set_context(player,world)
	var biome := world.biome_at(player.global_position)
	atmosphere.blend_to(biome, delta)
	player.torch_strength = atmosphere.torch_energy()
	fog_of_war.reveal_around(player.global_position)

	# Only the place itself: The Tavern, The Surface, The Space.
	hud.set_location(world.display_name + ("  -  loading..." if player.frozen else ""))
	if FrameTrace.enabled: FrameTrace.record("main_process",profile_started)


func _unhandled_input(event: InputEvent) -> void:
	if _menu_only: return
	if menus.is_options_open(): return
	if event.is_action_pressed("nexus"):
		# Escape: straight back to the Tavern from anywhere in a realm.
		if not _traveling and not _dead and not menus.is_open() and not Campaigns.is_tavern(world.realm_id) and not player.frozen:
			get_viewport().set_input_as_handled()
			# In Space too: R goes home (the realm gate brings you back to the same spot).
			travel("hall")
		return
	if event.is_action_pressed("menu"):
		if _traveling or (menus.is_open() and not menus.is_game_menu_open()): return
		if menus.is_game_menu_open(): menus.close()
		else:
			player.input_locked = true
			menus.show_pause()
		get_viewport().set_input_as_handled()
		return
	if menus.is_open() or not (event is InputEventKey and event.pressed and not event.echo): return
	match event.keycode:
		KEY_F3:
			atmosphere.env.sdfgi_enabled = not atmosphere.env.sdfgi_enabled
			# Space worlds light through the camera's own environment.
			if player.camera.environment: player.camera.environment.sdfgi_enabled = atmosphere.env.sdfgi_enabled
		KEY_F4:
			atmosphere.fog_of_war_hidden = not atmosphere.fog_of_war_hidden
		KEY_F6:
			GameServer.debug_grant_xp(player.player_id, 100)
		KEY_F7:
			if not Net.is_online():
				player.take_damage(25.0)
		KEY_F9:
			if Net.is_online():
				return
			WorldServer.reset_realm("realm_1")
			if world is IslandWorld:
				travel.call_deferred("realm_1")


func _setup_input() -> void:
	AppSettings.install_bindings()


# --- Debug screenshots -----------------------------------------------------------

## --boss=<key>: [boss id, lair pack, stronghold biome]
const BOSS_ARGS := {
	blue = ["blue_dragon", "blue_dragon_lair", Biomes.BLUELAY],
	frost = ["rimeheart_prism", "rimeheart_lair", Biomes.FOSEN],
	lava = ["vharok", "vharok_lair", Biomes.DOOM],
	desert = ["scarab_regent", "scarab_lair", Biomes.DESERT],
	dark = ["hollow_crown", "hollow_crown_lair", Biomes.DEEP_DARK],
}


func _boss_key() -> String:
	var key: String = _args.get("boss", "")
	return key if BOSS_ARGS.has(key) else "blue"


func _parse_args() -> void:
	for arg in OS.get_cmdline_user_args():
		var parts := arg.trim_prefix("--").split("=", true, 1)
		_args[parts[0]] = parts[1] if parts.size() > 1 else ""
	if _args.has("boss-hp"):
		Enemies.get_def(BOSS_ARGS[_boss_key()][0]).hp = int(_args["boss-hp"])
	GameServer.debug_godmode = _args.has("godmode")


func _wait_for_ground() -> void:
	while player.frozen:
		await get_tree().process_frame


func _take_screenshot() -> void:
	await _wait_for_ground()
	if _args.has("biome") and world is IslandWorld:
		var id := Biomes.find(_args.biome)
		_place_player((world as IslandWorld).find_biome_point(id))
		atmosphere.snap_to(Biomes.get_biome(id))
		await _wait_for_ground()
	if _args.has("feature") and world is IslandWorld:
		var p := (world as IslandWorld).find_feature_point(_args.feature)
		_place_player(p)
		atmosphere.snap_to(world.biome_at(p))
		await _wait_for_ground()
	if _args.has("goblins") and world is IslandWorld:
		var island := world as IslandWorld
		var site := island.find_pack_site("goblin_pack", island.find_biome_point(Biomes.WOODS))
		if not site.is_empty():
			var stand: Vector3 = site.pos + Vector3(0, 0, 13)
			_place_player(Vector3(stand.x, world.ground_height(stand.x, stand.z), stand.z))
			await _wait_for_ground()
	if _args.has("boss") and world is IslandWorld:
		var spec: Array = BOSS_ARGS[_boss_key()]
		for fort in (world as IslandWorld).generator.strongholds:
			if fort.biome_id == spec[2]:
				var near := float(_args.get("near", "14"))
				_place_player((world as IslandWorld).generator.surface(Vector2(fort.center) + Vector2(0, near)))
				atmosphere.snap_to(Biomes.get_biome(spec[2]))
				await _wait_for_ground()
				break
	if _args.has("hatch"):
		await get_tree().create_timer(1.5).timeout
		for b in Boss.all:
			if b.is_sealed():
				b._hatch()
	if _args.has("pack") and world is IslandWorld:
		var site := (world as IslandWorld).find_pack_site(_args.pack, player.global_position)
		if not site.is_empty():
			var stand: Vector3 = site.pos + Vector3(0, 0, float(_args.get("near", 13.0)))
			_place_player(Vector3(stand.x, world.ground_height(stand.x, stand.z), stand.z))
			await _wait_for_ground()
	if _args.has("village") and world is IslandWorld:
		for village in (world as IslandWorld).generator.villages:
			if str(village.biome_id) == _args.village or village.display_name.to_lower() == _args.village.to_lower():
				_place_player((world as IslandWorld).generator.surface(Vector2(village.center)))
				await _wait_for_ground()
				break
	if _args.has("stronghold") and world is IslandWorld:
		for fort in (world as IslandWorld).generator.strongholds:
			if str(fort.biome_id) == _args.stronghold:
				_place_player((world as IslandWorld).generator.surface(Vector2(fort.center) + Vector2(0, -14)))
				await _wait_for_ground()
				break
	if _args.has("boss-phase"):
		await get_tree().create_timer(2.0).timeout
		for b in Boss.all:
			b.debug_skip_to(int(_args["boss-phase"]) - 1)
	if _args.has("pos"):
		var p: PackedFloat64Array = _args.pos.split_floats(",")
		_place_player(Vector3(p[0], p[1], p[2]))
		await _wait_for_ground()
	if _args.has("interact") and world is HallWorld:
		for npc in (world as HallWorld).residents:
			if str(npc.spec.role) == _args.interact and npc.spec.stationary:
				var toward := Vector3(2.5, 0, 0) if _args.interact == "smith" else Vector3(-2.5, 0, 0)
				_place_player(npc.global_position + toward)
				await _wait_for_ground()
				hud.interaction.update_prompt(player, false)
				if _args.has("accept-interaction"): hud.interaction.accept()
				break
	if _args.has("closeup"):
		player.set_zoom(5.0)
		player.camera_yaw = deg_to_rad(-30.0)
		player.facing = PI + player.camera_yaw
	if _args.has("zoom"):
		player.set_zoom(float(_args.zoom))
	if _args.has("overview"):
		var review_camera := Camera3D.new()
		review_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		review_camera.size = float(_args.overview)
		add_child(review_camera)
		review_camera.global_position = player.global_position + Vector3(0, 100, 65)
		review_camera.look_at(player.global_position + Vector3.UP * 2)
		review_camera.current = true
	if _args.has("aim"):
		var d: PackedFloat64Array = _args.aim.split_floats(",")
		player.debug_aim = player.global_position + Vector3(d[0], 0, d[1])
	if _args.has("aim-obstacle"):
		var nearest: Obstacle
		for o: Obstacle in world.find_children("", "Obstacle", true, false):
			var d := o.global_position.distance_to(player.global_position)
			if not o.indestructible and d > 4.0 and (nearest == null or d < nearest.global_position.distance_to(player.global_position)):
				nearest = o
		if nearest:
			player.debug_aim = nearest.global_position
	if _args.has("shoot"):
		Input.action_press("shoot")
	if _args.has("nofog"):
		atmosphere.fog_of_war_hidden = true
	if _args.has("shield"):
		Input.action_press("magic")
	if _args.has("stats"):
		hud.toggle_stats()
	if _args.has("ui") and AppSettings.GUI_FACTORS.has(_args.ui):
		AppSettings.video.gui_scale = _args.ui
		AppSettings.gui_changed.emit()
	if _args.has("window"):
		var dimensions: PackedStringArray = _args.window.split(",")
		get_window().size = Vector2i(int(dimensions[0]),int(dimensions[1]))
		await get_tree().process_frame
	if _args.has("options"):
		player.input_locked = true
		menus.show_pause()
		menus.show_options()
		menus.options.tabs.current_tab = 4 if _args.options in ["controls","capture","conflict"] else 2
		if _args.options=="capture": menus.options.begin_capture("shoot")
		if _args.options=="conflict": menus.options._request_binding("shoot",ControlBindings.default_binding("move_forward"))
	if _args.has("tooltip"):
		hud.debug_show_tooltip("weapon")
	if _args.has("equip"):
		for id in _args.equip.split(","):
			for i in stats.backpack.size():
				var item: Item = stats.backpack[i]
				if item and item.id == id:
					GameServer.request_move(player.player_id, {kind = "pack", key = i}, {kind = "gear", key = item.slot})
	if _args.has("inventory"):
		hud.debug_open_inventory()
	if _args.has("destroy-test"):
		await _destroy_test()
	elif _args.has("walk"):
		var xy: PackedFloat64Array = _args.walk.split_floats(",")
		player.debug_input = Vector2(xy[0], xy[1])
		await get_tree().create_timer(float(_args.get("walk-seconds",4.07))).timeout  # ends mid-stride
	elif _args.has("fight"):
		var until := Time.get_ticks_msec() + int(float(_args.fight) * 1000.0)
		while Time.get_ticks_msec() < until:
			var foes := (world as IslandWorld).enemy_director.enemies()
			foes = foes.filter(func(e: Enemy) -> bool:
				return e.state != Enemy.State.SPAWNING and e.state != Enemy.State.BURIED)
			if not foes.is_empty():
				foes.sort_custom(func(a: Enemy, b: Enemy) -> bool:
					return a.global_position.distance_to(player.global_position) < b.global_position.distance_to(player.global_position))
				player.debug_aim = foes[0].global_position
				Input.action_press("shoot")
			await get_tree().create_timer(0.1).timeout
	elif _args.has("charge") or _args.has("charging"):
		await get_tree().create_timer(2.5).timeout
		Input.action_press("charge")
		await get_tree().create_timer(float(_args.get("charge", _args.get("charging")))).timeout
		if _args.has("charge"):
			Input.action_release("charge")
			await get_tree().create_timer(float(_args.get("after", 0.12))).timeout
	elif _args.has("title") or _args.has("menu"):
		await get_tree().create_timer(2.5).timeout
		if _args.has("title"):
			player.input_locked = true
			hud.visible = false
			menus.show_start()
			await Account.refresh()
		else:
			menus.show_pause()
		await get_tree().create_timer(1.0).timeout
	elif _args.has("servers"):
		await get_tree().create_timer(1.0).timeout
		player.input_locked = true
		hud.visible = false
		if _args.has("login"):
			var cred: PackedStringArray = str(_args.login).split(":", true, 1)
			await Account.login(cred[0], cred[1])
		menus.show_servers()
		await get_tree().create_timer(float(_args.get("wait", 6.0))).timeout
	elif _args.has("loading"):
		await get_tree().create_timer(2.5).timeout
		transition.fade_in("The Surface")
		await get_tree().create_timer(1.5).timeout
	elif _args.has("travel"):
		await get_tree().create_timer(2.5).timeout
		var started := Time.get_ticks_msec()
		await travel(_args.travel)
		print("Arrived in %s after %.2f s, input %s" % [world.display_name,
				(Time.get_ticks_msec() - started) / 1000.0, "locked" if player.input_locked else "free"])
		await get_tree().create_timer(0.5).timeout
	elif _args.has("jump"):
		await get_tree().create_timer(3.0).timeout
		transition.fade_in("The Surface")
		await get_tree().create_timer(float(_args.jump)).timeout
	elif _args.has("jump-out"):
		await get_tree().create_timer(2.5).timeout
		await transition.fade_in("Tavern")
		transition.reveal()
		await get_tree().create_timer(float(_args["jump-out"])).timeout
	elif _args.has("bags"):
		await get_tree().create_timer(2.5).timeout
		var here := player.global_position
		GameServer.spawn_bag(world.realm_id, [Items.make("elixir_hp"), Items.make("elixir_mp")], here)
		GameServer.spawn_bag(world.realm_id, [Items.make("G2_bow"), Items.make("backpack")], here)
		var picks := {green = "G3_cloak", blue = "elixir_of_magic", red = "G5_bow", purple = "G6_cloak",
				white = "D_cloak_theblue"}
		for type in picks:
			var item := Items.make(picks[type])
			GameServer.spawn_bag(world.realm_id, [item], here + Vector3(0, 0, -2.5),
					GameServer.PUBLIC if type == "green" else player.player_id)
		await get_tree().create_timer(1.0).timeout
	elif _args.has("ripple") or _args.has("clash"):
		await get_tree().create_timer(3.0).timeout
		var at := player.global_position + Vector3(float(_args.get("ripple", _args.get("clash"))), 0, 0)
		var dmg := int(_args.get("ripple-damage", 13))
		var reach := 6.0 if _args.has("clash") else 4.5
		EnemyRipple.spawn(enemy_bullets, at, {radius = reach, speed = 6.5, damage_min = dmg, damage_max = dmg},
				Color(0.72, 0.35, 1.0), enemy_bullets.players, [])
		if _args.has("clash"):
			player.cast_ring()
		await get_tree().create_timer(float(_args.get("after", 0.3))).timeout
	elif _args.has("shield-impact"):
		await get_tree().create_timer(2.0).timeout
		var at := player.global_position+Vector3(3,.95,1)
		var toward := (player.global_position+Vector3.UP*.95-at).normalized()
		enemy_bullets.fire(at,toward,{style=_args["shield-impact"],magic=true,speed=12.0,range=12.0,damage_min=30,damage_max=30,color=Color(.25,.8,1),size=1.3})
		await get_tree().create_timer(.2).timeout
	elif _args.has("ring"):
		await get_tree().create_timer(3.4).timeout
		player.cast_ring()
		await get_tree().create_timer(0.3).timeout  # ring halfway out
	elif _args.has("prompts"):
		await _prompt_demo()
	elif _args.has("levelup"):
		await get_tree().create_timer(3.4).timeout
		GameServer.debug_grant_xp(player.player_id, stats.xp_to_next())
		await get_tree().create_timer(0.55).timeout  # mid-burst
	else:
		await get_tree().create_timer(float(_args.get("wait", 4.0))).timeout  # let GI and fog settle
	if _args.has("play") and str(_args.shot) in ["", "true"]:
		return  # an offline look around (--shot --world=realm --play): stay in the game
	get_viewport().get_texture().get_image().save_png(_args.shot)
	get_tree().quit()


## --prompts: the interaction prompts and key help, for a look at them.
func _prompt_demo() -> void:
	var bench: LeisureTarget
	for node in get_tree().get_nodes_in_group("leisure_targets"):
		if node is LeisureTarget and node.kind == "seat" and world.is_ancestor_of(node):
			if bench == null or node.global_position.distance_to(player.global_position) < bench.global_position.distance_to(player.global_position): bench = node
	if bench == null: return
	_place_player(bench.global_position + bench.global_basis.z*1.4 + Vector3(1.0, 0, 0))
	await _wait_for_ground()
	await get_tree().create_timer(3.0).timeout
	get_viewport().get_texture().get_image().save_png(str(_args.shot).get_basename() + "_single.png")
	Leisure.request(player, ["use", bench.key])
	hud.debug_key_rows = [[["@leisure_sip"], "Sip"], [["Ctrl"], "Reel in"], [["@interact"], "Unhook line", "hold"]]
	hud.tap_challenge.start("Pull free", "jetpack_thrust", Callable(), 10, 0.0)
	hud.tap_challenge.fill = 0.6
	await get_tree().create_timer(2.0).timeout


## Walks up to the nearest obstacle, shoots it until it breaks, and returns
## just after, while the debris is flying.
func _destroy_test() -> void:
	var target: Obstacle
	for child in world.find_children("", "Obstacle", true, false):
		if not (child as Obstacle).indestructible and (target == null or child.global_position.distance_to(player.global_position)
				< target.global_position.distance_to(player.global_position)):
			target = child
	if target == null:
		return
	var to := target.global_position - player.global_position
	to.y = 0.0
	var stand := target.global_position - to.normalized() * 5.0
	player.place(Vector3(stand.x, target.global_position.y + 0.5, stand.z), world.terrain, world.is_walkable)
	await _wait_for_ground()
	player.debug_aim = target.global_position
	await get_tree().create_timer(1.0).timeout
	while is_instance_valid(target):
		player.shoot()
		await get_tree().create_timer(DEBUG_FIRE_DELAY).timeout
	await get_tree().create_timer(0.35).timeout


# --- Online test (see the header) ---------------------------------------------------

## --social-test: chat, then the demo campaign alone as party leader: its
## start, Gerald, the realm gate and the first lily bed. Prints all chat.
func _social_test() -> void:
	social.line_added.connect(func(l: Dictionary) -> void: print("[chat] %s %s: %s" % [l.channel, l.from, l.text]))
	var pause := func(t: float) -> void: await get_tree().create_timer(t).timeout
	var shot := func(file: String) -> void:
		if _args.has("social-shots"):
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(str(_args["social-shots"]) + "/" + file)
	if _args.has("social-shots"):
		var book := CampaignBrowser.new(social)
		hud.add_fullscreen(book)
		hud.social_panel.show_tab("friends")
		await pause.call(1.5)
		await shot.call("layout.png")
		book._open = "lily_thief"
		book._fill()
		await pause.call(0.5)
		await shot.call("book_page.png")
		book.queue_free()
		hud.social_panel.show_tab("")
	social.send_chat("hello from the test")
	social.send_chat("/who")
	social.send_chat("/p nobody hears this")
	await pause.call(1.0)
	social.campaign(["start", "lily_thief", true])
	await pause.call(1.0)
	while _traveling or player.frozen:
		await get_tree().process_frame
	await pause.call(0.5)
	print("[test] arrived in ", world.realm_id, " (", world.display_name, ")")
	print("[test] party: ", social.party.get("leader", "-"), " campaign: ", social.campaign_state().get("title", "-"),
			" cinematic playing: ", campaign.cinematic.is_playing())
	if _args.has("social-shots"):
		for t: float in [2.0, 4.5, 6.0]:
			await pause.call(t)
			await shot.call("intro_%d.png" % int(t * 10))
	campaign.cinematic.cancel()
	_place_player(Vector3(3, 10, 33))
	await pause.call(1.5)
	# Talk to Gerald for real: his speech comes in pages.
	hud.interaction.update_prompt(player, false)
	hud.interaction.accept()
	await pause.call(3.5)
	await shot.call("dialog.png")
	for k in 4:
		hud.interaction.accept()
		await pause.call(0.3)
	await pause.call(1.0)
	print("[test] after Gerald: step ", social.campaign_state().get("step", -1))
	await travel("campaign")
	while _traveling or player.frozen:
		await get_tree().process_frame
	await pause.call(1.0)
	print("[test] in %s (%s), step %s, markers %d" % [world.display_name, world.realm_id,
			social.campaign_state().get("step", -1), campaign.markers().size()])
	if _args.has("social-shots"):
		hud.quest_banner._toggle_details()
		hud.chat.open("/p on my way")
		hud.social_panel.show_tab("party")
		await pause.call(1.0)
		await shot.call("hud.png")
		hud.chat.close()


## --xsocial-test=host|guest (online, two servers): the host invites the
## guest (a friend, on another server) to its party; the guest accepts and
## must land on the host's server, in the party.
func _xsocial_test(role: String) -> void:
	var until := Time.get_ticks_msec() + 120000
	if role == "host":
		while Time.get_ticks_msec() < until:
			Net.client.send_action("chat", ["/invite p3"])
			await get_tree().create_timer(4.0).timeout
			var members: Array = social.party.get("members", [])
			if members.size() >= 2:
				print("[test] host: party has %d members: %s" % [members.size(), members])
				await get_tree().create_timer(5.0).timeout
				await _quit()
				return
		print("[test] host: nobody joined")
		get_tree().quit(20)
		return
	var port := Net.client.port
	print("[test] guest on port %d, waiting for an invite" % port)
	while Time.get_ticks_msec() < until:
		await Account.friends(true)
		if not Account.party_invites.is_empty():
			print("[test] guest: invite ", Account.party_invites[0])
			social.respond_invite(int(Account.party_invites[0].id), true)
			break
		await get_tree().create_timer(2.0).timeout
	while Time.get_ticks_msec() < until:
		await get_tree().create_timer(1.0).timeout
		if Net.client and Net.client.port != port and Net.client.connected and not _traveling:
			await get_tree().create_timer(5.0).timeout
			print("[test] guest: now on port %d in %s, party %s" % [Net.client.port, world.realm_id, social.party.get("members", [])])
			await _quit()
			return
	print("[test] guest: never moved")
	get_tree().quit(21)


## --economy-test (online): the Chambers vault, the forge and /give.
func _economy_test() -> void:
	var client := Net.client
	var wait := func(seconds: float) -> void:
		await get_tree().create_timer(seconds).timeout
		while _traveling or player.frozen: await get_tree().process_frame
	print("[test] dots %d, developer %s" % [Account.dots(), Account.is_developer()])
	await travel("chambers")
	await wait.call(1.5)
	var vault_bags := GameServer.bags_in(world.realm_id, player.player_id).filter(func(b: Dictionary) -> bool: return b.type == "vault")
	print("[test] in %s (%s): %d vault chests" % [world.display_name, world.realm_id, vault_bags.size()])
	if vault_bags.is_empty():
		get_tree().quit(10)
		return
	var first: Dictionary = vault_bags[0]
	client.send_action("chat", ["/give %s G2_bow" % Account.username()])
	await wait.call(1.5)
	var held := stats.backpack.find_custom(func(i: Variant) -> bool: return i != null)
	print("[test] chest 1 holds %s; backpack slot %d" % [first.items.map(func(i: Variant) -> String: return i.id if i else "-"), held])
	# Walk there (the server checks moves are believable).
	var start := player.global_position
	if _args.has("economy-shot"):
		await get_tree().create_timer(2.0).timeout
		get_viewport().get_texture().get_image().save_png(str(_args["economy-shot"]))
	var steps := maxi(40, ceili(start.distance_to(first.pos) / 0.2))
	for k in steps:
		player.global_position = start.lerp(Vector3(first.pos.x, start.y, first.pos.z), (k + 1.0) / steps)
		await get_tree().create_timer(0.05).timeout
	await wait.call(1.0)
	if held >= 0:
		var moving: String = stats.backpack[held].id
		var free: int = first.items.find(null)
		GameServer.request_move(player.player_id, {kind = "pack", key = held}, {kind = "bag", key = free, bag = first.id})
		await wait.call(3.0)
		print("[test] moved %s into the vault: chest now %s" % [moving, GameServer.bag(first.id).items.map(func(i: Variant) -> String: return i.id if i else "-")])
	await travel("hall")
	await wait.call(1.5)
	var forge_place := {}
	for i in stats.backpack.size():
		if Dots.dismantle_value(stats.backpack[i]) > 0:
			forge_place = {kind = "pack", key = i}
			break
	if forge_place.is_empty():
		client.send_action("chat", ["/give %s G5_bow" % Account.username()])
		await wait.call(1.5)
		forge_place = {kind = "pack", key = stats.backpack.find_custom(func(i: Variant) -> bool: return i != null and i.id == "G5_bow")}
	var before := Account.dots()
	var item: Item = stats.item_at(forge_place) if forge_place.key >= 0 else null
	print("[test] dismantling %s (worth %d) at %s" % [item.id if item else "nothing", Dots.dismantle_value(item), forge_place])
	if item:
		client.send_action("forge", [forge_place, item.id])
		await wait.call(3.0)
	print("[test] dots %d -> %d" % [before, Account.dots()])
	await _quit()


func _debug_online() -> void:
	if _args.has("account"):
		Account.set_url(_args.account)
	var login: PackedStringArray = str(_args.get("login", "p2:12345")).split(":", true, 1)
	var r: Dictionary
	if _args.has("saved-session"):
		login[0] = Account.username()
		r = {ok = await Account.refresh(), error = "The saved account session could not be refreshed."}
	else:
		r = await Account.login(login[0], login[1])
	if not r.ok:
		print("[test] login failed: ", r.error)
		get_tree().quit(2)
		return
	if Account.characters().is_empty():
		await Account.create_character(str(_args.get("class", "archer")))
	var target: PackedStringArray = str(_args.online).split(":")
	print("[test] logged in as %s, character #%d, joining %s" % [login[0], Account.character_id(), _args.online])
	if str(_args.online) == "singleplayer":
		_start_singleplayer()
	else:
		_join_server(target[0], int(target[1]) if target.size() > 1 else Net.DEFAULT_PORT)
	while Net.client == null:
		await get_tree().process_frame
	var client := Net.client
	var outcome: Array = []
	client.refused.connect(func(reason: String) -> void: outcome.append("refused: " + reason))
	client.welcomed.connect(func(_i: Dictionary) -> void: outcome.append("welcomed"))
	while outcome.is_empty():
		await get_tree().process_frame
	print("[test] ", outcome[0])
	if outcome[0] != "welcomed":
		get_tree().quit(3)
		return
	while _traveling or player.frozen:
		await get_tree().process_frame
	print("[test] in %s at %s, level %d, hp %d/%d" % [world.display_name, player.global_position, stats.level, stats.hp, stats.max_hp])
	print("[test] account level %d (%d xp), playing #%d %s, slots %d/%d" % [Account.progress().level, Account.progress().xp,
			Account.character_id(), stats.class_id, Account.characters().size(), Account.slots()])
	if _args.has("castle-review"):
		client.send_action("camp_test", ["arena", "castle"])
		return
	if _args.has("endgame-play"):
		# Interactive endgame run: into Realm 1, then close it so the castle opens (test servers only).
		await travel("realm_1")
		while _traveling or player.frozen: await get_tree().process_frame
		await get_tree().create_timer(2.0).timeout
		client.send_action("dungeon_test", ["close"])
		return
	if _args.has("world-play"):
		# Interactive world tour (Desktop "Play World.sh"): straight onto the Surface.
		await travel("realm_1")
		while _traveling: await get_tree().process_frame
		print("[test] world-play: in %s at %s" % [world.display_name, player.global_position])
		return
	if _args.has("play"):
		return  # Interactive launch: stay in the game instead of taking a test screenshot and quitting.
	if _args.has("campaign-test") or _args.has("boss-sync-test") or _args.has("party-test"):
		var qa := OnlineQA.new()
		qa.main = self
		add_child(qa)
		await qa.run(_args)
		return
	if _args.has("fellowship-test"):
		var fq := FellowshipQA.new()
		fq.main = self
		add_child(fq)
		await fq.run()
		return
	if _args.has("ui-tour"):
		var tour := FellowshipUITour.new()
		tour.main = self
		add_child(tour)
		await tour.run(str(_args["ui-tour"]))
		return
	if _args.has("valley-look"):
		var look := ValleyLook.new()
		look.main = self
		add_child(look)
		await look.run(str(_args["valley-look"]))
		return
	if _args.has("map-test"):
		var map_test := TravelMapTest.new()
		map_test.main = self
		add_child(map_test)
		await map_test.run(str(_args["map-test"]), str(_args.get("map-role", "lead")), str(_args.get("map-partner", "p3")))
		return
	if _args.has("economy-test"):
		await _economy_test()
		return
	if _args.has("moderation-test"):
		var mod = load("res://tools/dev/moderation_test.gd").new()
		mod.main = self
		add_child(mod)
		await mod.run(str(_args["moderation-test"]))
		return
	if _args.has("space-test"):
		return  # tools/test_space_online.gd drives the session
	if _args.has("xsocial-test"):
		await _xsocial_test(str(_args["xsocial-test"]))
		return
	if _args.has("raid-test"):
		await _raid_test()
		return
	if _args.has("placement-shots"):
		await _placement_shots(str(_args["placement-shots"]))
		return
	if _args.has("visit-raid"):
		await _visit_raid(str(_args["visit-raid"]))
		return
	if _args.has("dungeon-test"):
		await travel("realm_1")
		while _traveling or player.frozen: await get_tree().process_frame
		await get_tree().create_timer(1.0).timeout
		client.send_action("dungeon_test", ["portal"])
		await get_tree().create_timer(1.0).timeout
		for child in world.get_children():
			if child is DungeonPortal and not child.data.get("exit", false):
				hud.interaction.update_prompt(player, false)
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir().path_join("goblins_cave_online_portal.png"))
				print("[test] interacting with ", child.data.id)
				child.target.activate(player)
				break
		await get_tree().create_timer(1.0).timeout
		while _traveling or player.frozen: await get_tree().process_frame
		if not world is DungeonWorld:
			print("[test] ERROR: did not arrive in dungeon")
			get_tree().quit(4)
			return
		print("[test] dungeon arrived: ", world.realm_id, " rooms=", world.layout.rooms.size(), " boss room=", world.layout.boss)
		await get_tree().create_timer(2.0).timeout
		get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir().path_join("goblins_cave_online_spawn.png"))
		client.send_action("dungeon_test", ["boss"])
		await get_tree().create_timer(1.0).timeout
		while _traveling or player.frozen: await get_tree().process_frame
		await get_tree().create_timer(5.0).timeout
		var present := false
		for candidate in Boss.all:
			if candidate.def.id == "goblin_king": present = true
		print("[test] dungeon boss present=", present, " pos=", player.global_position)
		get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir().path_join("goblins_cave_online_boss.png"))
		if not present:
			get_tree().quit(5)
			return
		client.send_action("dungeon_test", ["defeat"])
		await get_tree().create_timer(20.0).timeout
		var boss_exit: DungeonPortal
		for child in world.get_children():
			if child is DungeonPortal and str(child.data.id) != "spawn_exit" and child.data.get("exit", false): boss_exit = child
		print("[test] boss exit present=", is_instance_valid(boss_exit), " bags=", GameServer.bags_in(world.realm_id, player.player_id).size())
		if not is_instance_valid(boss_exit):
			get_tree().quit(6)
			return
		_place_player(boss_exit.global_position)
		while player.frozen: await get_tree().process_frame
		await get_tree().create_timer(1.0).timeout
		boss_exit.target.activate(player)
		await get_tree().create_timer(1.0).timeout
		while _traveling or player.frozen: await get_tree().process_frame
		print("[test] exit returned to ", world.realm_id)
		if world.realm_id != "realm_1":
			get_tree().quit(7)
			return
		await _quit()
		return
	if _args.has("ui-shots"):
		var dir: String = _args["ui-shots"]
		var snap := func(file: String) -> void:
			await get_tree().create_timer(0.8).timeout
			get_viewport().get_texture().get_image().save_png(dir + "/" + file)
		await snap.call("hud.png")
		hud.account_bar.toggle()
		await snap.call("drawer.png")
		hud.account_bar.toggle()
		hud.picker.open()
		await snap.call("picker.png")
		hud.picker._tabs.current_tab = 1
		await get_tree().create_timer(1.5).timeout
		await snap.call("fallen.png")
		hud.picker.close_drop()
		var dialog := NewCharacterDialog.new()
		hud.add_dialog(dialog)
		await snap.call("new_character.png")
		dialog.queue_free()
		var dead: Array = await Account.graveyard()
		if not dead.is_empty():
			var record := DeathRecord.new(dead[0], true, "Close")
			hud.add_dialog(record)
			await snap.call("death_record.png")
			record.queue_free()
	if _args.has("social-test"):
		await _social_test()
	if _args.has("switch-class"):
		var wanted: String = _args["switch-class"]
		var target_id := 0
		for c: Dictionary in Account.characters():
			if c.get("class", "") == wanted:
				target_id = int(c.id)
		if target_id == 0:
			var made: Dictionary = await Account.create_character(wanted)
			target_id = int(made.data.get("id", 0)) if made.ok else 0
			print("[test] created %s #%d: %s" % [wanted, target_id, made.get("error", "ok")])
		if target_id != 0:
			_switch_character(target_id)
			await Net.client.switched
			await get_tree().create_timer(0.5).timeout
			print("[test] switched: class %s, model %s, weapon %s, armor %s, hp %d/%d" % [stats.class_id,
					str(player.model.get("class_id")),
					stats.gear.weapon.id if stats.gear.weapon else "-", stats.gear.armor.id if stats.gear.armor else "-",
					stats.hp, stats.max_hp])
	if _args.has("realm"):
		await travel("realm_1")
		while _traveling or player.frozen:
			await get_tree().process_frame
		print("[test] in %s (%s)" % [world.display_name, world.realm_id])
		if _args.has("goblins") and world is IslandWorld:
			var island := world as IslandWorld
			var site := island.find_pack_site("goblin_pack", island.find_biome_point(Biomes.WOODS))
			if not site.is_empty():
				var stand: Vector3 = site.pos + Vector3(0, 0, 13)
				_place_player(Vector3(stand.x, world.ground_height(stand.x, stand.z), stand.z))
				await _wait_for_ground()
				print("[test] near goblins at ", player.global_position)
		if _args.has("boss") and world is IslandWorld:
			var spec: Array = BOSS_ARGS[_boss_key()]
			for fort in (world as IslandWorld).generator.strongholds:
				if fort.biome_id == spec[2]:
					_place_player((world as IslandWorld).generator.surface(Vector2(fort.center) + Vector2(0, float(_args.get("near", "12")))))
					await _wait_for_ground()
					print("[test] near the %s stronghold at %s" % [spec[0], player.global_position])
					break
	if _args.has("fight"):
		var until := Time.get_ticks_msec() + int(float(_args.fight) * 1000.0)
		var hits_seen := 0
		while Time.get_ticks_msec() < until and Net.is_client():
			var foes := get_tree().get_nodes_in_group("realm_creatures").filter(func(e: Node) -> bool:
				return e is Enemy and (e as Enemy).mirror and (e as Enemy).is_alive() and e.collision_layer != 0)
			if not foes.is_empty():
				foes.sort_custom(func(a: Node3D, b: Node3D) -> bool:
					return a.global_position.distance_to(player.global_position) < b.global_position.distance_to(player.global_position))
				player.debug_aim = foes[0].global_position
				Input.action_press("shoot")
			else:
				Input.action_release("shoot")
			hits_seen = maxi(hits_seen, foes.size())
			await get_tree().create_timer(0.1).timeout
		Input.action_release("shoot")
		print("[test] fought: most enemies seen at once %d" % hits_seen)
		for b in Boss.all:
			if is_instance_valid(b) and b.mirror:
				print("[test] boss %s: state %d phase %d hp %d/%d shell %d/%d hazards %d" % [b.def.id, b.state, b.phase,
						b.hp, b.max_hp, b.shell_hp, b.shell_max, b.hazards.count()])
	if _args.has("die-now"):  # test: go to the realm and take a lethal hit
		await travel("realm_1")
		while _traveling or player.frozen: await get_tree().process_frame
		await get_tree().create_timer(4.5).timeout  # past the arrival protection
		print("[test] stats before death: level %d, %s" % [stats.level, stats.to_data().get("stats", {})])
		Net.client.send_action("hurt", [999999, 5000.0, true, false, "test"])
		if not _args.has("die-wait"): _args["die-wait"] = "10"
	if _args.has("die-wait"):
		var until := Time.get_ticks_msec() + int(float(_args["die-wait"]) * 1000.0)
		while not _dead and Time.get_ticks_msec() < until:
			await get_tree().create_timer(0.2).timeout
		print("[test] died: %s" % _dead)
		if _dead:
			await get_tree().create_timer(2.5).timeout
			var records := get_tree().root.find_children("", "DeathRecord", true, false)
			print("[test] death record shown: %d, account %d xp" % [records.size(), Account.progress().xp])
			if _args.has("online-shot"):
				get_viewport().get_texture().get_image().save_png(str(_args["online-shot"]).replace(".png", "_death.png"))
			for shown in records:
				(shown as DeathRecord).close()
			await get_tree().create_timer(1.0).timeout
			var next := 0
			for c: Dictionary in Account.characters():
				next = int(c.id)
			if next == 0:
				var made: Dictionary = await Account.create_character("merrow")
				next = int(made.data.get("id", 0))
			_switch_character(next)
			while _dead or _traveling or player.frozen:
				await get_tree().process_frame
			print("[test] back in %s as %s #%d" % [world.display_name, stats.class_id, Account.character_id()])
	await get_tree().create_timer(float(_args.get("online-wait", 3.0))).timeout
	var mirrors := get_tree().get_nodes_in_group("realm_creatures").filter(func(e: Node) -> bool: return e is Enemy and (e as Enemy).mirror)
	print("[test] report: online=%s mirrors=%d remote_players=%d bags=%d hp=%d/%d mp=%d level=%d xp=%d rtt=%d ms" % [
			Net.is_client(), mirrors.size(), get_tree().get_nodes_in_group("remote_players").size(),
			GameServer.bags_in(world.realm_id, player.player_id).size(), stats.hp, stats.max_hp, stats.mp,
			stats.level, stats.xp, roundi(Net.client.rtt * 1000.0) if Net.client else -1])
	for other in get_tree().get_nodes_in_group("remote_players"):
		print("[test] remote player %d layer %d (my mask %d)" % [other.player_id, other.collision_layer, player.collision_mask])
	if _args.has("online-shot"):
		get_viewport().get_texture().get_image().save_png(_args["online-shot"])
	get_tree().quit()


## Names and combat text keep a real size, held readable between a minimum
## and a maximum on screen and not drawn past their reach (WorldLabels).
func _readable_world_label(node: Node) -> void:
	if node is Label3D:
		node.no_depth_test = true
		if node.font == null: node.font = UIStyle.bold()
		WorldLabels.register(node)


## --raid-test (with a --test server): a raid run, a trade and a party film, end to end.
func _raid_test() -> void:
	var client := Net.client
	var fail := func(code: int, why: String) -> void:
		print("[raid] FAIL ", why)
		get_tree().quit(code)
	var settle := func(seconds: float) -> void:
		await get_tree().create_timer(seconds).timeout
		while _traveling or player.frozen: await get_tree().process_frame
	await travel("realm_1")
	await settle.call(1.0)
	client.send_action("raid_test", ["door", "manor"])
	await settle.call(4.0)
	var entrance: RaidEntrance = null
	for node in world.find_children("*", "RaidEntrance", true, false): entrance = node
	if entrance == null or entrance.target == null:
		fail.call(3, "no Manor entrance near its door (player at %s)" % player.global_position)
		return
	print("[raid] entrance built at ", entrance.global_position)
	entrance.target.activate(player)
	await settle.call(2.0)
	await settle.call(2.0)
	if not world is RaidWorld:
		fail.call(4, "did not arrive in the raid (in %s)" % world.realm_id)
		return
	var raid := world as RaidWorld
	print("[raid] inside ", raid.realm_id, " chests=", raid.chests.size(), " wards=", raid.wards.size(), " lit=", raid.lit_count())
	var ward_index := int(raid.wards[0].index)
	client.send_action("raid_test", ["ward", ward_index])
	await settle.call(1.5)
	var ward_prop: RaidWard = raid._ward_props.get(ward_index)
	ward_prop.target.activate(player)
	await settle.call(1.5)
	print("[raid] ward put out: ", not raid.lit.has(ward_index), " lit now ", raid.lit_count())
	if raid.lit.has(ward_index):
		fail.call(5, "the ward still burns")
		return
	client.send_action("raid_test", ["room"])
	client.send_action("raid_test", ["give", "hoard_key", 1])
	var hoard := int(raid.chests[0].index)
	client.send_action("raid_test", ["chest", hoard])
	await settle.call(1.5)
	var chest_prop: LootBag = raid._chest_props.get(hoard)
	var chest_target := chest_prop.get_child(chest_prop.get_child_count() - 1) as RaidChestTarget
	print("[raid] at hoard: player ", player.global_position, " chest ", chest_prop.global_position, " keys ", Exchanges.count(player.stats, "hoard_key"),
		" target ", chest_target != null, " available ", chest_target.available(player) if chest_target else false)
	chest_target.activate(player)
	await settle.call(2.0)
	var reveal := get_tree().get_first_node_in_group("chest_reveal")
	var bags := GameServer.bags_in(raid.realm_id, player.player_id)
	print("[raid] hoard opened: ", raid.opened.has(hoard), " reveal=", reveal != null, " bags=", bags.size(), " woke=", raid.woken,
		" items=", (bags[0].items as Array).filter(func(i: Variant) -> bool: return i != null).size() if not bags.is_empty() else 0)
	if not raid.opened.has(hoard) or bags.is_empty():
		fail.call(6, "the hoard did not open")
		return
	# Out through the hole, back to the door.
	var exit: DungeonPortal = null
	for child in raid.get_children():
		if child is DungeonPortal: exit = child
	_place_player(exit.global_position)
	await settle.call(1.0)
	exit.target.activate(player)
	await settle.call(2.0)
	await settle.call(1.0)
	print("[raid] back in ", world.realm_id, " at ", player.global_position)
	# A trade at the summit: the Butcher takes hides and bones for beast essence.
	client.send_action("raid_test", ["give", "M_hide", 4])
	client.send_action("raid_test", ["give", "M_bone", 2])
	client.send_action("raid_test", ["npc", "butcher"])
	await settle.call(2.0)
	var before := Exchanges.count(player.stats, "E_beast")
	client.send_action("trade", ["butcher", "hides", Exchanges.hour_now()])
	await settle.call(1.5)
	print("[raid] traded: beast essence ", before, " -> ", Exchanges.count(player.stats, "E_beast"))
	if Exchanges.count(player.stats, "E_beast") <= before:
		fail.call(7, "the trade did not happen")
		return
	# A party film, then standing where it ended.
	var start := player.global_position
	client.send_action("raid_test", ["film"])
	var waited := 0.0
	while not campaign.cinematic.is_playing() and waited < 5.0:
		await get_tree().process_frame
		waited += get_process_delta_time()
	print("[raid] film playing: ", campaign.cinematic.is_playing())
	while campaign.cinematic.is_playing() and waited < 40.0:
		await get_tree().process_frame
		waited += get_process_delta_time()
	await settle.call(2.5)
	print("[raid] after the film moved ", start.distance_to(player.global_position), " m")
	if start.distance_to(player.global_position) < 3.0:
		fail.call(8, "the film did not place the player")
		return
	print("[raid] ALL OK")
	await _quit()


## --visit-raid=<site> (with a --test server, on a display): walks into that raid and hands
## over a free camera (tools/raids/fly_camera.gd) to look round it; F switches to walking.
func _visit_raid(id: String) -> void:
	var client := Net.client
	var settle := func(seconds: float) -> void:
		await get_tree().create_timer(seconds).timeout
		while _traveling or player.frozen: await get_tree().process_frame
	await settle.call(2.0)
	await travel("realm_1")
	await settle.call(2.0)
	client.send_action("raid_test", ["door", id])
	await settle.call(6.0)
	var entrance: RaidEntrance = null
	for node in world.find_children("*", "RaidEntrance", true, false):
		if (node as RaidEntrance).site_id == id: entrance = node
	if entrance == null or entrance.target == null:
		push_warning("[visit] no raid entrance called %s (sites: %s)" % [id, RaidSites.ORDER])
		return
	entrance.target.activate(player)
	await settle.call(4.0)
	if not world is RaidWorld: return
	# Looking round: the whole place counts as explored.
	if fog_of_war._image != null:
		fog_of_war._image.fill(Color.WHITE)
		fog_of_war._texture.update(fog_of_war._image)
	var cam: Camera3D = load("res://tools/raids/fly_camera.gd").new()
	cam.player = player
	var spawn: Vector3 = (world as RaidWorld).layout.spawn
	cam.home_from = Vector3(0, 55, 45)
	cam.home_to = Vector3.ZERO
	world.add_child(cam)
	print("[visit] inside ", id, " spawn ", spawn)
	if not _args.has("visit-shots"): return
	# --visit-shots=<dir>: fixed stills for judging the build, then quit.
	var dir := str(_args["visit-shots"])
	DirAccess.make_dir_recursive_absolute(dir)
	hud.visible = false
	cam._help.visible = false
	await get_tree().create_timer(4.0).timeout
	for shot: Array in RaidInterior.views(id):
		cam.cutaway = bool(shot[3])
		cam.global_position = shot[1]
		cam.look_at(shot[2], Vector3.UP)
		await get_tree().create_timer(1.2).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(dir.path_join("%s.png" % shot[0]))
		print("[visit] shot ", shot[0])
	# The game's own camera at a few places, with its roof section.
	cam.cutaway = false
	for place: Array in [["game_yard", Vector3(0, 1.5, 8)], ["game_barracks", Vector3(-40, 1.5, 6)], ["game_keep", Vector3(2, 1.5, -24)]]:
		client.send_action("raid_test", ["pos", place[1]])
		await get_tree().create_timer(2.0).timeout
		player.camera.make_current()
		await get_tree().create_timer(2.0).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(dir.path_join("%s.png" % place[0]))
		print("[visit] shot ", place[0])
	await _quit()


## --placement-shots=<dir> (with a --test server, on a display): a still of every trader and
## shopkeeper (the Tavern, the summit, the Rootwell, the capital's market), every raid
## entrance and the inside of each raid place, to check how they stand.
func _placement_shots(dir: String) -> void:
	var client := Net.client
	DirAccess.make_dir_recursive_absolute(dir)
	var cam := Camera3D.new()
	cam.fov = 60.0
	add_child(cam)
	var shoot := func(file: String, eye: Vector3, at: Vector3, wait := 1.5) -> void:
		hud.visible = false
		cam.global_position = eye
		cam.look_at(at, Vector3.UP)
		cam.make_current()
		await get_tree().create_timer(wait).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(dir.path_join(file + ".png"))
		print("[place] ", file)
	var settle := func(seconds: float) -> void:
		await get_tree().create_timer(seconds).timeout
		while _traveling or player.frozen: await get_tree().process_frame
	var front := func(node: Node3D, dist: float, up: float) -> Array:
		var f := -node.global_basis.z.normalized()
		var at := node.global_position + Vector3.UP * 1.2
		return [at + f * dist + Vector3.UP * up + f.cross(Vector3.UP).normalized() * dist * 0.3, at]
	await settle.call(2.0)
	var raid_only := _args.has("raid-only")
	# The Tavern.
	var n := 0
	for keeper: Node in ([] if raid_only else world.find_children("*", "ShopKeeper", true, false)):
		var v: Array = front.call(keeper, 5.5, 1.4)
		await shoot.call("tavern_%02d_%s" % [n, (keeper as ShopKeeper).shop_id], v[0], v[1], 2.0)
		n += 1
	for npc: Node in world.find_children("*", "TownNPC", true, false):
		if npc.name in ["FellowshipRegistrar"] or str(npc.get("title")).contains("Market"):
			var v: Array = front.call(npc, 5.0, 1.4)
			await shoot.call("tavern_%02d_%s" % [n, npc.name], v[0], v[1], 1.5)
			n += 1
	await shoot.call("tavern_market_square", Vector3(0, 24, 40), Vector3(0, 10, 64), 2.0)
	await shoot.call("tavern_broker_walk", Vector3(-2, 12, 76), Vector3(-12, 11, 70), 1.5)
	if _args.has("tavern-only"):
		await _quit()
		return
	# The Surface.
	await travel("realm_1")
	await settle.call(2.0)
	var spots: Array = NpcPlaces.summit() + NpcPlaces.rootwell()
	for spot: Dictionary in ([] if raid_only else spots):
		var f := -Basis(Vector3.UP, float(spot.yaw)).z
		client.send_action("raid_test", ["pos", (spot.pos as Vector3) + f * 4.0 + Vector3.UP * 0.4])
		await settle.call(5.0)
		var at: Vector3 = (spot.pos as Vector3) + Vector3.UP * 1.3
		await shoot.call(("summit_" if spot.has("stall") else "rootwell_") + str(spot.kind), at + f * 6.0 + Vector3.UP * 1.6 + f.cross(Vector3.UP) * 2.0, at, 3.0)
	client.send_action("raid_test", ["pos", Vector3(NpcPlaces.PLAZA.x, 206, NpcPlaces.PLAZA.y)])
	await settle.call(5.0)
	var plaza := Vector3(NpcPlaces.PLAZA.x, 204, NpcPlaces.PLAZA.y)
	var out := Vector3(NpcPlaces.PLAZA.x, 0, NpcPlaces.PLAZA.y).normalized()
	await shoot.call("summit_overview", plaza + out * 40.0 + Vector3(0, 28, 0) + out.cross(Vector3.UP) * 12.0, plaza - out * 10.0, 4.0)
	var beacon := NpcPlaces.beacon()
	await shoot.call("summit_beacon", (beacon.pos as Vector3) + Vector3(8, 4, 10), (beacon.pos as Vector3) + Vector3.UP * 3, 2.0)
	# The capital's market and one town's.
	var shown := 0
	for village: VillageFeature in (world as IslandWorld).generator.villages:
		if raid_only or not village.kind in ["capital", "town"] or shown >= 4: continue
		for market: Dictionary in village.markets:
			if not str(market.shop) in ["hunter", "butcher"]: continue
			var f := -Basis(Vector3.UP, float(market.yaw)).z
			client.send_action("raid_test", ["pos", (market.pos as Vector3) + f * 5.0 + Vector3.UP * 0.5])
			await settle.call(6.0)
			var at: Vector3 = (market.pos as Vector3) + Vector3.UP * 1.2
			at.y = (world as IslandWorld).ground_height(at.x, at.z) + 1.2
			await shoot.call("town_%s_%s" % [village.display_name.to_lower(), market.shop], at + f * 6.5 + Vector3.UP * 2.0 + f.cross(Vector3.UP) * 2.5, at, 3.0)
			shown += 1
	# The raid entrances and inside each place.
	for id: String in RaidSites.ORDER:
		if _args.has("site") and str(_args["site"]) != id: continue
		client.send_action("raid_test", ["door", id])
		await settle.call(6.0)
		var c := RaidSites.position(id)
		var yaw := RaidSites.facing(id)
		var f := Vector3(sin(yaw), 0, cos(yaw))
		var side := f.cross(Vector3.UP)
		await shoot.call("raid_%s_front" % id, c + f * 24.0 + side * 6.0 + Vector3.UP * 7.0, c + Vector3.UP * 4.0, 4.0)
		await shoot.call("raid_%s_side" % id, c + f * 9.0 + side * 15.0 + Vector3.UP * 3.0, c + Vector3.UP * 3.0, 1.5)
		var entrance: RaidEntrance = null
		for node in world.find_children("*", "RaidEntrance", true, false):
			if (node as RaidEntrance).site_id == id: entrance = node
		if entrance == null or entrance.target == null: continue
		entrance.target.activate(player)
		await settle.call(3.0)
		await settle.call(2.0)
		if not world is RaidWorld: continue
		var raid := world as RaidWorld
		# The game's own camera first (the roof cut shows as it does in play).
		hud.visible = false
		player.camera.make_current()
		await get_tree().create_timer(4.0).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(dir.path_join("inside_%s_game.png" % id))
		print("[place] inside_%s_game" % id)
		await shoot.call("inside_%s_spawn" % id, raid.layout.spawn + Vector3(0, 9, 7), raid.layout.spawn + Vector3(0, 1, -10), 1.5)
		var hoard: Vector3 = raid.chests[0].pos
		client.send_action("raid_test", ["chest", int(raid.chests[0].index)])
		await settle.call(3.0)
		hud.visible = false
		player.camera.make_current()
		await get_tree().create_timer(2.5).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(dir.path_join("inside_%s_hoard_game.png" % id))
		await shoot.call("inside_%s_hoard" % id, hoard + Vector3(4, 5, 4), hoard + Vector3.UP * 0.6, 1.5)
		var ward: Vector3 = raid.wards[0].pos
		client.send_action("raid_test", ["ward", int(raid.wards[0].index)])
		await settle.call(3.0)
		await shoot.call("inside_%s_ward" % id, ward + Vector3(3, 2.5, 3), ward + Vector3.UP * 1.2, 2.5)
		await shoot.call("inside_%s_above" % id, Vector3(0, 70, 30), Vector3(0, 0, 0), 3.0)
		var exit: DungeonPortal = null
		for child in raid.get_children():
			if child is DungeonPortal: exit = child
		_place_player(exit.global_position)
		await settle.call(1.0)
		exit.target.activate(player)
		await settle.call(3.0)
	print("[place] done")
	await _quit()
