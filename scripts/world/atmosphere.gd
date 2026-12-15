class_name Atmosphere
extends Node
## Owns the sky, sun, fog, ambient particles and fog-of-war style, and blends
## them smoothly toward the biome the player is standing in.
##
## What tints the whole screen (sky, sun, ambient light, distance fog) only
## takes part of a biome's own look, mixed with plain daylight
## (Biomes.DAY, the Tavern's warm light), so moving between biomes shifts the
## mood gently instead of filtering everything. Biomes with a strong mood
## (BiomeDef.mood) take more of their own look: the Deep Dark takes all of it. The sun keeps one direction, so shadows never swing
## around. The fog of war is colored by region instead (see FogOfWar): from
## the forest you still see sandy fog over the desert.

const BLEND_SPEED := 0.8  # per second; ~1-2 s to settle into a new biome
const FLOATS := ["sun_energy", "sun_pitch", "sun_yaw", "ambient_energy", "fog_density",
		"volumetric_fog_density", "reveal_radius", "fog_of_war_opacity", "torch_energy",
		"particle_hue_variation", "ambient_sky_contribution", "exposure", "saturation", "contrast", "cinematic_grade", "particle_size"]
const COLORS := ["sky_top_color", "sky_horizon_color", "sun_color", "fog_color",
		"fog_of_war_color", "particle_color", "ambient_color"]
const VECTORS := ["particle_velocity"]
## How much of a biome's own look reaches each screen-wide setting (the rest
## is plain daylight). Anything not listed takes the biome's look fully.
const SCREEN_INFLUENCE := {
	sky_top_color = 0.5, sky_horizon_color = 0.45, sun_color = 0.3, sun_energy = 0.4,
	ambient_energy = 0.4, fog_color = 0.3, fog_density = 0.4, volumetric_fog_density = 0.4,
	sun_pitch = 0.0, sun_yaw = 0.0,
}

var env := Environment.new()
var sun := DirectionalLight3D.new()
var particles := GPUParticles3D.new()
var fog_of_war: FogOfWar
## Sun haze and on-screen sun shafts (Options -> Graphics -> Volumetric light).
var volumetric := VolumetricLight.new()
## Debug: force fog of war off (F4).
var fog_of_war_hidden := false
## Time of day runs here (the Surface, realms, the Tavern): DayNight's clock
## dims the sun to dusk and then moonlight, and the sky turns to stars.
var day_cycle := false

var _current := BiomeDef.new()
var _settled := false
var _target: BiomeDef
var _sky_mat := ProceduralSkyMaterial.new()
var _night_mat: ShaderMaterial
var _sky: Sky
var _neutral := Biomes.neutral()
var _grade_layer := CanvasLayer.new()
var _grade_material := ShaderMaterial.new()
var _grade_screen := ColorRect.new()
var _color_curve := Gradient.new()
var _color_lut := GradientTexture1D.new()
var _last_grade := -1.0
var _world_sky: ShaderMaterial
var _cycle_left := 0.0
var _outdoor_sky := Biomes.neutral()


func _ready() -> void:
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)
	var sky := Sky.new()
	sky.sky_material = _sky_mat
	_sky = sky
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	# Keep the biome sky and horizon visible from ground-level camera views.
	env.fog_sky_affect = 0.12
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	# AgX keeps highlights soft but mutes colors: a gentle grade brings back
	# rich, vibrant color and a little depth.
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.05
	# SDFGI, SSAO, SSIL, glow and shadows follow the quality settings
	# (_apply_graphics).
	env.glow_intensity = 0.55
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.3
	env.fog_enabled = true
	# Let glowing blocks and bounce light (from SDFGI) light up the volumetric
	# fog too, not just the lamps: lava and crystals get visible halos.
	env.volumetric_fog_gi_inject = 0.5
	env.volumetric_fog_length = 80.0
	volumetric.sun = sun
	add_child(volumetric)
	world_env.compositor = volumetric.compositor

	# Contact shadows and bounce are tuned centrally in GraphicsSettings so
	# the camera environments in space and the realms use the same treatment.
	add_child(sun)
	add_child(NearbyLightShadows.new())
	_setup_grade()
	_setup_particles()
	AppSettings.graphics_changed.connect(_apply_graphics)
	_apply_graphics()


## The player's quality settings (GraphicsSettings): which effects run.
func _apply_graphics() -> void:
	GraphicsSettings.apply_atmosphere(env, sun, AppSettings.graphics)
	if _target:
		_apply()


## How strong the character's torch should be right now (blended).
func torch_energy() -> float:
	return _current.torch_energy + (DayNight.night() * 0.9 if _cycling() else 0.0)


func _cycling() -> bool:
	return day_cycle and _target != null and not _target.night_sky and not _target.retain_day_sky


## Jump straight to a biome's look (used when arriving in a world).
func snap_to(biome: BiomeDef) -> void:
	_set_palette(biome)
	_target = biome
	_blend(1.0)


func blend_to(biome: BiomeDef, delta: float) -> void:
	GraphicsSettings.fit_sun_shadows(sun, AppSettings.graphics)  # overhead or free-look shadow map
	if biome != _target:
		_settled = false
		_set_palette(biome)
	_target = biome
	if fog_of_war: fog_of_war.visible = (_target.fog_of_war_enabled or fog_of_war.regional) and not fog_of_war_hidden
	if _settled:
		# Settled, but the time of day still moves on.
		if _cycling() or (day_cycle and _target.retain_day_sky):
			_cycle_left -= delta
			if _cycle_left <= 0.0:
				_cycle_left = 0.25
				_apply()
			# The sun (and its shadows) turns every frame; colours, fog and the
			# sky follow every quarter second, where small steps don't show.
			if _cycling(): sun.rotation_degrees = _sun_rotation(_current)
		return
	_blend(1.0 - exp(-BLEND_SPEED * delta * 3.0))


func _blend(t: float) -> void:
	var remaining := 0.0
	for prop in FLOATS:
		var goal: float = _goal(prop)
		_current.set(prop, lerpf(_current.get(prop), goal, t))
		remaining = maxf(remaining,absf(float(_current.get(prop))-goal))
	for prop in COLORS:
		var goal: Color = _goal(prop)
		_current.set(prop, (_current.get(prop) as Color).lerp(goal, t))
		var difference: Color = _current.get(prop)-goal
		remaining = maxf(remaining,maxf(absf(difference.r),maxf(absf(difference.g),absf(difference.b))))
	for prop in VECTORS:
		_current.set(prop, (_current.get(prop) as Vector3).lerp(_target.get(prop), t))
		remaining = maxf(remaining,(_current.get(prop) as Vector3).distance_to(_target.get(prop)))
	_apply()
	_settled = remaining<.0001


## Where a setting is heading: the biome's look, or for screen-wide settings
## outdoors, its look mixed with plain daylight.
func _goal(prop: String) -> Variant:
	var own: Variant = _target.get(prop)
	if _target.indoor or not SCREEN_INFLUENCE.has(prop):
		return own
	var k: float = SCREEN_INFLUENCE[prop]
	k = 1.0 - (1.0 - k) * (1.0 - _target.mood)
	if own is Color:
		return (_neutral.get(prop) as Color).lerp(own, k)
	# A biome without haze (the woods) has none at all, not daylight's.
	if prop in ["fog_density", "volumetric_fog_density"] and float(own) <= 0.0:
		return 0.0
	var value := lerpf(_neutral.get(prop), own, k)
	# Keep distant terrain readable without washing out its colours; the
	# volumetric haze (light beams, glow round lamps) keeps more of its own.
	if prop == "fog_density":
		value *= 0.2
	elif prop == "volumetric_fog_density":
		value *= 0.4
	return value


func _apply() -> void:
	var c := _current
	if _cycling():
		_outdoor_sky = _current.duplicate() as BiomeDef
		c = _at_time_of_day(c)
	_sky_mat.sky_top_color = c.sky_top_color
	_sky_mat.sky_horizon_color = c.sky_horizon_color
	_sky_mat.ground_horizon_color = c.sky_horizon_color
	_sky_mat.ground_bottom_color = c.fog_color.darkened(0.5)
	_apply_night_sky(c)
	var graphics := AppSettings.graphics
	env.ambient_light_color = c.ambient_color
	env.ambient_light_sky_contribution = c.ambient_sky_contribution
	env.ambient_light_energy = c.ambient_energy * GraphicsSettings.ambient_factor(graphics)
	# GI reads the tuned ambient/sky mix too, keeping open-air shade readable.
	# `indoor` on the Tavern means its own palette, not a sealed interior.
	env.sdfgi_read_sky_light = true
	env.tonemap_exposure = c.exposure
	env.adjustment_saturation = c.saturation
	env.adjustment_contrast = c.contrast
	_update_grade(c.cinematic_grade)
	env.fog_light_color = c.fog_color
	env.fog_density = c.fog_density
	var gi_wanted: bool = GraphicsSettings.level(graphics, "gi") > 0 and not (_target != null and _target.get_meta("no_gi", false))
	if env.sdfgi_enabled != gi_wanted: env.sdfgi_enabled = gi_wanted
	# The far ranges round the sea are veiled in the same haze (horizon_range.gdshader), linear.
	var far_haze := c.fog_color.srgb_to_linear()
	RenderingServer.global_shader_parameter_set(&"horizon_haze", Vector3(far_haze.r, far_haze.g, far_haze.b))
	var fog_volume := fog_of_war != null and fog_of_war.visible and fog_of_war.uses_volume()
	# The sun haze (VolumetricLight) needs the volumetric fog on wherever the sun shines.
	var haze := c.sun_energy > 0.05 and VolumetricLight.haze_allowed(graphics)
	env.volumetric_fog_enabled = (c.volumetric_fog_density > 0.001 or fog_volume or haze) and GraphicsSettings.volumetric_fog_allowed(graphics)
	env.volumetric_fog_length = maxf(140.0 if fog_volume else 80.0, GraphicsSettings.volumetric_length(graphics))
	env.volumetric_fog_density = c.volumetric_fog_density
	env.volumetric_fog_albedo = c.fog_color.lightened(0.4)
	sun.light_color = c.sun_color
	sun.light_energy = c.sun_energy
	sun.rotation_degrees = Vector3(-c.sun_pitch, c.sun_yaw, 0)

	var pm := particles.process_material as ParticleProcessMaterial
	pm.direction = c.particle_velocity.normalized()
	pm.initial_velocity_min = c.particle_velocity.length() * 0.6
	pm.initial_velocity_max = c.particle_velocity.length() * 1.2
	(particles.draw_pass_1 as QuadMesh).size = Vector2.ONE * c.particle_size
	particles.amount_ratio = c.particle_color.a * GraphicsSettings.particle_ratio(graphics)
	particles.emitting = particles.amount_ratio > 0.0
	pm.color = Color(c.particle_color, 1.0)
	pm.hue_variation_min = -c.particle_hue_variation
	pm.hue_variation_max = c.particle_hue_variation

	if fog_of_war:
		fog_of_war.visible = (_target.fog_of_war_enabled or fog_of_war.regional) and not fog_of_war_hidden
		fog_of_war.set_style(c.fog_of_war_color, c.reveal_radius, c.fog_of_war_opacity)


## Only the world is filtered: CanvasLayer 0 precedes the HUD's layer 1.
func _setup_grade() -> void:
	_grade_layer.layer = 0
	_grade_layer.add_to_group("film_keep")  # the world grade stays on under films
	add_child(_grade_layer)
	var screen := _grade_screen
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_grade_material.shader = preload("res://shaders/world_cinematic.gdshader")
	screen.material = _grade_material
	_grade_layer.add_child(screen)
	_color_curve.offsets = PackedFloat32Array([0.0, 0.2, 0.5, 0.8, 1.0])
	_color_curve.colors = PackedColorArray([Color.BLACK,Color(0.2,0.2,0.2),Color(0.5,0.5,0.5),Color(0.8,0.8,0.8),Color.WHITE])
	_color_lut.gradient = _color_curve
	_color_lut.width = 256
	env.adjustment_color_correction = _color_lut

func set_world_visible(active: bool) -> void:
	_grade_layer.visible = active

func _update_grade(amount: float) -> void:
	_grade_screen.visible = amount>0.001
	_grade_material.set_shader_parameter("strength", amount)
	if absf(amount-_last_grade)<0.003: return
	_last_grade = amount
	var warm := [Color.BLACK,Color(0.195,0.20,0.205),Color(0.5,0.5,0.5),Color(0.815,0.805,0.79),Color(1.0,1.0,0.995)]
	for i in _color_curve.get_point_count():
		var v := _color_curve.get_offset(i)
		_color_curve.set_color(i,Color(v,v,v).lerp(warm[i],amount))


## A biome's particle palette: each new particle picks one of its colors at
## random (rare colors get a thin slice). Old particles keep theirs and fade
## out over their lifetime, so the change is gradual.
func _set_palette(biome: BiomeDef) -> void:
	var pm := particles.process_material as ParticleProcessMaterial
	if biome.particle_palette.is_empty():
		pm.color_initial_ramp = null
		return
	var ramp := Gradient.new()
	ramp.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	ramp.offsets = PackedFloat32Array()
	ramp.colors = PackedColorArray()
	for stop: Array in biome.particle_palette:
		ramp.add_point(stop[0], stop[1])
	var tex := GradientTexture1D.new()
	tex.gradient = ramp
	pm.color_initial_ramp = tex


## Embers / snow / spores / dust drifting around the player.
func _setup_particles() -> void:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(20, 6, 20)
	pm.spread = 25.0
	pm.gravity = Vector3.ZERO
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.6
	particles.process_material = pm
	particles.amount = 800
	particles.lifetime = 6.0
	particles.preprocess = 6.0
	particles.visibility_aabb = AABB(Vector3(-30, -15, -30), Vector3(60, 30, 60))
	particles.position.y = 4.0

	var quad := QuadMesh.new()
	quad.size = Vector2(0.08, 0.08)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.vertex_color_use_as_albedo = true  # each particle's own (possibly rainbow) color
	quad.material = mat
	particles.draw_pass_1 = quad


## Particles and the sun haze follow this node (the player).
func attach_particles(to: Node3D) -> void:
	volumetric.anchor = to
	if particles.get_parent():
		particles.reparent(to, false)
	else:
		to.add_child(particles)


## The biome's look at this time of day (a copy): the sun lowers and warms
## toward dusk, then hands over to a pale moon from the other side; ambient
## light dims and turns blue, fog darkens, the exposure lifts a little so the
## night stays readable.
func _sun_rotation(base: BiomeDef) -> Vector3:
	var t := DayNight.time()
	if DayNight.night(t) < 0.5:
		return Vector3(-lerpf(6.0, base.sun_pitch, smoothstep(0.0, 0.75, DayNight.sun(t))), base.sun_yaw, 0)
	return Vector3(-38.0, base.sun_yaw + 140.0, 0)


func _at_time_of_day(base: BiomeDef) -> BiomeDef:
	var c := base.duplicate() as BiomeDef
	var t := DayNight.time()
	var n := DayNight.night(t)
	var gold := DayNight.golden(t)
	var height := DayNight.sun(t)
	var day_light := 1.0 - smoothstep(0.3, 0.5, n)
	var moon_light := smoothstep(0.5, 0.75, n)
	if n < 0.5:
		c.sun_pitch = lerpf(6.0, base.sun_pitch, smoothstep(0.0, 0.75, height))
		c.sun_energy = base.sun_energy * lerpf(1.0, 0.55, gold) * day_light
		c.sun_color = base.sun_color.lerp(Color(1.0, 0.55, 0.3), gold * 0.7)
	else:
		c.sun_pitch = 38.0
		c.sun_yaw = base.sun_yaw + 140.0
		c.sun_energy = 0.28 * moon_light
		c.sun_color = Color(0.6, 0.7, 1.0)
	c.ambient_energy = base.ambient_energy * lerpf(1.0, 0.5, n)
	c.ambient_color = base.ambient_color.lerp(Color(1.0, 0.72, 0.55), gold * 0.3).lerp(Color(0.35, 0.45, 0.85), n * 0.6)
	c.fog_color = base.fog_color.lerp(Color(0.85, 0.5, 0.4), gold * 0.3).lerp(Color(0.04, 0.06, 0.13), n * 0.8)
	c.exposure = base.exposure * lerpf(1.0, 1.18, n)
	c.volumetric_fog_density = base.volumetric_fog_density * lerpf(1.0, 0.6, n)
	return c


## Night worlds (BiomeDef.night_sky) swap in the starry sky with the moon at
## the light; time-of-day worlds use the world sky (world_sky.gdshader).
func _apply_night_sky(c: BiomeDef) -> void:
	if _cycling() or (day_cycle and _target != null and _target.retain_day_sky):
		# Cave lighting stays local; looking out still shows the same time of day.
		if _target.retain_day_sky: c = _at_time_of_day(_outdoor_sky)
		if _world_sky == null:
			_world_sky = ShaderMaterial.new()
			_world_sky.shader = preload("res://shaders/world_sky.gdshader")
			SkyPlanets.apply(_world_sky)
			# The sky changes a little every quarter second: spread its lighting update over frames.
			if _sky: _sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
		if _sky and _sky.sky_material != _world_sky: _sky.sky_material = _world_sky
		var t := DayNight.time()
		_world_sky.set_shader_parameter("haze_color", c.fog_color)
		_world_sky.set_shader_parameter("top_color", c.sky_top_color)
		_world_sky.set_shader_parameter("horizon_color", c.sky_horizon_color)
		_world_sky.set_shader_parameter("ground_color", c.fog_color.darkened(0.5))
		_world_sky.set_shader_parameter("night", DayNight.night(t))
		_world_sky.set_shader_parameter("golden", DayNight.golden(t))
		_world_sky.set_shader_parameter("sun_color", c.sun_color)
		# Where the sun meets the horizon: along the sun's own bearing.
		var sky_yaw := _outdoor_sky.sun_yaw if _target.retain_day_sky else _current.sun_yaw
		var yaw := deg_to_rad(sky_yaw)
		_world_sky.set_shader_parameter("glow_dir", Vector3(sin(yaw), 0.0, cos(yaw)))
		_world_sky.set_shader_parameter("sun_dir", SkyPlanets.sun_direction(sky_yaw))
		_world_sky.set_shader_parameter("clock", Time.get_ticks_msec() / 1000.0)
		return
	var night := _target != null and _target.night_sky
	if night and _night_mat == null:
		_night_mat = ShaderMaterial.new()
		_night_mat.shader = preload("res://shaders/night_sky.gdshader")
	var wanted: Material = _night_mat if night else _sky_mat
	if _sky and _sky.sky_material != wanted: _sky.sky_material = wanted
	if night:
		_night_mat.set_shader_parameter("top_color", c.sky_top_color)
		_night_mat.set_shader_parameter("horizon_color", c.sky_horizon_color)
		_night_mat.set_shader_parameter("ground_color", c.fog_color.darkened(0.6))
		_night_mat.set_shader_parameter("moon_color", c.sun_color.lightened(0.35))
