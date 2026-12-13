class_name GearMotion
extends Node3D
## Makes the magic on a character's gear move with them instead of hanging in
## the air behind them. Added to a gear effect's root (GearFX); every frame it
## measures how fast that spot is really moving (hand swing included) and:
##   flames (FireFX sheets) lean back against the movement,
##   particles live in the world but are born with most of the wearer's
##   momentum and a little drag, so they keep up for a moment and then fall
##   behind in a short curved wake instead of a long straight streak, and the
##   air pushes them back a little more the faster the wearer goes,
##   embers kick up more while running and settle back standing still.
## Standing still everything rises straight up as before.

## Flame lean per metre a second (tangent), and its limit.
const LEAN := 0.13
const LEAN_MAX := 1.1
## Share of the wearer's velocity a new particle starts with.
const INHERIT := 0.8
## Drag on particles, and how hard the oncoming air pushes them back (per m/s).
const DRAG := 2.4
const PUSH := 0.25
## Running emits up to BOOST times what standing still does (at RUN m/s).
const BOOST := 1.5
const RUN := 6.0

var velocity := Vector3.ZERO
var _last := Vector3.INF
var _sheets: Array[ShaderMaterial] = []
var _systems: Array[Dictionary] = []
var _applied := Vector3.INF


## Hooks everything under `root` (call after the effect is built).
static func attach(root: Node3D) -> GearMotion:
	var motion := GearMotion.new()
	motion.name = "GearMotion"
	root.add_child(motion)
	for fx in root.find_children("*", "FireFX", true, false):
		motion._sheets.append_array((fx as FireFX)._sheets)
	for node in root.find_children("*", "GPUParticles3D", true, false):
		var p := node as GPUParticles3D
		var pm := p.process_material as ParticleProcessMaterial
		if pm == null or p.one_shot: continue
		pm = pm.duplicate() as ParticleProcessMaterial
		p.process_material = pm
		p.local_coords = false
		pm.inherit_velocity_ratio = INHERIT
		pm.damping_min = maxf(pm.damping_min, DRAG * 0.7)
		pm.damping_max = maxf(pm.damping_max, DRAG * 1.3)
		p.amount = ceili(p.amount * BOOST)
		motion._systems.append({p = p, pm = pm, gravity = pm.gravity, ratio = p.amount_ratio})
	return motion


func _process(delta: float) -> void:
	if delta <= 0.0: return
	var here := global_position
	if _last.is_finite():
		var moved := (here - _last) / delta
		if moved.length() > 40.0: moved = Vector3.ZERO  # a teleport, not a step
		moved.y *= 0.4
		velocity = velocity.lerp(moved, 1.0 - exp(-delta * 9.0))
	_last = here
	if _applied.is_finite() and _applied.distance_to(velocity) < 0.05: return
	_applied = velocity
	var speed := velocity.length()
	var lean := -velocity * LEAN
	if lean.length() > LEAN_MAX: lean = lean.normalized() * LEAN_MAX
	var axis := (Vector3.UP + lean).normalized()
	for m in _sheets: m.set_shader_parameter("axis", axis)
	var run := clampf(speed / RUN, 0.0, 1.0)
	for s in _systems:
		if not is_instance_valid(s.p): continue
		(s.pm as ParticleProcessMaterial).gravity = (s.gravity as Vector3) - velocity * PUSH
		(s.p as GPUParticles3D).amount_ratio = float(s.ratio) * lerpf(1.0 / BOOST, 1.0, run)
