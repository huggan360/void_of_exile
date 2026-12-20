extends Skeleton3D
## Shared by bosses and world enemies. Fitted in the part's own voxel frame. Solid and luminous surfaces share the
## same bind transforms, including when a phase replaces either surface.
const COUNT := 5
const FLOW := ["cloth", "cape", "tentacle"]
const LONG_BODY := ["howlmother","asharu","furnace_maw","blue_dragon","aureate_scarab_regent","brood_matriarch"]
const GOWNS := ["queen_briarrose","ysolde","drowned_cantor","lantern_shepherd","abyssal_siren",
	"selenarch","veil_herald","hollow_crown","choirless_seraph","solenne","oblivara","mother_mycora",
	"vesperine","malverne","ostrael","ankhara","nhul","ixalith","ilvane","umbral_reaper"]
const INFLUENCE := [0.0,0.18,0.48,0.34,0.0]
var _axis := Vector3.UP
var _start := Vector3.ZERO
var _length := 1.0
var _bind := Skin.new()
var _inverse: Array[Transform3D] = []
var _offsets: Array[Transform3D] = []
var _sockets := {}
var _cloth := false
var _gown := false
var _side := 0.0
var _trail := 0.0
var _last_glow := -1.0
var _surfaces: Array[MeshInstance3D] = []
var _cache: Dictionary

func fit(data: Dictionary, part: String, kind: String, creature: String, side: float) -> void:
	_side = side
	_cloth = kind in FLOW
	_gown = kind=="body" and creature in GOWNS
	if _cloth: _axis = Vector3.DOWN
	elif creature in LONG_BODY: _axis = Vector3.FORWARD
	var buffer: VoxelBuffer = data.buffers[part if data.buffers.has(part) else part+"_glow"][0]
	var size := Vector3(buffer.get_size())
	_length = maxf(1.0,absf(_axis.dot(size)))
	_start = size*0.5-_axis*_length*0.5
	if not data.has("skinned"): data.skinned = {}
	_cache = data.skinned
	_build_chain("Drape" if _cloth else "Spine")


## Use the authored joint as the root, including off-centre insect legs.
## A shared creature may have different weight maps in its boss form.
func fit_world(data: Dictionary, part: String, kind: String, axis: Vector3, span: Vector3, side: float) -> void:
	_axis = axis
	_side = side
	_cloth = kind in FLOW
	if kind=="body" or _cloth:
		_length = maxf(1.0,absf(axis.dot(span)))
		_start = span*0.5-axis*_length*0.5
	else:
		_start = -position/scale
		_length = maxf(1.0,maxf(axis.dot(span-_start),axis.dot(-_start)))
	if not data.has("world_weights"): data.world_weights = {}
	var key := [part,kind,axis]
	if not data.world_weights.has(key): data.world_weights[key] = {}
	_cache = data.world_weights[key]
	_build_chain(kind.capitalize())


func _build_chain(prefix: String) -> void:
	for i in COUNT:
		add_bone(prefix+str(i))
		if i>0: set_bone_parent(i,i-1)
		var step := _axis*_length/(COUNT-1)
		set_bone_rest(i,Transform3D(Basis.IDENTITY,_start if i==0 else step))
		var inverse := Transform3D(Basis.IDENTITY,-_start-step*i)
		_bind.add_bind(i,inverse)
		_inverse.append(inverse)
		_offsets.append(Transform3D.IDENTITY)
	reset_bone_poses()


func _fraction(p: Vector3) -> float:
	return clampf((p-_start).dot(_axis)/_length,0.0,1.0)


## Only weight a particular form once. Temporary shedding overlays share
## the binding but must not be cached or kept on the garment surface list.
func bind_surface(mi: MeshInstance3D, source: Mesh, shared := true) -> void:
	if not mi in _surfaces:
		if shared: _surfaces.append(mi)
		mi.skeleton = mi.get_path_to(self)
		mi.skin = _bind
		mi.extra_cull_margin = _length*scale.x*0.35
	if source == null:
		mi.mesh = null
		return
	var key := source.get_instance_id()
	if not shared or not _cache.has(key):
		var result := ArrayMesh.new()
		for s in source.get_surface_count():
			var a := source.surface_get_arrays(s)
			var points: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var colors: PackedColorArray = a[Mesh.ARRAY_COLOR]
			var bones := PackedInt32Array()
			var weights := PackedFloat32Array()
			bones.resize(4*points.size())
			weights.resize(4*points.size())
			for j in points.size():
				var t := _fraction(points[j])
				var f := t*(COUNT-1)
				var lower := mini(COUNT-2,floori(f))
				bones[j*4] = lower
				bones[j*4+1] = lower+1
				weights[j*4] = 1.0-(f-lower)
				weights[j*4+1] = f-lower
				# The voxel material reserves alpha for the garment emission mask.
				if _cloth or _gown:
					colors[j].a = 1.0 if (t>0.55 if _cloth else t<0.37) else 0.0
			a[Mesh.ARRAY_COLOR] = colors
			a[Mesh.ARRAY_BONES] = bones
			a[Mesh.ARRAY_WEIGHTS] = weights
			result.add_surface_from_arrays(source.surface_get_primitive_type(s),a)
		if not shared:
			mi.mesh = result
			return
		_cache[key] = result
	mi.mesh = _cache[key]


## A rigid attachment follows the surface at its authored pivot. Its own
## local animation (and any children such as jaws and elbows) stays intact.
func socket(pivot: Vector3) -> Node3D:
	var node := Node3D.new()
	get_parent().add_child(node)
	_sockets[node] = transform.affine_inverse()*pivot
	return node


func deformation(p: Vector3) -> Transform3D:
	var f := _fraction(p)*(COUNT-1)
	var i := mini(COUNT-2,floori(f))
	var a := _offsets[i]
	var b := _offsets[i+1]
	var basis_at_point := a.basis.orthonormalized().slerp(b.basis.orthonormalized(),f-i)
	return Transform3D(basis_at_point,(a*p).lerp(b*p,f-i)-basis_at_point*p)


func drive(delta: float, clock: float, bend: float, twist: float, expansion: float, movement: float, glow: float, lean := 0.0) -> void:
	_trail = lerpf(_trail,twist,1.0-exp(-5.0*delta))
	var lag := _trail-twist
	var absolute := Transform3D.IDENTITY
	for i in COUNT:
		var t := float(i)/(COUNT-1)
		var rot := Vector3.ZERO
		var widen := 0.0
		if _cloth:
			# Motion travels from the fixed seam down to the free edge.
			var ripple := sin(clock*2.35-t*3.1+_side)
			rot.x = t*(-0.09*movement-0.18*expansion+0.036*ripple)
			rot.y = t*(lag*0.75+0.038*ripple)
			rot.z = t*_side*(0.12*expansion+0.03*ripple)
		elif i>0:
			var influence: float = INFLUENCE[i]
			rot.x = bend*influence
			rot.y = twist*influence
			rot.z = lean*influence
			widen = (0.012*sin(clock*1.65)+0.04*expansion)*sin(t*PI)
			if _gown and i<=2:
				rot.y += lag*0.45
				widen += 0.075*expansion*(1.0-t)
		elif _gown:
			rot.y = lag*0.35
			widen = expansion*0.1
		var stretch := Vector3(1.0+widen,1.0,1.0+widen)
		if _axis==Vector3.FORWARD: stretch = Vector3(1.0+widen,1.0+widen,1.0)
		var pose := get_bone_rest(i)
		pose.basis = Basis.from_euler(rot).scaled_local(stretch)
		set_bone_pose(i,pose)
		absolute = absolute*pose
		_offsets[i] = absolute*_inverse[i]
	_update_sockets()
	if (_cloth or _gown) and absf(_last_glow-glow)>0.005:
		for mi in _surfaces: mi.set_instance_shader_parameter("garment_glow",glow)
		_last_glow = glow


## Root correction is relative to the gameplay pivot. Bend the middle of
## the chain and let the last ring carry equipment or a paw as a rigid tip.
func flex(root: Basis, bend: Vector3, tip := Vector3.ZERO, extension := 1.0) -> void:
	var absolute := Transform3D.IDENTITY
	for i in COUNT:
		var pose := get_bone_rest(i)
		if i==0: pose.basis = root
		elif i==4: pose.basis = Basis.from_euler(tip)
		else: pose.basis = Basis.from_euler(bend*(0.6 if i==2 else 0.2))
		if i>0: pose.origin *= extension
		set_bone_pose(i,pose)
		absolute = absolute*pose
		_offsets[i] = absolute*_inverse[i]
	_update_sockets()


func _update_sockets() -> void:
	if _sockets.is_empty(): return
	var inverse := transform.affine_inverse()
	for node: Node3D in _sockets:
		node.transform = transform*deformation(_sockets[node])*inverse
