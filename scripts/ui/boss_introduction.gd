class_name BossIntroduction
extends ResponsiveUILayer
## Local presentation of an authoritative boss intro, never the combat clock.
var _boss: Boss
var _player: Player
var _camera := Camera3D.new()
var _previous: Camera3D
var _start := Transform3D.IDENTITY
var _duration := 0.0
var _elapsed := 0.0
var _angle := 0.0
var _seen := {}
var _name: Label
var _place: Label
var _active := false
var _was_locked := false
var _hidden_layers: Array[CanvasLayer] = []
var _intro_audio := {}
var _marker := Label3D.new()
var _hero: HeroModel
var _hidden_actors: Array[Node3D] = []
var _shown_hits := 0
var _impact := false
var _strike := 0.0

func _ready() -> void:
	layer = 72
	var root := make_ui_root()
	root.theme = UIStyle.theme()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for bottom in [false,true]:
		var bar := ColorRect.new()
		bar.color = Color(0,0,0,.94)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE if bottom else Control.PRESET_TOP_WIDE)
		bar.offset_top = -64 if bottom else 0
		bar.offset_bottom = 0 if bottom else 64
		root.add_child(bar)
	_name = UIStyle.heading("",38)
	_place = UIStyle.label("",18,UIStyle.TEXT_DIM)
	for label in [_name,_place]:
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.anchor_left = .10
		label.anchor_right = .90
		label.anchor_top = .79
		label.anchor_bottom = .79
		root.add_child(label)
	_name.offset_top = -24
	_name.offset_bottom = 28
	_place.offset_top = 32
	_place.offset_bottom = 62
	_name.add_theme_color_override("font_color",UIStyle.GOLD)
	_marker.text = "APPROACH TO FINISH\n▼"
	_marker.font = UIStyle.heading_font()
	_marker.font_size = 44
	_marker.pixel_size = 0.006
	_marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_marker.no_depth_test = true
	_marker.modulate = Color("d5ff58")
	_marker.hide()
	add_child(_marker)
	add_child(_camera)
	hide()

func update(player: Player, world: GameWorld, delta: float, allowed: bool) -> void:
	if not allowed or not is_instance_valid(world) or player.frozen:
		cancel()
		return
	_marker.hide()
	if _active and not is_instance_valid(_boss):
		cancel()
		return
	if is_instance_valid(_boss):
		if is_instance_valid(_hero):
			if not player.player_id in _boss.finish_players or not is_instance_valid(_boss.director) or _boss.director.world!=world:
				cancel()
			else:
				_update_finish(delta)
			return
		if _boss.state!=Enemy.State.INTRO or not is_instance_valid(_boss.director) or _boss.director.world!=world:
			cancel()
			return
	else:
		_boss = null
		for boss: Boss in Boss.all:
			if boss.downed and is_instance_valid(boss.director) and boss.director.world==world:
				if player.player_id in boss.finish_players:
					_begin(boss,player,true)
					_update_finish(delta)
					return
				var gates := boss._gates()
				if gates and not gates.inside_arena(boss._gate_center,player.global_position): continue
				if boss.finish_start<0 and player.global_position.distance_to(boss.encounter_center)<boss.boss_def.bar_radius:
					_marker.global_position = boss.global_position+Vector3.UP*(boss.height()*0.97+0.09*sin(Net.now()*4))
					_marker.show()
				continue
			if boss.state!=Enemy.State.INTRO or not player.player_id in boss.intro_players: continue
			if boss.boss_def.no_intro_camera: continue
			if not is_instance_valid(boss.director) or boss.director.world!=world: continue
			var key := "%d/%d" % [boss.get_instance_id(),boss.intro_serial]
			if _seen.has(key): continue
			_seen[key] = true
			_begin(boss,player)
			break
	if not is_instance_valid(_boss): return
	_hide_ui(get_tree().root)
	_elapsed += delta
	var left := maxf(0,minf(_boss._intro_left,_duration-_elapsed))
	if left<=0:
		cancel()
		return
	var progress := clampf(_elapsed/maxf(.01,_duration),0,1)
	var focus := _boss.global_position+Vector3.UP*_boss.height()*.48
	var reveal := smoothstep(0.08,0.54,progress)
	var radius := clampf(_boss.height()*1.36+_boss.boss_def.hit_radius,8.0,22.0)
	radius *= 1.0-0.18*reveal
	var angle := _angle+lerpf(-.3,.3,smoothstep(0,1,progress))
	_camera.global_position = focus+Vector3(sin(angle)*radius,_boss.height()*lerpf(0.32,-0.14,reveal),cos(angle)*radius)
	_camera.look_at(focus)
	var shot := _camera.global_transform
	shot = _start.interpolate_with(shot,smoothstep(0,1,clampf(_elapsed/1.2,0,1)))
	if left<1.2:
		shot = shot.interpolate_with(player.camera.global_transform,smoothstep(0,1,1-left/1.2))
	_camera.global_transform = shot
	_ui_root.modulate.a = minf(clampf(_elapsed/.9,0,1),clampf(left/.9,0,1))

func _begin(boss: Boss, player: Player, finishing := false) -> void:
	_player = player
	_active = true
	get_tree().node_added.connect(_actor_entered)
	_was_locked = player.cinematic_locked
	_boss = boss
	_duration = maxf(.01,boss._intro_left)
	_elapsed = 0
	_previous = get_viewport().get_camera_3d()
	_start = _previous.global_transform if is_instance_valid(_previous) else player.camera.global_transform
	var direction := player.global_position-boss.global_position
	_angle = atan2(direction.x,direction.z)
	_camera.fov = player.camera.fov
	_camera.global_transform = _start
	_camera.make_current()
	player.cinematic_locked = true
	player._cancel_weapon_actions()
	if finishing:
		_impact = false
		_strike = 0.0
		_shown_hits = 0
		if BinbunFX.shows():
			MagicEffects.sigil(boss,boss.global_position,Color("f45b2a"),5.4,3.8)
		_hero = HeroModel.new(player.class_id)
		add_child(_hero)
		_hero.set_equipment(player.stats.gear.weapon,player.stats.gear.armor)
		if player.model is HeroModel: _hero.set_cape((player.model as HeroModel).cape_style)
		_hero.demo_velocity = Vector3.ZERO
		_camera.fov = 52.0
		_hide_ui(get_tree().root)
		show()
		return
	GameServer.begin_boss_intro(boss.encounter_id,GameServer.player_realm(player.player_id),[player.player_id],_duration)
	_name.text = boss.def.enemy_name
	_place.text = {"blue_dragon":"THE AZURE CRUCIBLE","rimeheart_prism":"CROWN OF THE RIME","vharok":"THE CINDER BASTION","scarab_regent":"COURT OF THE SUN","hollow_crown":"THE HOLLOW THRONE"}.get(boss.def.id,"AWAKENING")
	_ui_root.modulate.a = 0
	_intro_audio = GameAudio.play("boss_intro", Vector3.INF, {bus="SFX", priority=3, duration=_duration})
	_hide_ui(get_tree().root)
	show()

func _hide_ui(node: Node) -> void:
	if node == self: return
	_actor_entered(node)
	if node is CanvasLayer and node.get_viewport() == get_viewport() and node.visible:
		if not node in _hidden_layers: _hidden_layers.append(node)
		node.hide()
	for child in node.get_children(): _hide_ui(child)

func _hide_actor(actor: Node3D) -> void:
	if actor == _player and not is_instance_valid(_hero): return
	if actor.visible and actor not in _hidden_actors:
		_hidden_actors.append(actor)
		actor.hide()


func _actor_entered(node: Node) -> void:
	if (node is RemotePlayer or node is Player) and node.get_viewport()==get_viewport():
		_hide_actor(node)


func _input(event: InputEvent) -> void:
	if not is_instance_valid(_hero) or not is_instance_valid(_boss): return
	if not event is InputEventMouseButton or event.button_index!=MOUSE_BUTTON_LEFT or not event.pressed: return
	get_viewport().set_input_as_handled()
	var t := _boss.finish_time()
	if t<Boss.FINISH_OPEN or t>=Boss.FINISH_DIVE or _boss.finish_hits>=Boss.CORE_HP: return
	if _boss.mirror:
		Net.s_action.rpc_id(1,"finish_tap",[_boss.net_id])
	else:
		_boss.finish_tap(_player.player_id)


# Stage a local equipped hero against the same boss-relative shot on every
# client. The real player's physics body stays at its server position.
func _update_finish(delta: float) -> void:
	var t := maxf(0.0,_boss.finish_time())
	var jump := smoothstep(0.22,1.32,t)
	var float_time := smoothstep(1.05,Boss.FINISH_DIVE,t)
	var dive := smoothstep(Boss.FINISH_DIVE,Boss.FINISH_IMPACT,t)
	var land := smoothstep(Boss.FINISH_IMPACT,4.32,t)
	var out := smoothstep(4.05,Boss.FINISH_DURATION,t)
	var frame := _boss.model.global_transform.orthonormalized()
	var core := frame.affine_inverse()*_boss.model.body_point(Vector3(0,14,-7)*8.0)
	if _shown_hits < _boss.finish_hits:
		_shown_hits = _boss.finish_hits
		_strike = 1.0
		_hero.play_shot()
		BattleFX.fire_slash(_boss,frame*core,_camera.global_basis,0.68 if _shown_hits%2 else -0.68,0.8)
	var pos := Vector3(0,0,-5.7).lerp(Vector3(-0.88,2.32,-4.85),jump)
	pos += Vector3(0.45*float_time,0.2*sin(PI*float_time),0.55*float_time)
	pos = pos.lerp(core+Vector3(-0.42,-0.9,-0.92),dive).lerp(Vector3(0,0,-4),land)
	_strike = maxf(0.0,_strike-delta*6.0)
	pos.z += _strike*0.18
	_hero.global_transform = frame*Transform3D(Basis(Vector3.UP,PI),pos)
	_hero.crouch = sin(smoothstep(0.0,0.44,t)*PI)+sin(land*PI)
	_hero.hold = jump*(1.0-dive)
	_hero.animate(0,delta*0.7)
	var air := jump*(1.0-land)
	_hero.nodes.leg_l.rotation.x += 1.1*air
	_hero.nodes.shin_l.rotation.x -= 1.45*air
	_hero.nodes.leg_r.rotation.x -= 0.36*air
	_hero.nodes.shin_r.rotation.x -= 0.52*air
	_hero.rig.rotation.x -= air*(0.32+0.38*dive)
	_hero.rig.rotation.y += _strike*(0.48 if _shown_hits%2 else -0.48)
	var eye := Vector3(5.4,1.7,-10.6).lerp(Vector3(4.2,3.8,-8.5),jump)
	eye += Vector3(-1.1,0.45,0.95)*float_time+Vector3(2,-2,-1)*land
	var focus := core.lerp(pos+Vector3.UP*0.9,0.42)+Vector3.UP*0.44
	if t>=Boss.FINISH_IMPACT and not _impact:
		_impact = true
		_hero.play_shot()
		for angle in [-0.74,0.74]:
			BattleFX.fire_slash(_boss,frame*core,_camera.global_basis,angle,1.55)
		BinbunFX.burst(_boss,frame*core,Color("fff1a7"),Color("ff5f21"),BinbunFX.IMPACTS,2,0.5)
		GameAudio.play("boss_impact",Vector3.INF,{priority=3})
	var shock := exp(-maxf(t-Boss.FINISH_IMPACT,0.0)*9.0) if _impact else 0.0
	eye.y += sin(t*61.0)*0.14*shock
	_camera.global_position = frame*eye
	_camera.look_at(frame*focus)
	_camera.fov = lerpf(52.0-5.0*float_time+8.0*shock,_player.camera.fov,out)
	_camera.global_transform = _camera.global_transform.interpolate_with(_player.camera.global_transform,out)
	_ui_root.modulate.a = 1.0-out
	_name.text = "BREAK THE CORE" if t<Boss.FINISH_DIVE else "FINAL STRIKE"
	_place.text = ""
	if t>=Boss.FINISH_OPEN and t<Boss.FINISH_DIVE and _boss.finish_hits<Boss.CORE_HP:
		_place.text = "CLICK RAPIDLY     CORE %d / %d" % [Boss.CORE_HP-_boss.finish_hits,Boss.CORE_HP]


func cancel() -> void:
	_marker.hide()
	if is_instance_valid(_hero):
		_hero.queue_free()
		_hero = null
	if _active: get_tree().node_added.disconnect(_actor_entered)
	for actor in _hidden_actors:
		if is_instance_valid(actor): actor.show()
	_hidden_actors.clear()
	if _active and is_instance_valid(_player): _player.cinematic_locked = _was_locked
	if is_instance_valid(_previous) and _camera.current: _previous.make_current()
	elif is_instance_valid(_player) and is_instance_valid(_player.camera) and _camera.current: _player.camera.make_current()
	_previous = null
	_boss = null
	_active = false
	GameAudio.stop(_intro_audio, .12)
	_intro_audio = {}
	for ui in _hidden_layers:
		if is_instance_valid(ui): ui.show()
	_hidden_layers.clear()
	hide()

func clear_world() -> void:
	cancel()
	_seen.clear()

func _exit_tree() -> void: cancel()
