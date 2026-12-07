@tool
class_name SpellFX
extends RefCounted
## The look of spell magic: soft motes instead of voxels, kept calm. Each
## spell has a style (see style()): a main color, a smaller share of accent
## motes, a sprite and how dense it is. Some spells are black magic: their
## main motes darken the world instead of glowing (Spell of the Blue is mostly
## darkness with a few blue sparks). Divine spells are denser and spin faster.
##
## The shield aura is two rings of motes around the bubble (aura_rings()),
## tilted against each other; MagicShield spins them in opposite directions
## and slowly turns their tilt the other way. Letting go of the shield flings
## the motes outward (gather() / release()). The one-shot effects (hit(),
## cast(), ring_burst()) clean themselves up.

const MOTE_SHADER := preload("res://shaders/spell_mote.gdshader")
const DARK_SHADER := preload("res://shaders/spell_mote_dark.gdshader")
## Mote sprites (see spell_mote.gdshaderinc).
const DOT := 0
const STAR := 1
const FLAKE := 2
const LEAF := 3
const BUBBLE := 4
const SHARD := 5
const INK := Color(0.96, 0.95, 0.91)  # the UI's white ivy
const VOID := Color(0.01, 0.012, 0.025, 0.95)
## How the two aura rings move: tilt (radians), spin and drift of the tilt
## (radians per second, opposite for the second ring).
const RING_TILT := 0.45
const RING_SPIN := 2.2
const RING_DRIFT := 0.5

static var _quads := {}  # "shape/energy/dark" -> QuadMesh


## Which shield a spell raises (MagicShield), each its own shader: "energy"
## (iridescent soap bubble), "plasma", "hex" (glass armour, tech spells),
## "storm", "crystal", "holy", "void", "tide", "nature", "venom", "inferno",
## "spectral" or "metal". Rings it fires follow the energy/hex/plasma family.
const SHIELDS := {
	D_spell_oftheblue = ["void", 0.0], D_spell_ofeclipse = ["void", 1.0], D_spell_ofthevoid = ["void", 0.4],
	D_spell_ofthedivine = ["energy", 0.9], D_spell_oftheunmade = ["spectral", 0.6],
	D_spell_offrost = ["crystal", 0.0], D_spell_ofthebarrow = ["crystal", 0.2], D_spell_ofprism = ["crystal", 1.0],
	D_spell_ofjade = ["crystal", 0.5],
	D_spell_ofstorm = ["storm", 0.3], D_spell_ofthestormeye = ["storm", 0.8], G7_spell = ["storm", 0.5],
	L_spell_stormfilament = ["storm", 1.0], L_spell_sanctuary = ["holy", 0.3], L_spell_wyrmcall = ["crystal", 0.1],
	D_spell_ofiron = ["hex", 0.0], G6_spell = ["hex", 0.5],
	D_spell_ofblood = ["plasma", 0.0], D_spell_ofmadness = ["plasma", 1.0],
	D_spell_ofdragonfire = ["inferno", 0.0], D_spell_ofsatan = ["inferno", 1.0],
	D_spell_ofsaltmourn = ["tide", 0.0],
	D_spell_offallenwood = ["nature", 0.0], D_spell_ofmycelium = ["nature", 0.5], D_spell_ofcindrella = ["plasma", 0.6],
	D_spell_ofvenom = ["venom", 0.0],
	D_spell_ofspirit = ["spectral", 0.0], D_spell_ofrequiem = ["spectral", 0.5], D_spell_oftheafterlife = ["spectral", 1.0],
	D_spell_ofgoldslinger = ["metal", 0.0], D_spell_ofsilver = ["storm", 1.0],
}


## Shields from Binbun's Battle FX (BinbunFX), per spell: [preset, primary,
## secondary, tertiary] (colours null: the spell's own). Spells not listed use
## SHIELDS (our shaders). Every spell that raises a shield has a look of its
## own: no two share a preset or a shader (the holy rune dome is Sanctuary's
## alone). Beam spells (SpellActions.BEAMS) never raise one.
const BATTLE_SHIELDS := {
	G6_spell = ["data_shield_02"], L_spell_wyrmcall = ["ice_shield_01"],
	D_spell_ofthestormeye = ["data_shield_01"], D_spell_ofprism = ["ice_shield_02"],
	D_spell_ofthebarrow = ["blank_shield_01"], D_spell_ofjade = ["nature_shield_02"],
	D_spell_ofblood = ["fire_shield_02"], D_spell_offallenwood = ["nature_shield_01"],
	D_spell_oftheblue = ["dark_shield_01"], D_spell_ofthevoid = ["plasma_shield_02"],
	D_spell_ofrequiem = ["fire_shield_01"], D_spell_ofspirit = ["wind_shield_02"], D_spell_oftheafterlife = ["wind_shield_01"],
	D_spell_ofthedivine = ["blank_shield_02"],
	# Beams: their hold is the beam, these only colour the rings.
	G7_spell = ["plasma_shield_02"], L_spell_stormfilament = ["plasma_shield_02"], D_spell_ofstorm = ["plasma_shield_02"],
	D_spell_ofmadness = ["plasma_shield_02"], D_spell_ofdragonfire = ["fire_shield_01"], D_spell_ofsatan = ["fire_shield_02"],
}
## How each spell's ward protects (ward()), fixed per spell so a new look never
## changes the gameplay. Unlisted spells (G1-G5) are light wards.
const FAMILIES := {
	D_spell_ofspirit = "spirit", D_spell_ofrequiem = "spirit", D_spell_oftheafterlife = "spirit",
	D_spell_ofthestormeye = "tech", D_spell_ofprism = "tech", D_spell_ofgoldslinger = "tech", D_spell_ofiron = "tech", G6_spell = "tech",
	L_spell_wyrmcall = "frost", D_spell_offrost = "frost", D_spell_ofthebarrow = "frost", D_spell_ofjade = "frost",
	D_spell_ofdragonfire = "fire", D_spell_ofsatan = "fire", D_spell_ofblood = "fire", D_spell_ofmadness = "fire",
	G7_spell = "storm", L_spell_stormfilament = "storm", D_spell_ofstorm = "storm",
	D_spell_offallenwood = "nature", D_spell_ofmycelium = "nature", D_spell_ofcindrella = "nature", D_spell_ofvenom = "nature",
	D_spell_oftheblue = "dark", D_spell_ofeclipse = "dark", D_spell_ofthevoid = "dark",
	D_spell_ofthedivine = "holy", D_spell_oftheunmade = "holy", L_spell_sanctuary = "holy",
	D_spell_ofsilver = "metal", D_spell_ofsaltmourn = "tide",
}


## The Battle FX shield scene for a spell ("" if it uses one of our shaders).
static func battle_shield(spell: Item) -> String:
	if spell == null or not BATTLE_SHIELDS.has(spell.id): return ""
	return "BattleFX/effects/shield/vfx_%s.tscn" % str(BATTLE_SHIELDS[spell.id][0])


static func shield_style(spell: Item) -> String:
	if spell == null: return "energy"
	return str(SHIELDS.get(spell.id, ["energy", 0.0])[0])


## Hex armour (gameplay, whatever the look): 40% less projectile damage than
## a ward, but half of magic passes through.
static func hex_armour(spell: Item) -> bool:
	return ward(spell).family == "tech"


## How a spell's shield protects (gameplay), by its family:
##   shots    share of a shot's damage that still lands (on top of Magic's reduction)
##   magic    share of magic damage that gets through (0: blocked)
##   heal     HP per second while raised;  cleanse  statuses it shakes off while raised
##   drain    MP drain multiplier;  free  no slowdown while shielded
##   zap      every blocked shot zaps the nearest enemy with lightning
static func ward(spell: Item) -> Dictionary:
	var w := {family = "air", shots = 1.0, magic = 0.0, heal = 0.0, cleanse = [], drain = 1.0, free = false, zap = false}
	if spell == null: return w
	var family := str(FAMILIES.get(spell.id, "air"))
	w.family = family
	match family:
		"air": w.drain = 0.85
		"tech":
			w.shots = 0.6
			w.magic = 0.5
		"frost":
			w.shots = 0.9
			w.cleanse = ["static", "slow"]
		"fire":
			w.shots = 0.9
			w.cleanse = ["burning"]
		"storm": w.zap = true
		"nature": w.heal = 4.0
		"holy":
			w.heal = 6.0
			w.cleanse = ["quiet"]
		"dark":
			w.shots = 0.8
			w.drain = 1.15
		"metal":
			w.shots = 0.7
			w.magic = 0.25
		"tide": w.cleanse = ["burning", "static"]
		"spirit": w.free = true
	return w


static var _icon_colors := {}


## A spell's colours read from its 8x8 icon: [bright, main, deep]. The shield
## takes its look from these, so it always matches the item. Falls back to
## the spell's shield colours when there's no icon.
static func icon_colors(spell: Item) -> Array:
	if spell == null: return [Color.WHITE, Color(0.5, 0.7, 1.0), Color(0.1, 0.15, 0.3)]
	if _icon_colors.has(spell.id): return _icon_colors[spell.id]
	var out: Array = [spell.shield_arcs.lerp(Color.WHITE, 0.3), spell.shield_arcs, spell.shield_tint.darkened(0.4)]
	var tex := spell.icon()
	var image: Image = tex.get_image() if tex else null
	if image:
		if image.is_compressed(): image.decompress()
		var picks: Array[Color] = []
		for y in image.get_height():
			for x in image.get_width():
				var c := image.get_pixel(x, y)
				if c.a > 0.5 and c.s > 0.15: picks.append(c)
		if not picks.is_empty():
			# Most saturated-and-bright, the commonest, and the darkest of the coloured pixels.
			picks.sort_custom(func(a: Color, b: Color) -> bool: return a.v * (0.4 + a.s) > b.v * (0.4 + b.s))
			var main := picks[picks.size() / 3]
			out = [picks[0].lerp(Color.WHITE, 0.15), main, picks[-1].darkened(0.2)]
	_icon_colors[spell.id] = out
	return out


## The ward's line on the spell's tooltip.
static func ward_text(spell: Item) -> String:
	var w := ward(spell)
	var parts: PackedStringArray = []
	if float(w.shots) < 1.0: parts.append("shots %d%% weaker" % roundi((1.0 - float(w.shots)) * 100.0))
	parts.append("magic blocked" if float(w.magic) <= 0.0 else "%d%% of magic passes" % roundi(float(w.magic) * 100.0))
	if float(w.heal) > 0.0: parts.append("heals %d HP/s" % roundi(float(w.heal)))
	if not (w.cleanse as Array).is_empty(): parts.append("shakes off " + ", ".join((w.cleanse as Array).map(func(c: String) -> String: return c.capitalize())))
	if float(w.drain) < 1.0: parts.append("costs %d%% less MP" % roundi((1.0 - float(w.drain)) * 100.0))
	elif float(w.drain) > 1.0: parts.append("costs %d%% more MP" % roundi((float(w.drain) - 1.0) * 100.0))
	if w.free: parts.append("no slowdown")
	if w.zap: parts.append("blocked shots zap the nearest enemy")
	var title: String = {"air": "Light ward", "tech": "Hex armour"}.get(str(w.family), str(w.family).capitalize() + " ward")
	return "%s: %s" % [title, ", ".join(parts)]


## A per-spell twist on its shield's look (0..1): G-tier bubbles differ by tier.
static func shield_variant(spell: Item) -> float:
	if spell == null: return 0.0
	if SHIELDS.has(spell.id): return float(SHIELDS[spell.id][1])
	return clampf(spell.tier / 8.0, 0.0, 1.0)


static func style_index(style_name: String) -> int:
	if style_name in ["hex", "metal", "crystal"]: return 1
	if style_name in ["plasma", "inferno", "storm"]: return 2
	return 0


## How a spell's magic looks. Keys: shape, motes (per ring), size, heavy,
## main, main_dark, accent, accent_share, edge (rim of dark motes) and
## darkness (how much the warp bubble and ring darken the world).
static func style(spell: Item) -> Dictionary:
	var s := {shape = DOT, motes = 30, size = 0.14, heavy = false, main = INK, main_dark = false,
			accent = Color(0.85, 0.92, 1.0), accent_share = 0.25, edge = Color(0.2, 0.3, 0.6), darkness = 0.0}
	if spell == null:
		return s
	s.accent = spell.shield_arcs
	s.main = INK.lerp(spell.shield_arcs, 0.25)
	if spell.is_special():
		s.merge({motes = 70, size = 0.18, heavy = true, shape = STAR}, true)
		match spell.id:
			"D_spell_oftheblue": s.merge({shape = DOT, main = VOID, main_dark = true, accent = Color("#2f6fe0"),
					accent_share = 0.3, edge = Color("#1d3f8f"), darkness = 0.6, size = 0.22}, true)
			"D_spell_ofthedivine": s.merge({main = INK.lerp(Color("#ffde46"), 0.2), accent = Color("#ffd75a"),
					accent_share = 0.35, motes = 90}, true)
			"D_spell_offrost": s.merge({shape = FLAKE, main = INK}, true)
			"D_spell_ofstorm": s.merge({shape = SHARD, main = INK}, true)
			"D_spell_ofiron": s.merge({main = VOID, main_dark = true, accent = INK, accent_share = 0.45,
					edge = Color(0.55, 0.55, 0.6), darkness = 0.3}, true)
		return s
	var tier := spell.tier
	s.motes = 16 + tier * 6
	if tier == 4: s.shape = STAR
	elif tier >= 5: s.shape = LEAF
	return s


## Fewer particles on lower particle settings.
static func quality() -> float:
	if Engine.is_editor_hint(): return 1.0
	return 1.0 if str(AppSettings.graphics.get("particles", "high")) == "high" else 0.55


static func _count(n: float) -> int:
	return maxi(1, roundi(n * quality()))


# --- Shield aura ------------------------------------------------------------------

## Two rings of motes just outside a bubble of `radius`. Each is a pivot to
## spin (meta "spin", "tilt", "drift") holding a main and an accent layer.
static func aura_rings(spell: Item, radius: float) -> Array[Node3D]:
	var s := style(spell)
	var out: Array[Node3D] = []
	var speed := 1.3 if s.heavy else 1.0
	for i in 2:
		var side := 1.0 if i == 0 else -1.0
		var pivot := Node3D.new()
		pivot.set_meta("spin", RING_SPIN * speed * side)
		pivot.set_meta("tilt", RING_TILT * side)
		pivot.set_meta("drift", -RING_DRIFT * side)
		pivot.set_meta("angle", randf() * TAU)
		pivot.set_meta("turn", 0.0)
		for accent in [false, true]:
			var share: float = s.accent_share if accent else 1.0 - s.accent_share
			var pm := ParticleProcessMaterial.new()
			pm.gravity = Vector3.ZERO
			pm.color = s.accent if accent else s.main
			pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
			pm.emission_ring_axis = Vector3.UP
			pm.emission_ring_radius = radius * 1.3
			pm.emission_ring_inner_radius = radius * 1.18
			pm.emission_ring_height = 0.08
			pm.initial_velocity_min = 0.0
			pm.initial_velocity_max = 0.0
			pm.angle_min = -180.0
			pm.angle_max = 180.0
			pm.angular_velocity_min = -60.0
			pm.angular_velocity_max = 60.0
			pm.scale_min = s.size * 0.7
			pm.scale_max = s.size * (1.2 if accent else 1.4)
			pm.scale_curve = _swell()
			var dark: bool = s.main_dark and not accent
			var layer := _layer(pm, _quad(s.shape, 2.2 if accent else 1.6, dark, s.edge), _count(s.motes * share), 1.2)
			layer.local_coords = true  # the rings follow the character
			pivot.add_child(layer)
		out.append(pivot)
	return out


## Spins a ring from aura_rings() on, by `delta` seconds.
static func spin(pivot: Node3D, delta: float) -> void:
	var angle: float = pivot.get_meta("angle") + float(pivot.get_meta("spin")) * delta
	var turn: float = pivot.get_meta("turn") + float(pivot.get_meta("drift")) * delta
	pivot.set_meta("angle", angle)
	pivot.set_meta("turn", turn)
	pivot.basis = Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, pivot.get_meta("tilt")) * Basis(Vector3.UP, angle)


## Starts a ring's motes again, calm and in place.
static func gather(pivot: Node3D) -> void:
	for p: GPUParticles3D in pivot.get_children():
		var pm := p.process_material as ParticleProcessMaterial
		pm.radial_accel_min = 0.0
		pm.radial_accel_max = 0.0
		pm.damping_min = 0.0
		pm.damping_max = 0.0
		if not p.emitting:
			p.restart()
		p.emitting = true


## Lets go: every mote still alive is flung outward and the ring stops.
static func release(pivot: Node3D, heavy: bool) -> void:
	for p: GPUParticles3D in pivot.get_children():
		var pm := p.process_material as ParticleProcessMaterial
		pm.radial_accel_min = 40.0 if heavy else 28.0
		pm.radial_accel_max = 60.0 if heavy else 40.0
		pm.damping_min = 2.0
		pm.damping_max = 3.0
		p.emitting = false


# --- One-shot effects -------------------------------------------------------------

## A spell striking something at `pos`, travelling along `direction`: a small
## flash and a puff of the spell's motes thrown onward.
static func hit(parent: Node, pos: Vector3, direction: Vector3, spell: Item) -> void:
	if not _can_spawn(parent):
		return
	var s := style(spell)
	flash(parent, pos, s.accent, 1.1 if s.heavy else 0.7)
	var dir := direction.normalized() if direction.length() > 0.01 else Vector3.UP
	for accent in [false, true]:
		var pm := ParticleProcessMaterial.new()
		pm.gravity = Vector3(0, -3, 0)
		pm.color = s.accent if accent else s.main
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius = 0.2
		pm.direction = dir
		pm.spread = 70.0
		pm.initial_velocity_min = 2.0
		pm.initial_velocity_max = 6.0 if s.heavy else 4.5
		pm.damping_min = 4.0
		pm.damping_max = 6.0
		pm.angle_min = -180.0
		pm.angle_max = 180.0
		pm.scale_min = s.size * 0.8
		pm.scale_max = s.size * 1.6
		pm.scale_curve = _swell()
		var amount: float = (20.0 if s.heavy else 10.0) * (s.accent_share if accent else 1.0 - s.accent_share)
		_fire(parent, _layer(pm, _quad(s.shape, 2.2, s.main_dark and not accent, s.edge), _count(amount), 0.5), pos)


## Casting a ring: a flash and a ring of motes spreading out from the caster.
static func cast(parent: Node, pos: Vector3, spell: Item) -> void:
	if not _can_spawn(parent):
		return
	var s := style(spell)
	flash(parent, pos + Vector3.UP * 0.9, s.accent, 1.6 if s.heavy else 1.1)
	_ring_puff(parent, Transform3D(Basis(), pos + Vector3.UP * 0.9), 0.6, s, 0.5, 6.0)
	SpaceWarp.shockwave(parent, pos + Vector3.UP * 0.9, 1.6 if s.heavy else 1.2, 0.4, false, 0.35)
	if spell.is_special():
		BattleFX.charge(parent, pos + Vector3.UP * 0.6, spell.shield_arcs, str(ward(spell).family), 0.65)


## A ring that reached its edge bursts: its motes scatter outward and up from
## the whole circle. `xform` is the ring's transform.
static func ring_burst(parent: Node, xform: Transform3D, radius: float, spell: Item) -> void:
	if not _can_spawn(parent):
		return
	var s := style(spell)
	_ring_puff(parent, Transform3D(xform.basis, xform.origin + xform.basis.y * 0.9), radius, s, 1.0 + radius * 0.15, 10.0 if s.heavy else 7.0)
	SpaceWarp.shockwave(parent, xform.origin + xform.basis.y * 0.08, radius * 1.15, 0.45, true, 0.45)


static func _ring_puff(parent: Node, xform: Transform3D, radius: float, s: Dictionary, density: float, push: float) -> void:
	for accent in [false, true]:
		var pm := ParticleProcessMaterial.new()
		pm.gravity = Vector3(0, -2, 0)
		pm.color = s.accent if accent else s.main
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
		pm.emission_ring_axis = Vector3.UP
		pm.emission_ring_radius = radius
		pm.emission_ring_inner_radius = radius * 0.9
		pm.emission_ring_height = 0.2
		pm.direction = Vector3.UP
		pm.spread = 40.0
		pm.initial_velocity_min = 0.5
		pm.initial_velocity_max = 2.5
		pm.radial_velocity_min = push * 0.4
		pm.radial_velocity_max = push
		pm.damping_min = 3.0
		pm.damping_max = 5.0
		pm.angle_min = -180.0
		pm.angle_max = 180.0
		pm.angular_velocity_min = -120.0
		pm.angular_velocity_max = 120.0
		pm.scale_min = s.size * 0.8
		pm.scale_max = s.size * 1.6
		pm.scale_curve = _swell()
		var amount: float = s.motes * density * (s.accent_share if accent else 1.0 - s.accent_share)
		_fire(parent, _layer(pm, _quad(s.shape, 2.2, s.main_dark and not accent, s.edge), _count(amount), 0.9), xform.origin, xform.basis)


## Motes trailing along a rolling warp ring's edge (a main and an accent
## layer); MagicRing keeps their emission radius on its edge.
static func edge_motes(spell: Item) -> Array[GPUParticles3D]:
	var s := style(spell)
	var out: Array[GPUParticles3D] = []
	for accent in [false, true]:
		var pm := ParticleProcessMaterial.new()
		pm.gravity = Vector3(0, -1.5, 0)
		pm.color = s.accent if accent else s.main
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
		pm.emission_ring_axis = Vector3.UP
		pm.emission_ring_height = 0.2
		pm.direction = Vector3.UP
		pm.spread = 30.0
		pm.initial_velocity_min = 0.5
		pm.initial_velocity_max = 1.5
		pm.angle_min = -180.0
		pm.angle_max = 180.0
		pm.scale_min = s.size * 0.7
		pm.scale_max = s.size * 1.3
		pm.scale_curve = _swell()
		var amount: float = s.motes * 1.5 * (s.accent_share if accent else 1.0 - s.accent_share)
		var p := _layer(pm, _quad(s.shape, 2.0, s.main_dark and not accent, s.edge), _count(amount), 0.5)
		p.local_coords = true
		p.visibility_aabb = AABB(Vector3(-16, -2, -16), Vector3(32, 6, 32))
		out.append(p)
	return out


## A soft bloom that swells and fades in a blink.
static func flash(parent: Node, pos: Vector3, color: Color, size := 1.0) -> void:
	if not _can_spawn(parent):
		return
	var pm := ParticleProcessMaterial.new()
	pm.gravity = Vector3.ZERO
	pm.initial_velocity_min = 0.0
	pm.initial_velocity_max = 0.0
	pm.color_ramp = _ramp([color.lerp(INK, 0.5), Color(color, 0.0)])
	pm.scale_min = size
	pm.scale_max = size
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.4))
	grow.add_point(Vector2(1, 1.3))
	pm.scale_curve = _curve_tex(grow)
	_fire(parent, _layer(pm, _quad(DOT, 1.2, false, Color.BLACK), 1, 0.22), pos)


# --- Building blocks --------------------------------------------------------------

static func _layer(pm: ParticleProcessMaterial, mesh: Mesh, amount: int, lifetime: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.process_material = pm
	p.draw_pass_1 = mesh
	p.amount = amount
	p.lifetime = lifetime
	p.emitting = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-6, -3, -6), Vector3(12, 8, 12))
	return p


## Plays a one-shot layer at `pos` and frees it afterwards.
static func _fire(parent: Node, p: GPUParticles3D, pos: Vector3, basis := Basis()) -> void:
	p.one_shot = true
	p.explosiveness = 1.0
	p.local_coords = false
	var reach := 4.0 + (p.process_material as ParticleProcessMaterial).emission_ring_radius
	p.visibility_aabb = AABB(Vector3(-reach, -3, -reach), Vector3(reach * 2, 8, reach * 2))
	parent.add_child(p)
	p.global_transform = Transform3D(basis, pos)
	p.emitting = true
	p.get_tree().create_timer(p.lifetime + 0.3).timeout.connect(p.queue_free)  # `finished` never comes off screen


static func _can_spawn(parent: Node) -> bool:
	return is_instance_valid(parent) and parent.is_inside_tree() and DisplayServer.get_name() != "headless"


static func _quad(shape: int, energy: float, dark: bool, edge: Color) -> QuadMesh:
	var key := "%d/%.2f/%s/%s" % [shape, energy, dark, edge.to_html() if dark else ""]
	if not _quads.has(key):
		var mat := ShaderMaterial.new()
		mat.shader = DARK_SHADER if dark else MOTE_SHADER
		mat.set_shader_parameter("shape", shape)
		mat.set_shader_parameter("energy", energy)
		if dark: mat.set_shader_parameter("edge", edge)
		var quad := QuadMesh.new()
		quad.material = mat
		_quads[key] = quad
	return _quads[key]


## Grows in quickly, then shrinks away.
static func _swell() -> CurveTexture:
	var c := Curve.new()
	c.add_point(Vector2(0, 0))
	c.add_point(Vector2(0.2, 1))
	c.add_point(Vector2(1, 0))
	return _curve_tex(c)


static func _curve_tex(c: Curve) -> CurveTexture:
	var t := CurveTexture.new()
	t.curve = c
	return t


static func _ramp(colors: Array) -> GradientTexture1D:
	var offsets := PackedFloat32Array()
	for i in colors.size():
		offsets.append(float(i) / (colors.size() - 1))
	var g := Gradient.new()
	g.offsets = offsets
	g.colors = PackedColorArray(colors)
	var t := GradientTexture1D.new()
	t.gradient = g
	return t
