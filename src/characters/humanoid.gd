class_name Humanoid
extends Node3D

# A jointed figure built from primitives (torso, head, two-part arms/legs on pivots) with procedural
# animation: walk cycle from how fast its body moves, digging swing, rifle aim, crouch.
# shortcut: primitive body parts instead of rigged models — free realistic rigged characters need
# accounts (Mixamo) or are far too heavy for mobile; swap this node for an imported model + AnimationTree
# when assets are available (keep the same properties: crouching, action, aiming, flash()).

const SKIN := Color(0.7, 0.5, 0.36)
const LOOKS: Dictionary = {
	# áo bà ba (black pyjamas), nón lá (conical straw hat), scarf in the character's colour
	"guerrilla": { "cloth": Color(0.07, 0.07, 0.08), "hat": "non_la", "rifle": false },
	"soldier":   { "cloth": Color(0.33, 0.35, 0.22), "hat": "helmet", "rifle": true },
}
const HIP_HEIGHT: float = 0.86
const WALK_RATE: float = 3.4       # stride cycles per metre-ish
const CROUCH_DROP: float = 0.32

const FOOTSTEP := preload("res://assets/audio/sfx/footstep.wav")
const DIG_SOFT := preload("res://assets/audio/sfx/dig_soft.wav")
const DIG_ROCK := preload("res://assets/audio/sfx/dig_rock.wav")

var crouching: bool = false
var action: String = ""            # "" or "dig"
var dig_hard: bool = false         # rock/laterite: clinking dig sound
var aiming: bool = false
var sound_bus: String = "Master"   # soldiers use the Surface bus (muffled from the tunnels)
var step_volume_db: float = -12.0

var _audio: AudioStreamPlayer3D
var _last_step_sign: float = 1.0
var _last_chop_sign: float = 1.0

var _hips: Node3D
var _legs: Array[Node3D] = []      # left, right (pivot at hip)
var _shins: Array[Node3D] = []     # pivot at knee
var _arms: Array[Node3D] = []      # pivot at shoulder
var _forearms: Array[Node3D] = []  # pivot at elbow
var _phase: float = 0.0
var _last_pos: Vector3
var _material: StandardMaterial3D

func set_look(look: String, accent: Color):
	var l: Dictionary = LOOKS[look]
	# Soldiers: the accent is the uniform (shade per enemy type); guerrillas: the accent is the scarf
	var cloth: Color = accent if look == "soldier" else l["cloth"]
	# One material for the whole figure, colours in the vertices: each rigid part group is a single
	# mesh (9 per figure) instead of ~20 separately drawn pieces — far fewer draw calls on mobile.
	_material = StandardMaterial3D.new()
	_material.vertex_color_use_as_albedo = true
	_material.roughness = 0.85
	_hips = Node3D.new()
	_hips.position.y = HIP_HEIGHT
	add_child(_hips)
	var body := [
		[_capsule(0.19, 0.62), cloth, Vector3(0, 0.3, 0)],
		[_sphere(0.115), SKIN, Vector3(0, 0.74, 0)],
		[_cylinder(0.075, 0.075, 0.08), SKIN, Vector3(0, 0.62, 0)],
	]
	if look == "guerrilla":
		body.append([_cylinder(0.1, 0.11, 0.07), accent, Vector3(0, 0.6, 0)])  # khăn
	if l["hat"] == "non_la":
		body.append([_cylinder(0.0, 0.26, 0.17), Color(0.8, 0.7, 0.47), Vector3(0, 0.88, 0)])
	else:
		var helmet := _sphere(0.155)
		helmet.height = 0.17
		helmet.is_hemisphere = true
		body.append([helmet, cloth.darkened(0.25), Vector3(0, 0.79, 0)])
	_group(_hips, body)
	for side in [-1.0, 1.0]:
		var leg := _pivot(_hips, Vector3(0.1 * side, 0.0, 0))
		_group(leg, [[_capsule(0.075, 0.46), cloth, Vector3(0, -0.21, 0)]])
		var shin := _pivot(leg, Vector3(0, -0.42, 0))
		_group(shin, [[_capsule(0.065, 0.46), cloth, Vector3(0, -0.21, 0)],
			[_box(Vector3(0.1, 0.06, 0.2)), Color(0.12, 0.1, 0.08), Vector3(0, -0.43, 0.04)]])
		_legs.append(leg)
		_shins.append(shin)
		var arm := _pivot(_hips, Vector3(0.25 * side, 0.52, 0))
		_group(arm, [[_capsule(0.06, 0.34), cloth, Vector3(0, -0.15, 0)]])
		var forearm := _pivot(arm, Vector3(0, -0.3, 0))
		var hand := [[_capsule(0.05, 0.32), SKIN, Vector3(0, -0.14, 0)]]
		if l["rifle"] and side > 0:
			hand.append([_box(Vector3(0.05, 0.08, 0.95)), Color(0.2, 0.15, 0.1), Vector3(-0.05, -0.26, 0.3)])
		_group(forearm, hand)
		_arms.append(arm)
		_forearms.append(forearm)
	_last_pos = global_position
	_audio = AudioStreamPlayer3D.new()
	_audio.unit_size = 5.0
	_audio.max_distance = 60.0
	add_child(_audio)
	if look == "soldier":
		sound_bus = GameAudio.SURFACE_BUS
		step_volume_db = -8.0

# Brief tint when hit
func flash(color: Color = Color(1.0, 0.25, 0.2)):
	_material.albedo_color = color
	create_tween().tween_property(_material, "albedo_color", Color.WHITE, 0.25)

func _play(stream: AudioStream, volume_db: float):
	_audio.stream = stream
	_audio.bus = sound_bus
	_audio.volume_db = volume_db
	_audio.pitch_scale = randf_range(0.85, 1.15)
	_audio.play()

func _process(delta: float):
	if _hips == null or delta <= 0.0: return
	var moved := global_position - _last_pos
	_last_pos = global_position
	var speed := Vector2(moved.x, moved.z).length() / delta
	var stride := clampf(speed / 2.5, 0.0, 1.0)
	_phase += speed * delta * WALK_RATE
	var swing := sin(_phase) * 0.65 * stride
	var step_sign := signf(sin(_phase))
	if stride > 0.2 and step_sign != _last_step_sign:  # a foot lands twice per cycle
		_play(FOOTSTEP, step_volume_db - (8.0 if crouching else 0.0))
	_last_step_sign = step_sign
	var lift := maxf(0.0, -cos(_phase)) * 0.9 * stride
	var lift2 := maxf(0.0, cos(_phase)) * 0.9 * stride
	var drop := CROUCH_DROP if crouching else 0.0
	_hips.position.y = lerpf(_hips.position.y, HIP_HEIGHT - drop, minf(1.0, delta * 10.0))
	var crouch_bend := 1.1 if crouching else 0.0
	_legs[0].rotation.x = swing - crouch_bend
	_legs[1].rotation.x = -swing - crouch_bend
	_shins[0].rotation.x = lift + crouch_bend * 1.6
	_shins[1].rotation.x = lift2 + crouch_bend * 1.6
	_hips.rotation.x = 0.25 if crouching else 0.0
	if action == "dig":  # both arms raise and drive down, like a hoe
		var t := Time.get_ticks_msec() / 1000.0
		var chop := sin(t * 7.0)
		if signf(chop) < 0.0 and _last_chop_sign > 0.0:  # the hoe hits the earth
			_play(DIG_ROCK if dig_hard else DIG_SOFT, -6.0)
		_last_chop_sign = signf(chop)
		for i in 2:
			_arms[i].rotation.x = -1.6 + chop * 0.9
			_forearms[i].rotation.x = -0.4
	elif aiming:  # rifle up at the shoulder
		_arms[1].rotation.x = -1.45
		_forearms[1].rotation.x = -0.1
		_arms[0].rotation.x = -1.2
		_arms[0].rotation.z = -0.5
		_forearms[0].rotation.x = -0.5
	else:
		_arms[0].rotation = Vector3(-swing * 0.8, 0, 0)
		_arms[1].rotation = Vector3(swing * 0.8, 0, 0)
		_forearms[0].rotation.x = -0.25 - lift2 * 0.3
		_forearms[1].rotation.x = -0.25 - lift * 0.3

# --- builders ---

func _pivot(parent: Node3D, at: Vector3) -> Node3D:
	var p := Node3D.new()
	p.position = at
	parent.add_child(p)
	return p

# One mesh for a rigid group of parts: [[mesh, colour, offset], ...] baked with vertex colours
func _group(parent: Node3D, parts: Array):
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in parts:
		var arrays: Array = p[0].get_mesh_arrays()
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for i in indices:
			st.set_color(p[1])
			st.set_normal(normals[i])
			st.add_vertex(verts[i] + p[2])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _material
	parent.add_child(mi)

func _capsule(r: float, h: float) -> CapsuleMesh:
	var m := CapsuleMesh.new()
	m.radius = r
	m.height = h
	m.radial_segments = 10
	m.rings = 3
	return m

func _sphere(r: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 12
	m.rings = 6
	return m

func _cylinder(top: float, bottom: float, h: float) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = h
	m.radial_segments = 14
	return m

func _box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m
