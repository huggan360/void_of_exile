class_name HeroCape
extends MeshInstance3D
## A cloth cape: a small Verlet grid (COLS x ROWS points) hung from pins that
## ride on the rig, pulled by gravity, wind gusts and the air the wearer walks
## through. Kept behind the back and above the ground; its points never rise
## over the pins and stay within REACH of where they hang, so it moves like
## cloth without flapping wildly. The points go to the shader as one array;
## the mesh is never rebuilt. Runs in the character's own space: `velocity`
## is how fast the wearer moves (the preview walks in place and passes it).
const UNIT := 1.8 / 16.0
const COLS := 12
const ROWS := 8
const STEP := 1.0 / 60.0
const ITERATIONS := 4
const DAMPING := 0.985
const AIR := 2.2          # how strongly the air drags the cloth along with it
const REACH := 0.5        # of the cape's length: farthest a point strays from where it hangs

var velocity := Vector3.ZERO
var wind := Vector3(0.08, 0.0, 0.25)
var collision_boxes: Array = []   # [Node3D, AABB in its space]
var _colliders: Array = []  # [AABB, can rest on top]
var rig: Node3D
var _pins: Array[Vector3] = []   # rig space
var _shape: Array[Vector3] = []  # rig space: the cut, before it drapes
const SHOULDERS := Vector2(5.3, 2.4) * (1.8 / 16.0)  # half width (arms) and half depth of the shoulders (m)
var _rest: Array[Vector3] = []   # character space, hanging still
var _rig_rest := Vector3.ZERO     # the rig's position when _rest was taken
var _p := PackedVector3Array()
var _prev := PackedVector3Array()
var _links: Array[Vector3i] = []  # a, b, rest length * 1000
var _length := 1.0
var _time := 0.0
var _left := 0.0
var _material := ShaderMaterial.new()


## `image`: the cape's pixels. `pins`: rig-space points (metres) the top row
## hangs from, left to right. `colliders`: [node, local AABB] pairs the cloth
## lies against. `drape`: "around" (a curve round the base of the neck lays it
## over the shoulders and arms) or "back" (pinned along the backs of the
## shoulders, every column runs straight back and falls down the back).
func setup(p_rig: Node3D, image: Image, pins: PackedVector3Array, p_colliders: Array, drape := "around") -> void:
	rig = p_rig
	collision_boxes = p_colliders
	var size := image.get_size()
	var lowest := INF
	for pin in pins: lowest = minf(lowest, (rig.transform * pin).y)  # above the ground, as the rig stands
	_length = minf(size.y * UNIT, lowest - 0.16)
	var plane := PlaneMesh.new()
	plane.size = Vector2(1, 1)
	plane.subdivide_width = int(size.x) - 1
	plane.subdivide_depth = int(size.y) - 1
	mesh = plane
	custom_aabb = AABB(Vector3(-2, -1, -2), Vector3(4, 4, 4))
	_material.shader = preload("res://shaders/hero_cape.gdshader")
	set_image(image)
	_material.set_shader_parameter("cols", COLS)
	_material.set_shader_parameter("rows", ROWS)
	_material.set_shader_parameter("pixels", size)
	material_override = _material
	# The top row spread evenly along the pin curve (by length, not by point).
	var lengths: Array[float] = [0.0]
	for k in range(1, pins.size()): lengths.append(lengths[k - 1] + pins[k].distance_to(pins[k - 1]))
	for c in COLS:
		var at := lengths[-1] * float(c) / (COLS - 1)
		var k := 1
		while k < pins.size() - 1 and lengths[k] < at: k += 1
		var span := maxf(0.0001, lengths[k] - lengths[k - 1])
		_pins.append(pins[k - 1].lerp(pins[k], clampf((at - lengths[k - 1]) / span, 0.0, 1.0)))
	# Its cut: each column runs from its pin straight out across the top of
	# the shoulders (away from the neck) to where it leaves them (the arm's
	# outer side, or the back), then falls. Nothing is cut wider than the body.
	var centre := Vector3.ZERO
	for pin in _pins: centre += pin
	centre /= _pins.size()
	for c in COLS:
		var pin := _pins[c]
		var out := pin - centre
		out.y = 0.0
		# In front of the neck it runs sideways over the shoulder, not out over
		# the chest: a mantle clasped at the throat falls at the sides and back.
		if pin.z < centre.z - 0.5 * UNIT: out = Vector3(signf(pin.x) if absf(pin.x) > 0.01 else 1.0, 0, 0)
		out = out.normalized() if out.length() > 0.001 else Vector3.BACK
		if drape == "back": out = Vector3.BACK
		var edge := pin
		# The two ends beside the clasp only reach the shoulder joint and hang
		# as the front edges; the rest run out over the arms or down the back.
		var reach_x := 3.4 * UNIT if pin.z < centre.z - 2.0 * UNIT else SHOULDERS.x
		while absf(edge.x) < reach_x and edge.z > -SHOULDERS.y and edge.z < SHOULDERS.y:
			edge += out * 0.25 * UNIT
		edge.y -= 0.25 * UNIT
		var across := pin.distance_to(edge)
		for r in ROWS:
			var along := _length * float(r) / (ROWS - 1)
			_shape.append(pin.lerp(edge, along / across) if along < across else edge + Vector3.DOWN * (along - across))
	var by_rows: Array[Vector3] = []  # the loop above went column by column
	for r in ROWS:
		for c in COLS: by_rows.append(_shape[c * ROWS + r])
	_shape = by_rows
	for i in _shape.size():
		_p.append(rig.transform * _shape[i])
		_prev.append(_p[i])
	for r in ROWS:  # rest lengths from the cut, before the body pushes it about
		for c in COLS:
			var i := r * COLS + c
			if c + 1 < COLS: _link(i, i + 1)
			if r + 1 < ROWS: _link(i, i + COLS)
			if c + 1 < COLS and r + 1 < ROWS: _link(i, i + COLS + 1); _link(i + 1, i + COLS)
			# Bending: links over two points keep it from creasing like paper.
			if c + 2 < COLS: _link(i, i + 2)
			if r + 2 < ROWS: _link(i, i + COLS * 2)
	_update_colliders()
	_rig_rest = rig.position
	for i in _p.size():
		_p[i] = _settle(_p[i])
		_prev[i] = _p[i]
		_rest.append(_p[i])
	_send()


func _hanging_point(row: int, column: int) -> Vector3:
	return rig.transform * _shape[row * COLS + column]


## Push a resting point out of the body a few times (boxes can overlap).
func _settle(p: Vector3) -> Vector3:
	for k in 3: p = _collision_free(p)
	return p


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
		_p[c] = rig.transform * _pins[c]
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


## The cape stays outside the body, above the ground, hangs downward column
## by column (a lower row never folds up over the one above) and stays within
## REACH of where it hangs.
func _keep(i: int, p: Vector3, top: float) -> Vector3:
	# It may lie level (across a shoulder) but never fold up over the row above.
	var above := _p[i - COLS].y
	p.y = clampf(p.y, 0.03, minf(top + 0.01, above + 0.006))
	var home := _rest[i] + (rig.position - _rig_rest)
	var off := p - home
	var reach := REACH * _length * float(i / COLS) / (ROWS - 1)
	if off.length() > reach and reach > 0.0: p = home + off.normalized() * reach
	return _collision_free(p)


## The cloth's pixels (an armour recolours them, see HeroModel.set_equipment).
## Mipmapped: the shader decides what is cut out from the averaged alpha, so
## the hem's fringe pixels fade out instead of breaking into slivers where
## the cloth is seen squashed or edge-on (the colour stays sharp).
func set_image(image: Image) -> void:
	if not image.has_mipmaps():
		image = image.duplicate()
		image.generate_mipmaps()
	var texture := ImageTexture.create_from_image(image)
	_material.set_shader_parameter("cape", texture)
	_shown().set_shader_parameter("cape", texture)


## The armour's glow on the cloth (its body_glow).
func set_glow(amount: float) -> void:
	_material.set_shader_parameter("glow", amount)
	_shown().set_shader_parameter("glow", amount)


func _send() -> void:
	_shown().set_shader_parameter("points", _p)


## The material drawn: ours, or a copy put in its place (CharacterAvatar's
## portrait copies every material).
func _shown() -> ShaderMaterial:
	var shown := material_override as ShaderMaterial
	return shown if shown else _material


func reset() -> void:
	_time = 0.0
	_left = 0.0
	_update_colliders()
	_rig_rest = rig.position
	for r in ROWS:
		for c in COLS:
			var i := r * COLS + c
			_p[i] = _settle(_hanging_point(r, c))
			_rest[i] = _p[i]
			_prev[i] = _p[i]
	_send()


## The body's boxes in the character's space this tick (they follow the
## arms, hips and lean).
func _update_colliders() -> void:
	_colliders.clear()
	var owner_space := (get_parent() as Node3D).global_transform.affine_inverse()
	for entry: Array in collision_boxes:
		var node := entry[0] as Node3D
		_colliders.append([(owner_space * node.global_transform) * (entry[1] as AABB).grow(0.012), entry.size() > 2 and entry[2]])


## Out of every box, along whichever side is nearest: left, right, front,
## back, or up onto its top for the boxes the cloth can lie on (shoulders).
func _collision_free(p: Vector3) -> Vector3:
	for entry: Array in _colliders:
		var bounds: AABB = entry[0]
		if not bounds.has_point(p): continue
		var end := bounds.end
		var exits := [p.x - bounds.position.x, end.x - p.x, p.z - bounds.position.z, end.z - p.z, end.y - p.y if entry[1] else INF]
		var best := 0
		for k in range(1, 5):
			if exits[k] < exits[best]: best = k
		match best:
			0: p.x = bounds.position.x - 0.004
			1: p.x = end.x + 0.004
			2: p.z = bounds.position.z - 0.004
			3: p.z = end.z + 0.004
			4: p.y = end.y + 0.004
	return p
