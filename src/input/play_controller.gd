class_name PlayController
extends Node3D

# Play mode: this node is the camera's yaw pivot following the controlled character; its SpringArm3D
# child pitches and pulls the camera in when walls are close (tight tunnels → camera hugs the back).
# Left half of the screen = virtual joystick, right half = drag to look. WASD/Space/C for desktop testing.

const JOY_RADIUS: float = 90.0
const LOOK_SENSITIVITY: float = 0.006
const CAMERA_HEIGHT: float = 1.5
const CROUCH_CAMERA_HEIGHT: float = 1.0
# Crawling: the body lies ~0.4 m high right under a level camera — drop the pivot to its back and tilt
# the view down a little more (added to the player's pitch, so looking around still works).
const CRAWL_CAMERA_HEIGHT: float = 0.5
const CRAWL_PITCH_OFFSET: float = -0.22
const CRAWL_ARM: float = 1.5
const CRAWL_OFFSET: float = 0.5  # camera to the right: the prone body sits left of centre, not over the tunnel ahead
# Climbing a shaft / over its lip: the camera swings up the shaft and looks down it — the only open
# space there (a level arm would end inside the 2 m shaft's walls).
const SHAFT_PITCH: float = -1.15
const SHAFT_ARM: float = 2.2
const SHAFT_BLEND_SPEED: float = 3.0   # per second
const TUNNEL_CAMERA_HEIGHT: float = 1.2  # 2 m ceiling: a lower pivot leaves the pitched-up arm room under it
# Surface: wide over-the-shoulder view. Tunnels (2 m): short arm, nearly centred — h_offset isn't collision-checked,
# so a big shoulder offset pushes the camera into the tunnel wall.
const ARM_SURFACE: float = 2.6
const ARM_TUNNEL: float = 1.7
const OFFSET_SURFACE: float = 0.75
const OFFSET_TUNNEL: float = 0.25
const NOISE_WALK: float = 35.0
const NOISE_CROUCH: float = 12.0
const NOISE_CLIMB: float = 20.0
const NOISE_DIG: float = 30.0
const NOISE_LAMP_ON_SURFACE: float = 25.0
const EXPOSURE_PER_NOISE_SECOND: float = 0.004  # on the surface at night; ×3 in daylight
const UNDERGROUND_DEPTH_FOR_DARK: float = 1.5     # metres below ground until the sky light is fully gone

var character: GameCharacter
var survival: SurvivalManager
var cycle: DayNightCycle
var lamp_on: bool = true
var noise_level: float = 0.0
var climb_button_held: bool = false
var dig_button_held: bool = false
# Scope (SKS): the camera moves into the eye and zooms; the body is hidden behind the ScopeOverlay
const SCOPE_FOV: float = 22.0
const SCOPE_BLEND_SPEED: float = 6.0   # per second (~0.2 s in, smoothstepped)
const SCOPE_EYE_HEIGHT: float = 1.55
const SCOPE_CROUCH_EYE_HEIGHT: float = 1.0
var scoped: bool = false
var scope_fov: float = SCOPE_FOV   # per weapon (set by GameWorld)
var scope_lens: bool = true       # false: iron sights, zoom without the black lens ring
var _scope_blend: float = 0.0
var _base_fov: float = 70.0
var _crawl_blend: float = 0.0
var _shaft_blend: float = 0.0

var _yaw: float = 0.0
var _pitch: float = -0.3
var _recoil: float = 0.0  # muzzle climb after a shot (radians), eases back
const RECOIL_RETURN: float = 6.0
var _joy_index: int = -1
var _joy_origin: Vector2 = Vector2.ZERO
var _joy_vector: Vector2 = Vector2.ZERO
var _look_index: int = -1
var _exposure_accum: float = 0.0
var _lamp: OmniLight3D
var renderer: WorldRenderer

@onready var spring_arm: SpringArm3D = $SpringArm3D
@onready var camera: Camera3D = $SpringArm3D/Camera3D

func _ready():
	_base_fov = camera.fov
	EventBus.game_paused.connect(release_mouse)
	EventBus.game_over.connect(func(_won): release_mouse())
	set_process(false)
	set_process_unhandled_input(false)

func scope_amount() -> float:
	return smoothstep(0.0, 1.0, _scope_blend)

func is_active() -> bool:
	return character != null

func attach(c: GameCharacter):
	character = c
	c.start_play()
	_lamp = OmniLight3D.new()
	_lamp.light_color = Color(1.0, 0.72, 0.42)  # oil lamp
	_lamp.omni_range = 8.0
	_lamp.light_energy = 1.8
	_lamp.shadow_enabled = not GameManager.low_spec
	_lamp.omni_shadow_mode = OmniLight3D.SHADOW_DUAL_PARABOLOID  # 2 shadow renders instead of 6
	_lamp.position = Vector3(0.3, 1.2, 0.3)
	_lamp.visible = lamp_on
	c.add_child(_lamp)
	c.name_label.visible = false
	spring_arm.clear_excluded_objects()
	spring_arm.add_excluded_object(c.get_rid())
	_yaw = c.rotation.y + PI  # camera behind the character's facing
	_follow(0.0)
	camera.current = true
	set_process(true)
	set_process_unhandled_input(true)

# Returns false if the character can't leave play mode here (not inside a dug cell).
# force = the character died: release without snapping back to a cell.
func detach(force: bool = false) -> bool:
	if character == null: return false
	if force:
		character.is_player_controlled = false
	elif not character.end_play():
		return false
	release_mouse()
	_lamp.queue_free()
	character.name_label.visible = true
	character.body_mesh.visible = true
	character = null
	_joy_index = -1
	_look_index = -1
	_joy_vector = Vector2.ZERO
	scoped = false
	_scope_blend = 0.0
	camera.fov = _base_fov
	noise_level = 0.0
	if cycle: cycle.underground_blend = 0.0
	if renderer: renderer.set_focus_layer(-1)
	set_process(false)
	set_process_unhandled_input(false)
	return true

func set_lamp(on: bool):
	lamp_on = on
	if _lamp: _lamp.visible = on

func get_joystick() -> Dictionary:
	return { "active": _joy_index != -1, "origin": _joy_origin, "vector": _joy_vector }

# Desktop: the first left click captures the mouse; then motion looks, the left button fires (hold = automatic),
# the right button scopes, the wheel switches weapon, Esc lets go. The touch events Godot emulates from the
# mouse are ignored meanwhile. Phones never capture.
signal fire_changed(down: bool)
signal weapon_scrolled
const MOUSE_SENSITIVITY: float = 0.0025
var mouse_look: bool = false

func release_mouse():
	if mouse_look and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if mouse_look: fire_changed.emit(false)
	mouse_look = false

func _mouse_event(event: InputEvent) -> bool:
	if not mouse_look:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and not OS.has_feature("mobile") \
				and get_viewport().get_visible_rect().has_point(event.position) and not _over_hud(event.position):
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			mouse_look = true
			return true
		return false
	if event is InputEventMouseMotion:
		var sens := MOUSE_SENSITIVITY * float(GameManager.settings["mouse_sens"]) * camera.fov / _base_fov
		_yaw -= event.relative.x * sens
		_pitch = clampf(_pitch - event.relative.y * sens, -1.2, 0.5)
	elif event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_LEFT: fire_changed.emit(event.pressed)
			MOUSE_BUTTON_RIGHT: if event.pressed: scoped = not scoped
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN: if event.pressed: weapon_scrolled.emit()
	elif event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE:
		release_mouse()
	return event is InputEventMouse or event is InputEventScreenTouch or event is InputEventScreenDrag

# A click on a HUD button is a button press, not a capture
func _over_hud(pos: Vector2) -> bool:
	var hovered := get_viewport().gui_get_hovered_control()
	return hovered is BaseButton or (hovered != null and hovered.mouse_filter == Control.MOUSE_FILTER_STOP)

func _unhandled_input(event: InputEvent):
	if _mouse_event(event): return
	var half := get_viewport().get_visible_rect().size.x * 0.5
	if event is InputEventScreenTouch:
		if event.pressed:
			if event.position.x < half and _joy_index == -1:
				_joy_index = event.index
				_joy_origin = event.position
				_joy_vector = Vector2.ZERO
			elif event.position.x >= half and _look_index == -1:
				_look_index = event.index
		else:
			if event.index == _joy_index:
				_joy_index = -1
				_joy_vector = Vector2.ZERO
			if event.index == _look_index:
				_look_index = -1
	elif event is InputEventScreenDrag:
		if event.index == _joy_index:
			_joy_vector = ((event.position - _joy_origin) / JOY_RADIUS).limit_length(1.0)
		elif event.index == _look_index:
			var sens := LOOK_SENSITIVITY * camera.fov / _base_fov  # zoomed in → finer aim
			_yaw -= event.relative.x * sens
			_pitch = clampf(_pitch - event.relative.y * sens, -1.2, 0.5)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		scoped = not scoped  # (without the mouse captured, e.g. a touch phone with a mouse attached)

func _process(delta: float):
	var input := _joy_vector
	var keys := Vector2(
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
	if keys != Vector2.ZERO:
		input = keys.normalized()
	# Camera-relative: stick up (negative y) = away from the camera
	var dir := Basis(Vector3.UP, _yaw) * Vector3(input.x, 0, input.y)
	character.move_dir = Vector3(dir.x, 0, dir.z).limit_length(1.0)
	character.climb_held = climb_button_held or Input.is_physical_key_pressed(KEY_SPACE)
	character.dig_held = dig_button_held or Input.is_physical_key_pressed(KEY_F)
	character.dig_aim = Basis(Vector3.UP, _yaw) * Vector3(0, 0, -1)
	character.dig_down = _pitch < -0.75
	character.dig_up = _pitch > 0.3  # pitch range is −1.2 … 0.5
	if scoped and (character.is_mantling() or (character.climb_held and character.can_climb()) or character.is_crawling()):
		scoped = false  # hands busy
	character.aim_scoped = scoped
	character.aim_yaw = _yaw + PI  # body faces where the camera looks
	character.body_mesh.aiming = scoped
	_follow(delta)
	_update_noise_and_exposure(delta)

func kick(amount: float):
	_recoil = minf(_recoil + amount, 0.15)

func _follow(delta: float):
	_recoil = lerpf(_recoil, 0.0, minf(1.0, delta * RECOIL_RETURN))
	var under := clampf(-character.global_position.y / UNDERGROUND_DEPTH_FOR_DARK, 0.0, 1.0)
	_crawl_blend = move_toward(_crawl_blend, 1.0 if character.body_mesh.crawling else 0.0, delta * SHAFT_BLEND_SPEED)
	var kc := smoothstep(0.0, 1.0, _crawl_blend)
	var height := CROUCH_CAMERA_HEIGHT if character.crouching else lerpf(CAMERA_HEIGHT, TUNNEL_CAMERA_HEIGHT, under)
	height = lerpf(height, CRAWL_CAMERA_HEIGHT, kc)
	global_position = character.global_position + Vector3(0, height, 0)
	rotation = Vector3(0, _yaw, 0)
	var in_shaft := character.is_mantling() or (character.climb_held and character.can_climb())
	_shaft_blend = move_toward(_shaft_blend, 1.0 if in_shaft else 0.0, delta * SHAFT_BLEND_SPEED)
	var k := smoothstep(0.0, 1.0, _shaft_blend)
	var pitch := _pitch + CRAWL_PITCH_OFFSET * kc + _recoil
	spring_arm.rotation.x = lerpf(pitch, minf(pitch, SHAFT_PITCH), k)
	spring_arm.spring_length = lerpf(lerpf(lerpf(ARM_SURFACE, ARM_TUNNEL, under), CRAWL_ARM, kc), SHAFT_ARM, k)
	camera.h_offset = _clear_offset(lerpf(lerpf(lerpf(OFFSET_SURFACE, OFFSET_TUNNEL, under), CRAWL_OFFSET, kc), 0.0, k))
	# Scope: into the eye, zoomed
	_scope_blend = move_toward(_scope_blend, 1.0 if scoped else 0.0, delta * SCOPE_BLEND_SPEED)
	var ks := scope_amount()
	if ks > 0.0:
		var eye := SCOPE_CROUCH_EYE_HEIGHT if character.crouching else SCOPE_EYE_HEIGHT
		global_position.y = lerpf(global_position.y, character.global_position.y + eye, ks)
		spring_arm.spring_length = lerpf(spring_arm.spring_length, 0.0, ks)
		camera.h_offset = lerpf(camera.h_offset, 0.0, ks)
	camera.fov = lerpf(_base_fov, scope_fov, ks)
	# Tight tunnel pulls the camera in: hide the body so it becomes first-person instead of a wall of capsule
	character.body_mesh.visible = spring_arm.get_hit_length() > 0.9 and ks < 0.5
	if renderer:
		renderer.set_focus_layer(maxi(0, character.cell.y))
	if cycle:
		var depth := -character.global_position.y
		# Starts below 0.5 m: the ground mesh itself dips a few cm, which must not dim the sky
		cycle.underground_blend = clampf((depth - 0.5) / UNDERGROUND_DEPTH_FOR_DARK, 0.0, 1.0)

# h_offset isn't collision-checked by the SpringArm: shorten it where a wall is closer than that sideways
func _clear_offset(want: float) -> float:
	if want <= 0.0: return want
	var from := spring_arm.global_transform * Vector3(0, 0, spring_arm.get_hit_length())
	var to := from + spring_arm.global_basis.x * (want + 0.25)
	var q := PhysicsRayQueryParameters3D.create(from, to, 1, [character.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return want if hit.is_empty() else maxf(0.0, from.distance_to(hit.position) - 0.25)

func _update_noise_and_exposure(delta: float):
	var moving := character.move_dir.length() > 0.1
	noise_level = 0.0
	if moving:
		noise_level = NOISE_CROUCH if character.crouching else NOISE_WALK
	if character.climb_held and character.can_climb():
		noise_level = maxf(noise_level, NOISE_CLIMB)
	if character.body_mesh.action == "dig":
		noise_level = maxf(noise_level, NOISE_DIG)
	if not character.is_on_surface():
		return
	if lamp_on:
		noise_level += NOISE_LAMP_ON_SURFACE
	if survival == null: return
	var daylight_factor := 3.0 if cycle and not cycle.is_night else 1.0
	_exposure_accum += noise_level * EXPOSURE_PER_NOISE_SECOND * daylight_factor * delta
	if _exposure_accum >= 1.0:  # batch small increments (fewer HUD refreshes)
		survival.modify(Constants.Stat.EXPOSURE, _exposure_accum)
		_exposure_accum = 0.0
