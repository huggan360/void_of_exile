extends MeshInstance3D
## A cloth cape: a small Verlet grid (COLS x ROWS points) hung from pins that
## ride on the rig, pulled by gravity, wind gusts and the air the wearer walks
## through. Kept behind the back and above the ground; its points never rise
## over the pins and stay within REACH of where they hang, so it moves like
## cloth without flapping wildly. The points go to the shader as one array;
## the mesh is never rebuilt. Runs in the character's own space: `velocity`
## is how fast the wearer moves (the preview walks in place and passes it).
const UNIT := 1.8 / 16.0
const COLS := 6
const ROWS := 7
const STEP := 1.0 / 60.0
const ITERATIONS := 4
const DAMPING := 0.985
const AIR := 2.2          # how strongly the air drags the cloth along with it
const REACH := 0.5        # of the cape's length: farthest a point strays from where it hangs

var velocity := Vector3.ZERO
var wind := Vector3(0.08, 0.0, 0.25)
var collision_nodes: Array = []
var _colliders: Array[AABB] = []
var rig: Node3D
var _pins: Array[Vector3] = []   # rig space
var _rest: Array[Vector3] = []   # character space, hanging still
var _p := PackedVector3Array()
var _prev := PackedVector3Array()
var _links: Array[Vector3i] = []  # a, b, rest length * 1000
var _length := 1.0
var _time := 0.0
var _left := 0.0
var _material := ShaderMaterial.new()


## `image`: the cape's pixels. `top`: rig-space points the top row is pinned
## along (from the left end to the right end).
func setup(p_rig: Node3D, image: Texture2D, top_from: Vector3, top_to: Vector3) -> void:
	rig = p_rig
	var size := image.get_size()
	# Long textures include empty hem rows. Fit the hanging sheet above the
	# floor instead of compressing its lower rows into folds on the ground.
	_length = minf(size.y * UNIT, minf(top_from.y, top_to.y) - 0.16)
	var plane := PlaneMesh.new()
	plane.size = Vector2(1, 1)
	plane.subdivide_width = int(size.x) - 1
	plane.subdivide_depth = int(size.y) - 1
	mesh = plane
	custom_aabb = AABB(Vector3(-2, -1, -2), Vector3(4, 4, 4))
	_material.shader = preload("res://tools/character_preview/cape_cloth.gdshader")
	_material.set_shader_parameter("cape", image)
	_material.set_shader_parameter("cols", COLS)
	_material.set_shader_parameter("rows", ROWS)
	_material.set_shader_parameter("pixels", size)
	material_override = _material
	_update_colliders()
	# Hang as one clean sheet behind the hood, rather than threading the
	# upper rows through the neck and folding them back out of the model.
	var back := maxf(top_from.z, top_to.z)
	for bounds: AABB in _colliders: back = maxf(back, bounds.end.z + 0.015)
	top_from.z = back
	top_to.z = back
	for c in COLS:
		_pins.append(top_from.lerp(top_to, float(c) / (COLS - 1)))
	for r in ROWS:
		for c in COLS:
			var p := _collision_free(_hanging_point(r, c))
			_rest.append(p)
			_p.append(p)
			_prev.append(p)
	for r in ROWS:
		for c in COLS:
			var i := r * COLS + c
			if c + 1 < COLS: _link(i, i + 1)
			if r + 1 < ROWS: _link(i, i + COLS)
			if c + 1 < COLS and r + 1 < ROWS: _link(i, i + COLS + 1); _link(i + 1, i + COLS)
	_send()


func _hanging_point(row: int, column: int) -> Vector3:
	var t := float(row) / (ROWS - 1)
	var pin := _pins[column]
	# Wrap smoothly from the shoulder to the back over the upper rows.
	var back := maxf(pin.z, 2.5 * UNIT)
	var p := pin + Vector3.DOWN * _length * t
	p.z = lerpf(pin.z, back, smoothstep(0.0, 0.45, t))
	return rig.transform * p


func _link(a: int, b: int) -> void:
	_links.append(Vector3i(a, b, int(_p[a].distance_to(_p[b]) * 1000.0)))


func step(delta: float) -> void:
	_left += minf(delta, 0.1)
	while _left >= STEP:
		_left -= STEP
		_tick()
	_send()


func _tick() -> void:
	_time += STEP
	_update_colliders()
	var gust := 0.6 + 0.4 * sin(_time * 1.3) * sin(_time * 0.37 + 1.0)
	var air := wind * gust - velocity  # the air flowing past the wearer
	for c in COLS:  # pins ride the rig (its bob, lean and sway)
		_p[c] = _collision_free(rig.transform * _pins[c])
		_prev[c] = _p[c]
	var top := _p[0].y
	for i in range(COLS, _p.size()):
		var v := (_p[i] - _prev[i]) / STEP
		var flutter := Vector3(sin(_time * 4.1 + i * 0.7), 0.0, cos(_time * 3.3 + i * 1.3)) * 0.07 * gust
		var force := Vector3.DOWN * 9.8 + (air + flutter - v) * AIR
		_prev[i] = _p[i]
		_p[i] += v * STEP * DAMPING + force * STEP * STEP
	for k in ITERATIONS:
		for link in _links:
			var a := _p[link.x]
			var b := _p[link.y]
			var d := b - a
			var length := d.length()
			if length < 0.0001: continue
			var fix := d * (1.0 - link.z / 1000.0 / length) * 0.5
			if link.x >= COLS: _p[link.x] = a + fix
			if link.y >= COLS: _p[link.y] = b - fix
		for i in range(COLS, _p.size()):
			_p[i] = _keep(i, _p[i], top)


## The cape stays behind the back and the legs, above the ground, below its
## pins, and within REACH of where it hangs.
func _keep(i: int, p: Vector3, top: float) -> Vector3:
	var row := float(i / COLS) / (ROWS - 1)
	var pin := _pins[i % COLS]
	var clearance := lerpf(pin.z, maxf(pin.z, 2.3 * UNIT), smoothstep(0.0, 0.45, row))
	var back := rig.transform * Vector3(pin.x, pin.y - _length * row, clearance)
	if absf(p.x) < 4.6 * UNIT and p.y < top and p.z < back.z: p.z = back.z
	# Each column hangs downward in order; a lower row cannot fold upward
	# across the preceding one during a gust or a pose transition.
	var above := _p[i - COLS].y
	p.y = clampf(p.y, 0.03, minf(top - 0.02, above - _length / (ROWS - 1) * 0.55))
	var home := _rest[i] + (rig.position - Vector3.ZERO)
	var off := p - home
	var reach := REACH * _length * float(i / COLS) / (ROWS - 1)
	if off.length() > reach and reach > 0.0: p = home + off.normalized() * reach
	return _collision_free(p)


func _send() -> void:
	_material.set_shader_parameter("points", _p)


func reset() -> void:
	_time = 0.0
	_left = 0.0
	_update_colliders()
	for r in ROWS:
		for c in COLS:
			var i := r * COLS + c
			_p[i] = _collision_free(_hanging_point(r, c))
			_rest[i] = _p[i]
			_prev[i] = _p[i]
	_send()


## Keep the drape outside the actual hood and body, including a quiver.
## Cache two bounds per tick, then use them for all cloth constraints.
func _update_colliders() -> void:
	_colliders.clear()
	for pivot: Node3D in collision_nodes:
		var art := pivot.get_child(0) as Node3D
		for child in art.get_children():
			var geometry := child as MeshInstance3D
			var relative := rig.transform * pivot.transform * art.transform
			_colliders.append((relative * geometry.mesh.get_aabb()).grow(0.018))


func _collision_free(p: Vector3) -> Vector3:
	for bounds: AABB in _colliders:
		if bounds.has_point(p): p.z = bounds.end.z + 0.008
	return p
