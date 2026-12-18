class_name WorldTravelMap
extends Control
## The waygates' travel map (docs/FELLOWSHIP.md, 5): instead of stepping
## straight through, a gate opens a miniature of the world seen from above at
## an angle: the Surface (its real colours and relief), the Tavern's island
## with its little houses, and Fellowship Valley in its ring of mountains,
## floating on a sunlit sea under drifting clouds. Hover a place to raise it
## and read about it; click to travel. New places: add to DESTINATIONS and a
## builder below.

signal chosen(destination: String)

const DESTINATIONS := [
	{id = "realm_1", name = "The Surface", at = Vector3(-6.5, 0, 1.0), radius = 9.0,
		blurb = "A vast and dangerous land of biomes, dungeons and bosses. Essences and materials wait for the brave."},
	{id = "hall", name = "The Tavern", at = Vector3(9.5, 0, -6.5), radius = 3.6,
		blurb = "The heart of every journey: the market, the forge, the Fellowship Hall and old friends."},
	{id = "fellowship_valley", name = "Fellowship Valley", at = Vector3(9.0, 0, 6.5), radius = 4.2,
		blurb = "A quiet valley of fellowship houses, gardens and pets, ringed by mountains. Home."},
]
const SURFACE_SIZE := 18.0
const SEA_Y := 0.0

var current := ""
var _viewport := SubViewport.new()
var _camera := Camera3D.new()
var _regions := {}  # id -> Node3D
var _hover := ""
var _time := 0.0
var _card := PanelContainer.new()
var _card_title := UIStyle.heading("", 30, UIStyle.ACCENT)
var _card_text := UIStyle.label("", 17, UIStyle.TEXT)
var _card_hint := UIStyle.label("", 15, UIStyle.TEXT_DIM)
var _pins := Control.new()
var _closing := false


## Opens the map over everything; `done` gets the chosen destination.
static func open(host: Node, here: String, done: Callable) -> WorldTravelMap:
	var map := WorldTravelMap.new()
	map.current = here
	map.chosen.connect(done)
	GameScreen.mount(host, map, 40)
	return map


## Travel from anywhere (the Fellowship tab's Travel home).
static func travel_to(destination: String) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null: return
	var main: Node = tree.root.get_node_or_null("Main")
	if main == null:
		for node: Node in tree.root.get_children():
			if node.has_method("travel") and "hud" in node: main = node
	if main: main.travel.call_deferred(destination)


func _ready() -> void:
	# Frees the mouse in first and third person, like every other screen
	# (Hud sets player.ui_blocked while one of the group is open).
	add_to_group("cursor_ui")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UIStyle.theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	var holder := SubViewportContainer.new()
	holder.stretch = true
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	_viewport.own_world_3d = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	holder.add_child(_viewport)
	_build_scene()
	# Soft vignette, title, the hover card and the close button.
	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vignette := ShaderMaterial.new()
	vignette.shader = Shader.new()
	vignette.shader.code = "shader_type canvas_item;\nvoid fragment(){ vec2 d = UV - 0.5; float v = smoothstep(0.35, 0.85, length(d * vec2(1.1, 1.0))); COLOR = vec4(0.02, 0.04, 0.06, v * 0.55); }"
	shade.material = vignette
	add_child(shade)
	_pins.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pins.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pins.draw.connect(_draw_pins)
	add_child(_pins)
	var title := UIStyle.heading("WHERE TO?", 46, UIStyle.TEXT)
	title.position = Vector2(56, 40)
	add_child(title)
	var sub := UIStyle.label("Hover a place, click to travel.  Esc to stay.", 17, UIStyle.TEXT_DIM)
	sub.position = Vector2(60, 98)
	add_child(sub)
	_card.add_theme_stylebox_override("panel", UIStyle.ornament_panel())
	_card.custom_minimum_size.x = 420
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	_card.add_child(column)
	column.add_child(_card_title)
	_card_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_card_text.custom_minimum_size.x = 380
	column.add_child(_card_text)
	column.add_child(_card_hint)
	_card.modulate.a = 0.0
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_card)
	var close := UIStyle.button("Close  [Esc]")
	close.custom_minimum_size = Vector2(170, 44)
	close.focus_mode = Control.FOCUS_NONE
	close.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	close.position = Vector2(-220, 44)
	close.pressed.connect(_close)
	add_child(close)
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.25)
	GameAudio.play("ui.open", Vector3.INF, {cooldown = 0.2})


func _close(destination := "") -> void:
	if _closing: return
	_closing = true
	if destination != "": GameAudio.play("ui.confirm", Vector3.INF, {cooldown = 0.2})
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.18)
	await tw.finished
	if destination != "": chosen.emit(destination)
	queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("menu") or event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_close()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and _hover != "":
		if _hover == current:
			GameAudio.play("ui.error", Vector3.INF, {cooldown = 0.2})
			return
		_close(_hover)


func _process(delta: float) -> void:
	_time += delta
	# A slow sway, leaning a little toward the place under the mouse.
	var lean := Vector3.ZERO
	if _hover != "": lean = (_dest(_hover).at as Vector3) * 0.12
	var orbit := sin(_time * 0.11) * 0.06
	var target := Vector3(1.5, 0.0, 0.5) + lean
	var eye := target + Vector3(sin(orbit) * 30.0, 27.0, cos(orbit) * 30.0)
	_camera.global_position = _camera.global_position.lerp(eye, minf(1.0, delta * 2.5)) if _time > 0.1 else eye
	_camera.look_at(target, Vector3.UP)
	# Hover: the nearest place on screen within its own radius.
	var mouse := get_local_mouse_position() * _viewport_scale()
	var best := ""
	var best_d := INF
	for d: Dictionary in DESTINATIONS:
		var at: Vector3 = d.at
		var c := _camera.unproject_position(at)
		var edge := _camera.unproject_position(at + Vector3(float(d.radius), 0, 0))
		var r := c.distance_to(edge)
		var dist := c.distance_to(mouse)
		if dist < r and dist / r < best_d:
			best_d = dist / r
			best = str(d.id)
	if best != _hover:
		_hover = best
		if _hover != "": GameAudio.play("ui.hover", Vector3.INF, {cooldown = 0.05})
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if _hover != "" else Control.CURSOR_ARROW
	for id: String in _regions:
		var region: Node3D = _regions[id]
		var up := 0.45 if id == _hover else 0.0
		region.position.y = lerpf(region.position.y, up + sin(_time * 0.8 + float(id.length())) * 0.05, minf(1.0, delta * 6.0))
		var glow := 1.0 if id == _hover else 0.0
		region.set_meta("glow", lerpf(float(region.get_meta("glow", 0.0)), glow, minf(1.0, delta * 6.0)))
		for mesh: GeometryInstance3D in region.find_children("*", "GeometryInstance3D", true, false):
			mesh.set_instance_shader_parameter("highlight", float(region.get_meta("glow")))
	_update_card(delta)
	_pins.queue_redraw()


func _viewport_scale() -> float:
	return float(_viewport.size.x) / maxf(1.0, size.x)


func _dest(id: String) -> Dictionary:
	for d: Dictionary in DESTINATIONS:
		if d.id == id: return d
	return {}


func _update_card(delta: float) -> void:
	var d := _dest(_hover)
	_card.modulate.a = move_toward(_card.modulate.a, 1.0 if not d.is_empty() else 0.0, delta * 6.0)
	if d.is_empty(): return
	_card_title.text = str(d.name).to_upper()
	var text := str(d.blurb)
	if d.id == "fellowship_valley":
		text = text if FellowshipClient.member() else "A quiet valley of fellowship houses, gardens and pets. Visit the houses there, or found your own fellowship at the Registrar in the Tavern's Fellowship Hall."
	_card_text.text = text
	_card_hint.text = "You are here" if d.id == current else ("Click to go home to [%s]" % FellowshipClient.name() if d.id == "fellowship_valley" and FellowshipClient.member() else "Click to travel")
	_card_hint.add_theme_color_override("font_color", UIStyle.TEXT_DIM if d.id == current else UIStyle.ACCENT)
	var at := _camera.unproject_position(d.at + Vector3(0, 2.5, 0)) / _viewport_scale()
	var want := at + Vector2(40, -_card.size.y * 0.5)
	want.x = clampf(want.x, 20, size.x - _card.size.x - 20)
	want.y = clampf(want.y, 130, size.y - _card.size.y - 20)
	_card.position = _card.position.lerp(want, minf(1.0, delta * 10.0)) if _card.modulate.a > 0.05 else want


## A diamond and the name above every place.
func _draw_pins() -> void:
	var s := _viewport_scale()
	for d: Dictionary in DESTINATIONS:
		var p := _camera.unproject_position((d.at as Vector3) + Vector3(0, 3.2 if d.id == "realm_1" else 2.2, 0)) / s
		var on: bool = d.id == _hover
		var r := 9.0 if on else 7.0
		var pts := PackedVector2Array([p + Vector2(0, -r), p + Vector2(r, 0), p + Vector2(0, r), p + Vector2(-r, 0)])
		_pins.draw_colored_polygon(pts, UIStyle.ACCENT if on else (Color(1, 1, 1, 0.9) if d.id != current else UIStyle.TEXT_DIM))
		var font := UIStyle.heading_font()
		var label := str(d.name).to_upper() + ("  (HERE)" if d.id == current else "")
		var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
		_pins.draw_string_outline(font, p + Vector2(-w * 0.5, -16), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, 6, Color(0.02, 0.04, 0.05, 0.85))
		_pins.draw_string(font, p + Vector2(-w * 0.5, -16), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, UIStyle.ACCENT if on else Color.WHITE)


# --- The miniature ---------------------------------------------------------------------

func _build_scene() -> void:
	var root := Node3D.new()
	_viewport.add_child(root)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("2c6c9c")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("cfe4ff")
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_bloom = 0.08
	env.fog_enabled = true
	env.fog_light_color = Color("a8d0f0")
	env.fog_density = 0.006
	env.fog_sky_affect = 0.0
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	root.add_child(world_env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -35, 0)
	sun.light_color = Color("fff0d8")
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 90.0
	root.add_child(sun)
	_camera.fov = 38.0
	_camera.far = 400.0
	root.add_child(_camera)
	_camera.position = Vector3(1.5, 27, 30.5)
	root.add_child(_sea())
	for d: Dictionary in DESTINATIONS:
		var region := Node3D.new()
		region.position = Vector3(0, 0, 0)
		root.add_child(region)
		var body := Node3D.new()
		body.position = d.at
		region.add_child(body)
		match str(d.id):
			"realm_1": _surface(body)
			"hall": _tavern(body)
			"fellowship_valley": _valley(body)
		_regions[d.id] = region
	for i in 9:
		root.add_child(_cloud(i))
	root.add_child(_motes())


static func _shader(code: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = code
	return m


## Instance highlight (0..1) brightens a place under the mouse.
const _HIGHLIGHT := "instance uniform float highlight = 0.0;\n"


func _sea() -> MeshInstance3D:
	var plane := PlaneMesh.new()
	plane.size = Vector2(260, 260)
	plane.subdivide_width = 120
	plane.subdivide_depth = 120
	var m := MeshInstance3D.new()
	m.mesh = plane
	m.position.y = SEA_Y
	m.material_override = _shader("""shader_type spatial;
render_mode specular_schlick_ggx;
void vertex(){ VERTEX.y += sin(VERTEX.x * 0.35 + TIME * 0.9) * 0.05 + cos(VERTEX.z * 0.3 + TIME * 0.7) * 0.05; }
void fragment(){
	vec3 w = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float n = sin(w.x * 1.7 + TIME * 0.6) * sin(w.z * 1.3 - TIME * 0.5);
	ALBEDO = mix(vec3(0.10, 0.36, 0.56), vec3(0.18, 0.50, 0.70), 0.5 + 0.25 * n);
	ROUGHNESS = 0.12; METALLIC = 0.0; SPECULAR = 0.7;
	ALPHA = 1.0;
}""")
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m


## The Surface: its baked preview colours over its relief.
func _surface(body: Node3D) -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(SURFACE_SIZE, SURFACE_SIZE)
	plane.subdivide_width = 220
	plane.subdivide_depth = 220
	var m := MeshInstance3D.new()
	m.mesh = plane
	var mat := _shader("shader_type spatial;\n" + _HIGHLIGHT + """
uniform sampler2D color_map : source_color, filter_linear;
uniform sampler2D height_map : filter_linear;
varying float h;
void vertex(){
	vec4 c = texture(color_map, UV);
	float sea = step(0.1, distance(c.rgb, vec3(0.157, 0.353, 0.55)));
	h = sqrt(texture(height_map, UV).r);
	VERTEX.y = mix(-0.6, 0.35 + h * 3.6, sea);
	vec2 e = vec2(1.0 / 220.0, 0.0);
	float hx = sqrt(texture(height_map, UV + e.xy).r) - sqrt(texture(height_map, UV - e.xy).r);
	float hz = sqrt(texture(height_map, UV + e.yx).r) - sqrt(texture(height_map, UV - e.yx).r);
	NORMAL = normalize(vec3(-hx * 3.6 * 220.0 / 18.0 * 0.5, 1.0, -hz * 3.6 * 220.0 / 18.0 * 0.5));
}
void fragment(){
	vec3 c = texture(color_map, UV).rgb;
	ALBEDO = c * (1.0 + highlight * 0.25) + vec3(0.06, 0.08, 0.02) * highlight;
	ROUGHNESS = 0.85;
}""")
	mat.set_shader_parameter("color_map", load("res://assets/ui/travel_map/surface_color.png"))
	mat.set_shader_parameter("height_map", load("res://assets/ui/travel_map/surface_height.png"))
	m.material_override = mat
	body.add_child(m)
	# The Mother Tree on its mount, glowing faintly.
	var tree := _blob(Color("b48ae0"), 0.75, 0.55)
	tree.position = Vector3(0.0, 3.95, 0.0)
	body.add_child(tree)
	var trunk := _box(Vector3(0.18, 0.7, 0.18), Color("6a4a32"))
	trunk.position = Vector3(0.0, 3.6, 0.0)
	body.add_child(trunk)


## The Tavern's island: a round green isle with a beach and its little town,
## laid out like the real one (house positions from tavern.tscn, 1 m = 0.03).
func _tavern(body: Node3D) -> void:
	body.add_child(_island(4.2, 0.55, Color("6fae4c"), Color("e8d8a8"), 11))
	var s := 0.03
	var houses := [Vector2(-39.8, -35.7), Vector2(-49.1, -42.2), Vector2(-50.5, -57), Vector2(-38, -62.9), Vector2(-45.8, -20.1),
		Vector2(-59.5, -29.9), Vector2(49.6, -21.4), Vector2(40.2, -35.5), Vector2(53.8, -47.6), Vector2(39.6, -62.4),
		Vector2(-48.9, 17.6), Vector2(-62.9, 50.8), Vector2(-55.3, 66.4), Vector2(-40.9, 32.4), Vector2(-47.7, 44.4),
		Vector2(45.2, 38), Vector2(47.1, 52.7), Vector2(48.8, 17.7), Vector2(59.1, 28.4), Vector2(65.7, 51.2),
		Vector2(30, 36.2), Vector2(31.2, 49.2), Vector2(-31.1, -50.3), Vector2(31.1, -51.8), Vector2(-30.8, 41)]
	var roofs := [Color("c4573c"), Color("3f7f86"), Color("8a4a7c"), Color("d08a3c"), Color("4f6fb0")]
	for i in houses.size():
		var at: Vector2 = houses[i] * s
		_house(body, Vector3(at.x, 0.55, at.y), 0.28, roofs[i % roofs.size()], float(i) * 0.7)
	_house(body, Vector3(0, 0.55, -50 * s), 0.62, Color("b8503c"), 0.0)  # the Grand Tavern
	_house(body, Vector3(0, 0.55, 84 * s), 0.5, Color("e0dccc"), PI * 0.5)  # the chapel
	var fountain := _blob(Color("8fe0ff"), 0.14, 0.1, true)
	fountain.position = Vector3(0, 0.62, 0)
	body.add_child(fountain)
	var gate := _box(Vector3(0.5, 0.45, 0.12), Color("8a7cff"), true)
	gate.position = Vector3(0, 0.78, -100 * s)
	body.add_child(gate)


## Fellowship Valley: a green floor ringed by snowy mountains, with ten plots.
func _valley(body: Node3D) -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(9.5, 9.5)
	plane.subdivide_width = 90
	plane.subdivide_depth = 90
	var m := MeshInstance3D.new()
	m.mesh = plane
	m.material_override = _shader("shader_type spatial;\n" + _HIGHLIGHT + """
varying float h;
varying float r;
float hash(vec2 p){ return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p){ vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y); }
void vertex(){
	r = length(VERTEX.xz) / 4.75;
	float ring = smoothstep(0.52, 0.86, r) * (1.0 - smoothstep(0.96, 1.0, r));
	float n = noise(VERTEX.xz * 1.6) * 0.6 + noise(VERTEX.xz * 3.7) * 0.4;
	h = ring * (1.6 + n * 1.6) + 0.5;
	VERTEX.y = mix(h, -0.6, smoothstep(0.97, 1.0, r));
}
void fragment(){
	vec3 grass = vec3(0.42, 0.70, 0.30);
	vec3 rock = vec3(0.50, 0.48, 0.52);
	vec3 snow = vec3(0.95, 0.96, 1.0);
	vec3 c = mix(grass, rock, smoothstep(1.1, 1.8, h));
	c = mix(c, snow, smoothstep(2.6, 3.0, h));
	ALBEDO = c * (1.0 + highlight * 0.25) + vec3(0.05, 0.07, 0.02) * highlight;
	ROUGHNESS = 0.9;
}""")
	body.add_child(m)
	var roofs := [Color("468c88"), Color("b8603e"), Color("7a4a82"), Color("6f8a3c"), Color("e2b44a")]
	for i in 10:
		var a := TAU * float(i) / 10.0 + 0.3
		var at := Vector3(cos(a) * 1.75, 0.5, sin(a) * 1.75)
		_house(body, at, 0.26, roofs[i % roofs.size()], -a)
	# A pond in the middle with a glint.
	var pond := _blob(Color("6cc8f0"), 0.5, 0.04, true)
	pond.position = Vector3(0.2, 0.52, -0.1)
	body.add_child(pond)


func _island(radius: float, height: float, grass: Color, sand: Color, seed_value: int) -> MeshInstance3D:
	var plane := PlaneMesh.new()
	plane.size = Vector2(radius * 2.4, radius * 2.4)
	plane.subdivide_width = 70
	plane.subdivide_depth = 70
	var m := MeshInstance3D.new()
	m.mesh = plane
	var mat := _shader("shader_type spatial;\n" + _HIGHLIGHT + """
uniform vec3 grass : source_color;
uniform vec3 sand : source_color;
uniform float radius;
uniform float height;
uniform float seed;
varying float r;
float hash(vec2 p){ return fract(sin(dot(p + seed, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p){ vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y); }
void vertex(){
	float n = noise(VERTEX.xz * 1.3) * 0.25;
	r = length(VERTEX.xz) / radius + n - 0.12;
	VERTEX.y = mix(height, -0.6, smoothstep(0.82, 1.05, r));
}
void fragment(){
	vec3 c = mix(grass, sand, smoothstep(0.78, 0.86, r));
	ALBEDO = c * (1.0 + highlight * 0.25) + vec3(0.05, 0.07, 0.02) * highlight;
	ROUGHNESS = 0.9;
}""")
	mat.set_shader_parameter("grass", grass)
	mat.set_shader_parameter("sand", sand)
	mat.set_shader_parameter("radius", radius)
	mat.set_shader_parameter("height", height)
	mat.set_shader_parameter("seed", float(seed_value))
	m.material_override = mat
	return m


func _house(body: Node3D, at: Vector3, size: float, roof: Color, yaw: float) -> void:
	var house := Node3D.new()
	house.position = at
	house.rotation.y = yaw
	body.add_child(house)
	var walls := _box(Vector3(size, size * 0.8, size * 0.8), Color("f0e2c8"))
	walls.position.y = size * 0.4
	house.add_child(walls)
	var prism := PrismMesh.new()
	prism.size = Vector3(size * 1.15, size * 0.6, size * 0.92)
	var top := MeshInstance3D.new()
	top.mesh = prism
	top.material_override = _flat(roof)
	top.position.y = size * 0.8 + size * 0.3
	house.add_child(top)
	var window := _box(Vector3(size * 0.22, size * 0.2, 0.01), Color("ffd890"), true)
	window.position = Vector3(0, size * 0.45, size * 0.41)
	house.add_child(window)


func _box(size: Vector3, color: Color, glow := false) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = size
	var m := MeshInstance3D.new()
	m.mesh = box
	m.material_override = _flat(color, glow)
	return m


func _blob(color: Color, radius: float, height: float, glow := false) -> MeshInstance3D:
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = height * 2.0
	sphere.radial_segments = 16
	sphere.rings = 8
	var m := MeshInstance3D.new()
	m.mesh = sphere
	m.material_override = _flat(color, glow)
	return m


func _flat(color: Color, glow := false) -> ShaderMaterial:
	var mat := _shader("shader_type spatial;\n" + _HIGHLIGHT + """
uniform vec3 tint : source_color;
uniform float glow = 0.0;
void fragment(){ ALBEDO = tint * (1.0 + highlight * 0.25); EMISSION = tint * glow; ROUGHNESS = 0.8; }""")
	mat.set_shader_parameter("tint", color)
	mat.set_shader_parameter("glow", 1.6 if glow else 0.0)
	return mat


func _cloud(i: int) -> Node3D:
	var cloud := Node3D.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 991 + i * 17
	cloud.position = Vector3(rng.randf_range(-30, 30), rng.randf_range(6.5, 9.5), rng.randf_range(-24, 18))
	for k in 5:
		var puff := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = rng.randf_range(0.9, 1.7)
		s.height = s.radius * 1.2
		s.radial_segments = 12
		s.rings = 6
		puff.mesh = s
		puff.position = Vector3(k * 1.1 - 2.2, rng.randf_range(-0.2, 0.3), rng.randf_range(-0.6, 0.6))
		puff.material_override = _shader("""shader_type spatial;
render_mode unshaded, depth_draw_never, cull_back;
void fragment(){ float rim = clamp(dot(NORMAL, VIEW), 0.0, 1.0); ALBEDO = vec3(1.0); ALPHA = 0.55 * smoothstep(0.0, 0.7, rim); }""")
		puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		cloud.add_child(puff)
	var drift := cloud.create_tween().set_loops()
	var dx := rng.randf_range(4.0, 7.0)
	drift.tween_property(cloud, "position:x", cloud.position.x + dx, rng.randf_range(16.0, 24.0)).set_trans(Tween.TRANS_SINE)
	drift.tween_property(cloud, "position:x", cloud.position.x, rng.randf_range(16.0, 24.0)).set_trans(Tween.TRANS_SINE)
	return cloud


func _motes() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 90
	p.lifetime = 6.0
	p.visibility_aabb = AABB(Vector3(-40, -5, -40), Vector3(80, 20, 80))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(26, 1, 18)
	pm.gravity = Vector3(0, 0.25, 0)
	pm.initial_velocity_min = 0.0
	pm.initial_velocity_max = 0.15
	pm.scale_min = 0.5
	pm.scale_max = 1.2
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.09, 0.09)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.85, 1.0, 0.6, 0.8)
	mat.emission_enabled = true
	mat.emission = Color(0.75, 1.0, 0.4)
	mat.emission_energy_multiplier = 2.0
	quad.material = mat
	p.draw_pass_1 = quad
	p.position = Vector3(1.5, 2.0, 0.5)
	return p
