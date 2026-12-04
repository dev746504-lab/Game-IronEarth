class_name Humanoid
extends Node3D

# A real human: a MakeHuman model (assets/characters/*.glb, Mixamo-compatible rig) driven by Mixamo
# motion-capture animations (assets/animations/mixamo/*.fbx). Picks the animation from what the body is
# doing (idle / walk / run / crouch / climb / dig / aim) and plays one-shots (fire, throw, stab, hit, death)
# with short cross-fades. Props — nón lá, slung SKS, SKS in the hands, cuốc — ride on the skeleton.
# Keeps the interface the rest of the game uses: set_look(), crouching, action, dig_hard, aiming,
# aim_for(), flash(), play_action(), die().

const FOOTSTEP := preload("res://assets/audio/sfx/footstep.wav")
const DIG_SOFT := preload("res://assets/audio/sfx/dig_soft.wav")
const DIG_ROCK := preload("res://assets/audio/sfx/dig_rock.wav")
const MODEL_DIR := "res://assets/characters/"
const ANIM_DIR := "res://assets/animations/mixamo/"
const SKELETON_PATH := "Human_rig/Skeleton3D"
const LOOPED := ["idle", "walk", "rifle_idle", "rifle_walk", "rifle_run", "crouch_idle", "crouch_walk",
	"rifle_aim", "dig", "climb", "crawl"]
const ONE_SHOTS := ["rifle_fire", "grenade_throw", "stab", "hit", "death", "climb_top"]  # climb_top optional (Mixamo "Climbing To Top")
const MANTLE_CLIP_SPEED: float = 1.5   # Mixamo's ledge climb is slow for a 2 m shaft lip
const MANTLE_FALLBACK_SECONDS: float = 0.7
# Natural ground speed of each locomotion clip (m/s), to scale playback to the real speed (no foot sliding)
# Ground speed each in-place clip was captured at (planted foot's backward speed, measured from the clips):
# playback is scaled to the real speed so feet don't slide
const CLIP_SPEED := { "walk": 1.46, "rifle_walk": 1.01, "rifle_run": 2.39, "crouch_walk": 0.52, "crawl": 0.44 }
const MIN_PLAYBACK: float = 0.5
const MAX_PLAYBACK: float = 2.4
const RUN_ABOVE: float = 1.7   # m/s: rifle_walk → rifle_run …
const WALK_BELOW: float = 1.4  # … and back (gap = no flicker between the two)
const BLEND: float = 0.2
const STRIDE: float = 0.75  # metres between footstep sounds
const LEAN_PER_TURN: float = 0.035  # body roll into a turn, per (rad/s × m/s)
const MAX_LEAN: float = 0.14
const ANIMATE_WITHIN: float = 90.0  # soldiers farther than this from the camera aren't drawn: don't pose them either

var crouching: bool = false
var crawling: bool = false  # prone crawl (Play mode, crouched in a tunnel)
var action: String = ""            # "" or "dig"
var dig_hard: bool = false         # rock/laterite: clinking dig sound
var aiming: bool = false           # enemies drive this directly
var armed: bool = false            # rifle in the hands (soldiers always; guerrillas in Play mode)
var sound_bus: String = "Master"
var step_volume_db: float = -12.0

var _model: Node3D
var _skeleton: Skeleton3D
var _player: AnimationPlayer
var _look: String = ""
var _aim_timer: float = 0.0
var _oneshot: String = ""
var _oneshot_left: float = 0.0
var _armed_before_mantle: bool = false
var _vel: Vector3 = Vector3.ZERO
var _dead: bool = false
var _last_pos: Vector3
var _stride_left: float = STRIDE
var _dig_timer: float = 0.0
var _audio: AudioStreamPlayer3D
var _hat: Node3D
var _slung: Node3D
var _held: Node3D
var _gun: int = Constants.WeaponType.SKS
var _hoe: Node3D
var _hand_r: int = -1
var _hand_l: int = -1
var _rifle_length: float = 0.95
var _last_yaw: float = 0.0
var _lean: float = 0.0

# model_id: ba_muoi / chi_tu / hai_lua / soldier_a / soldier_b (empty = pick by look)
func set_look(look: String, _accent: Color, model_id: String = ""):
	_look = look
	if model_id == "":
		model_id = "hai_lua" if look == "guerrilla" else ["soldier_a", "soldier_b"].pick_random()
	_model = load(MODEL_DIR + model_id + ".glb").instantiate()
	add_child(_model)
	if look == "soldier":  # garrisons sit out at the tree line: don't draw soldiers too far off to matter
		for m in _model.find_children("*", "MeshInstance3D", true, false):
			m.visibility_range_end = 90.0
	_skeleton = _model.get_node(SKELETON_PATH)
	_hand_r = _skeleton.find_bone("mixamorig_RightHand")
	_hand_l = _skeleton.find_bone("mixamorig_LeftHand")
	_player = AnimationPlayer.new()
	_model.add_child(_player)
	_player.add_animation_library("", _library(_skeleton))
	_player.playback_default_blend_time = BLEND
	armed = look == "soldier"
	_add_props()
	_audio = AudioStreamPlayer3D.new()
	_audio.unit_size = 5.0
	_audio.max_distance = 60.0
	add_child(_audio)
	if look == "soldier":
		sound_bus = GameAudio.SURFACE_BUS
		step_volume_db = -8.0
	_last_pos = global_position
	if _hat:
		_hat.visible = global_position.y > -1.0  # nón lá off in the tunnels (too wide; it filled the Play camera)
	_player.play("rifle_idle" if armed else "idle")

# One shared library: every Mixamo clip, retargeted by path only (MPFB's rig uses the same bone names).
static func _library(skeleton: Skeleton3D) -> AnimationLibrary:
	if GameManager.mesh_cache.has("anim_library"):
		return GameManager.mesh_cache["anim_library"]
	var lib := AnimationLibrary.new()
	for clip in LOOPED + ONE_SHOTS:
		var path: String = ANIM_DIR + clip + ".fbx"
		if not ResourceLoader.exists(path):
			if clip != "climb_top": push_warning("Missing animation " + path)  # climb_top is optional
			continue
		var src: Node = load(path).instantiate()
		var src_player: AnimationPlayer = src.get_node("AnimationPlayer")
		var anim: Animation = src_player.get_animation(src_player.get_animation_list()[0]).duplicate()
		src.free()
		for t in range(anim.get_track_count() - 1, -1, -1):
			var bone := anim.track_get_path(t).get_concatenated_subnames()
			if skeleton.find_bone(bone) == -1:
				anim.remove_track(t)  # Mixamo bones the MakeHuman rig doesn't have (finger tips, toe ends)
			else:
				anim.track_set_path(t, NodePath(SKELETON_PATH + ":" + bone))
		anim.loop_mode = Animation.LOOP_LINEAR if clip in LOOPED else Animation.LOOP_NONE
		if clip == "climb_top":
			_extract_root_motion(anim)
		elif clip == "climb":
			_recenter_hips(anim, Vector3(0, 1.1, 0))
		lib.add_animation(clip, anim)
	GameManager.mesh_cache["anim_library"] = lib
	return lib

# Mixamo's ladder climb keeps the hips ~1 m to the side and 1.74 m up (a ladder beside the origin):
# shift every key so the average hips position sits over the character's own feet.
static func _recenter_hips(anim: Animation, centre: Vector3):
	var t := anim.find_track(NodePath(SKELETON_PATH + ":mixamorig_Hips"), Animation.TYPE_POSITION_3D)
	var n := anim.track_get_key_count(t) if t != -1 else 0
	if n == 0: return
	var mean := Vector3.ZERO
	for i in n:
		mean += anim.track_get_key_value(t, i)
	var shift := centre - mean / n
	for i in n:
		anim.track_set_key_value(t, i, anim.track_get_key_value(t, i) + shift)

# Root motion for the ledge climb: the hips' travel (≈1.6 m up, 1.3 m forward) is taken out of the
# clip and handed to the character node as a path (one point per MANTLE_STEP of clip time), so the
# body follows the mocap's own curve and ends standing where the node ends. Cached with the library.
const MANTLE_STEP: float = 0.1

static func _extract_root_motion(anim: Animation):
	var t := anim.find_track(NodePath(SKELETON_PATH + ":mixamorig_Hips"), Animation.TYPE_POSITION_3D)
	if t == -1: return
	var first: Vector3 = anim.position_track_interpolate(t, 0.0)
	var path := PackedVector3Array()
	var time := 0.0
	while time < anim.length:
		path.append(anim.position_track_interpolate(t, time) - first)
		time += MANTLE_STEP
	path.append(anim.position_track_interpolate(t, anim.length) - first)
	for i in anim.track_get_key_count(t):
		anim.track_set_key_value(t, i, first)
	GameManager.mesh_cache["climb_top_path"] = path

# Node path for the ledge climb in model space (+Z forward), empty without the clip
func mantle_path() -> PackedVector3Array:
	return GameManager.mesh_cache.get("climb_top_path", PackedVector3Array()) if _player and _player.has_animation("climb_top") else PackedVector3Array()

# Starts the ledge climb (rifle onto the back, hands free). Returns its length in seconds.
func play_mantle() -> float:
	_armed_before_mantle = armed
	armed = false
	if _player and _player.has_animation("climb_top"):
		play_action("climb_top", MANTLE_CLIP_SPEED)
		return _oneshot_left
	return MANTLE_FALLBACK_SECONDS  # no clip: "climb" while rising, a crouched step over (character sets crouching)

func end_mantle():
	armed = _armed_before_mantle

func aim_for(seconds: float):
	_aim_timer = maxf(_aim_timer, seconds)

# One-shot clip over the current state (rifle_fire, grenade_throw, stab, hit)
func play_action(clip: String, speed: float = 1.0):
	if _dead or _player == null or not _player.has_animation(clip): return
	_oneshot = clip
	_oneshot_left = _player.get_animation(clip).length / speed
	_player.speed_scale = speed
	_player.play(clip, 0.1)
	_player.seek(0.0, true)

# Hit reaction (keeps the old name: callers "flash" the figure when it's hurt)
func flash(_color: Color = Color.RED):
	if _oneshot != "rifle_fire" and _oneshot != "grenade_throw":
		play_action("hit")

func die():
	if _dead or _player == null: return
	_dead = true
	_player.speed_scale = 1.0
	_player.play("death", 0.15)

func _play(stream: AudioStream, volume_db: float):
	_audio.stream = stream
	_audio.bus = sound_bus
	_audio.volume_db = volume_db
	_audio.pitch_scale = randf_range(0.88, 1.12)
	_audio.play()

func _process(delta: float):
	if _player == null or delta <= 0.0: return
	# Smoothed velocity: frames can outnumber physics ticks (120 Hz screens, movie capture), and a
	# frame without a tick would read as standing still and flicker the clip.
	_vel = _vel.lerp((global_position - _last_pos) / delta, minf(1.0, delta * 12.0))
	_last_pos = global_position
	var speed := Vector2(_vel.x, _vel.z).length()
	var climbing := absf(_vel.y) > 0.4 and absf(_vel.y) > speed
	if _look == "soldier":
		var cam := get_viewport().get_camera_3d()
		_player.active = cam == null or cam.global_position.distance_to(global_position) < ANIMATE_WITHIN
	var yaw := global_rotation.y
	var turn := wrapf(yaw - _last_yaw, -PI, PI) / delta
	_last_yaw = yaw
	_lean = lerpf(_lean, 0.0 if _dead or crawling else clampf(-turn * speed * LEAN_PER_TURN, -MAX_LEAN, MAX_LEAN), minf(1.0, delta * 8.0))
	_model.rotation.z = _lean
	_aim_timer = maxf(0.0, _aim_timer - delta)
	var aim := aiming or _aim_timer > 0.0
	_update_props(aim)
	if _dead: return

	# Footsteps by distance walked; digging thuds once per swing
	if speed > 0.4 and not climbing:
		_stride_left -= speed * delta
		if _stride_left <= 0.0:
			_stride_left = STRIDE * (0.7 if crouching else 1.0)
			_play(FOOTSTEP, step_volume_db - (8.0 if crouching else 0.0))
	if action == "dig" and not aim:
		_dig_timer -= delta
		if _dig_timer <= 0.0:
			_dig_timer = _player.get_animation("dig").length if _player.has_animation("dig") else 1.0
			_play(DIG_ROCK if dig_hard else DIG_SOFT, -6.0)

	if _oneshot_left > 0.0:
		_oneshot_left -= delta
		return  # let the one-shot finish
	_oneshot = ""
	var clip := _choose(speed, climbing, aim)
	_player.speed_scale = clampf(speed / CLIP_SPEED[clip], MIN_PLAYBACK, MAX_PLAYBACK) if CLIP_SPEED.has(clip) else 1.0
	if clip == "crawl" and speed < 0.2 and _player.current_animation == "crawl" and _player.current_animation_position > BLEND:
		_player.speed_scale = 0.0  # no prone idle clip: hold the crawl pose (after the blend into it — a frozen blend stays half-standing)
	if _player.current_animation != clip and _player.has_animation(clip):
		_player.play(clip)

func _choose(speed: float, climbing: bool, aim: bool) -> String:
	if climbing or action == "climb": return "climb"
	if action == "dig" and not aim: return "dig"
	if aim: return "rifle_aim"
	if crawling: return "crawl"
	if crouching:
		return "crouch_walk" if speed > 0.2 else "crouch_idle"
	if armed:
		if speed < 0.2: return "rifle_idle"
		var running := _player.current_animation == "rifle_run"
		return "rifle_run" if speed > (WALK_BELOW if running else RUN_ABOVE) else "rifle_walk"
	return "walk" if speed > 0.2 else "idle"

# --- Props ---

func _bone_rest(bone: String) -> Transform3D:
	return _skeleton.get_bone_global_rest(_skeleton.find_bone(bone))

# Parents `node` to `bone` so that, in the rest pose, it sits at `rest_xform` (skeleton space)
func _attach(bone: String, node: Node3D, rest_xform: Transform3D):
	var attach := BoneAttachment3D.new()
	attach.bone_name = bone
	_skeleton.add_child(attach)
	attach.add_child(node)
	node.transform = _bone_rest(bone).affine_inverse() * rest_xform

func _add_props():
	var head := _bone_rest("mixamorig_Head").origin
	var held_parent := Node3D.new()  # props in the hands are placed every frame (two-handed grip)
	add_child(held_parent)
	if _look == "guerrilla":
		_hat = _non_la()
		_attach("mixamorig_Head", _hat, Transform3D(Basis(), head + Vector3(0, 0.2, 0.01)))
		# SKS across the back: stock by the right hip, muzzle over the left shoulder
		var hip := _bone_rest("mixamorig_RightUpLeg").origin
		var shoulder := _bone_rest("mixamorig_LeftShoulder").origin
		var bottom := hip + Vector3(-0.06, -0.05, -0.17)
		var top := shoulder + Vector3(0.1, 0.32, -0.16)
		_rifle_length = bottom.distance_to(top)
		_slung = _rifle()
		_attach("mixamorig_Spine2", _slung, Transform3D(_along(top - bottom, Vector3.BACK), bottom))
		_hoe = _cuoc()
		held_parent.add_child(_hoe)
		_hoe.visible = false
	_held = _rifle()
	held_parent.add_child(_held)

func _update_props(aim: bool):
	var in_hands := armed or aim
	if _slung:
		_slung.visible = not in_hands
	_held.visible = in_hands and not _dead
	var digging := action == "dig" and not aim and not _dead
	if _hoe:
		_hoe.visible = digging
	if not (in_hands or digging) or _hand_r == -1: return
	# Two-handed grip: the prop runs from the right hand through the left hand
	var to_world := _skeleton.global_transform
	var r := to_world * _skeleton.get_bone_global_pose(_hand_r).origin
	var l := to_world * _skeleton.get_bone_global_pose(_hand_l).origin
	var dir := l - r
	if dir.length() < 0.12:  # hands too close to define a direction: point forward
		dir = global_transform.basis.z
	if digging:
		_hoe.global_transform = Transform3D(_along(dir, Vector3.UP), r - dir.normalized() * 0.1)
	else:
		var basis := _along(dir, -Vector3.UP)
		_held.global_transform = Transform3D(basis, r - basis.y * (0.42 * _rifle_length))

# Basis whose +Y runs along `forward`, with +Z towards `hint` (made perpendicular)
static func _along(forward: Vector3, hint: Vector3) -> Basis:
	var y := forward.normalized()
	var z := hint - y * hint.dot(y)
	if z.length() < 0.01:
		z = Vector3.FORWARD - y * Vector3.FORWARD.dot(y)
	z = z.normalized()
	return Basis(y.cross(z), y, z)

func _material(color: Color, roughness: float = 0.8, metallic: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	return m

func _box(parent: Node3D, size: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = material
	mi.position = at
	parent.add_child(mi)
	return mi

# SKS: butt at the origin, barrel along +Y, trigger guard towards +Z
# The rifle in the hands and across the back follows the carried gun
func set_gun(kind: int):
	if kind == _gun or _held == null: return
	_gun = kind
	var parent := _held.get_parent()
	_held.queue_free()
	_held = _rifle()
	parent.add_child(_held)
	if _slung:
		var at := _slung.transform
		var holder := _slung.get_parent()
		_slung.queue_free()
		_slung = _rifle()
		holder.add_child(_slung)
		_slung.transform = at

func _rifle() -> Node3D:
	if _gun == Constants.WeaponType.AK: return _ak()
	if _gun == Constants.WeaponType.MOSIN: return _mosin()
	var root := Node3D.new()
	var wood := _material(Color(0.33, 0.2, 0.1), 0.6)
	var metal := _material(Color(0.13, 0.13, 0.14), 0.45, 0.6)
	var length := _rifle_length
	_box(root, Vector3(0.045, 0.24, 0.075), Vector3(0, 0.12 * length, 0), wood)        # butt stock
	_box(root, Vector3(0.035, 0.16, 0.05), Vector3(0, 0.3 * length, 0), wood)          # wrist
	_box(root, Vector3(0.04, 0.16, 0.055), Vector3(0, 0.42 * length, 0), metal)        # receiver
	_box(root, Vector3(0.02, 0.05, 0.03), Vector3(0, 0.42 * length, 0.035), metal)     # trigger guard
	_box(root, Vector3(0.022, 0.07, 0.035), Vector3(0, 0.47 * length, 0.045), metal)   # magazine
	_box(root, Vector3(0.04, 0.22, 0.045), Vector3(0, 0.6 * length, 0), wood)          # handguard
	_box(root, Vector3(0.018, 0.32, 0.018), Vector3(0, 0.86 * length, 0), metal)       # barrel
	_box(root, Vector3(0.012, 0.22, 0.012), Vector3(0, 0.8 * length, 0.025), metal)    # folded bayonet
	return root

# AK-47: short, pistol grip, curved magazine, gas tube over the barrel
func _ak() -> Node3D:
	var root := Node3D.new()
	var wood := _material(Color(0.42, 0.22, 0.1), 0.55)
	var metal := _material(Color(0.1, 0.1, 0.11), 0.4, 0.7)
	var length := _rifle_length
	_box(root, Vector3(0.04, 0.22, 0.07), Vector3(0, 0.13 * length, 0.01), wood)       # stock
	_box(root, Vector3(0.042, 0.2, 0.05), Vector3(0, 0.38 * length, 0), metal)          # receiver
	_box(root, Vector3(0.025, 0.06, 0.035), Vector3(0, 0.33 * length, 0.05), wood)      # pistol grip
	var mag1 := _box(root, Vector3(0.024, 0.08, 0.035), Vector3(0, 0.44 * length, 0.055), metal)
	var mag2 := _box(root, Vector3(0.024, 0.08, 0.035), Vector3(0, 0.48 * length, 0.1), metal)
	mag1.rotation.x = 0.25  # the curve of the 30-round magazine
	mag2.rotation.x = 0.6
	_box(root, Vector3(0.04, 0.16, 0.05), Vector3(0, 0.56 * length, 0), wood)           # handguard
	_box(root, Vector3(0.016, 0.26, 0.016), Vector3(0, 0.74 * length, 0), metal)        # barrel
	_box(root, Vector3(0.014, 0.18, 0.014), Vector3(0, 0.66 * length, -0.025), metal)   # gas tube
	return root

# Mosin-Nagant sniper: long full-wood stock, bent bolt handle, PU scope on top
func _mosin() -> Node3D:
	var root := Node3D.new()
	var wood := _material(Color(0.3, 0.17, 0.08), 0.6)
	var metal := _material(Color(0.12, 0.12, 0.13), 0.45, 0.6)
	var length := _rifle_length
	_box(root, Vector3(0.045, 0.26, 0.075), Vector3(0, 0.12 * length, 0), wood)         # butt
	_box(root, Vector3(0.04, 0.5, 0.05), Vector3(0, 0.5 * length, 0), wood)             # long fore-stock
	_box(root, Vector3(0.04, 0.12, 0.05), Vector3(0, 0.38 * length, -0.02), metal)      # receiver
	_box(root, Vector3(0.06, 0.012, 0.012), Vector3(0.04, 0.38 * length, -0.03), metal)  # bolt handle
	_box(root, Vector3(0.016, 0.3, 0.016), Vector3(0, 0.95 * length, 0), metal)         # barrel
	_box(root, Vector3(0.03, 0.2, 0.03), Vector3(0, 0.42 * length, -0.07), metal)       # scope tube
	_box(root, Vector3(0.012, 0.03, 0.04), Vector3(0, 0.42 * length, -0.045), metal)    # scope mount
	return root

func _non_la() -> Node3D:
	var mi := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.27
	cone.height = 0.19
	cone.radial_segments = 20
	mi.mesh = cone
	var straw := _material(Color(0.82, 0.71, 0.48), 0.9)
	straw.cull_mode = BaseMaterial3D.CULL_DISABLED  # the underside shows when looking up
	mi.material_override = straw
	return mi

# Cuốc: handle along +Y, blade at the far end
func _cuoc() -> Node3D:
	var root := Node3D.new()
	var handle := MeshInstance3D.new()
	var shaft := CylinderMesh.new()
	shaft.top_radius = 0.017
	shaft.bottom_radius = 0.017
	shaft.height = 0.95
	shaft.radial_segments = 8
	handle.mesh = shaft
	handle.material_override = _material(Color(0.42, 0.3, 0.18))
	handle.position = Vector3(0, 0.47, 0)
	root.add_child(handle)
	_box(root, Vector3(0.18, 0.04, 0.2), Vector3(0, 0.95, 0.09), _material(Color(0.25, 0.24, 0.23), 0.5, 0.6))
	return root
