class_name TouchInput
extends Node

signal tile_tapped(grid_pos: Vector2i)
signal tile_long_pressed(grid_pos: Vector2i)
# character_tapped is added in Phase 2 together with GameCharacter

const LONG_PRESS_DURATION: float = 0.5
const TAP_MAX_DISTANCE: float = 10.0

var _press_start_time: float = 0.0
var _press_position: Vector2 = Vector2.ZERO
var _is_pressing: bool = false

func _unhandled_input(event: InputEvent):
	if not event is InputEventScreenTouch: return
	if event.index != 0:
		_is_pressing = false  # a second finger means pinch, not a tap
		return
	if event.pressed:
		_press_start_time = Time.get_ticks_msec() / 1000.0
		_press_position = event.position
		_is_pressing = true
		return
	if not _is_pressing: return
	_is_pressing = false
	if event.position.distance_to(_press_position) >= TAP_MAX_DISTANCE: return  # it was a pan

	var grid_pos = screen_to_grid(event.position)
	if Time.get_ticks_msec() / 1000.0 - _press_start_time >= LONG_PRESS_DURATION:
		tile_long_pressed.emit(grid_pos)
	else:
		tile_tapped.emit(grid_pos)

func screen_to_grid(screen_pos: Vector2) -> Vector2i:
	var world_pos = get_viewport().get_canvas_transform().affine_inverse() * screen_pos
	return Vector2i((world_pos / Constants.TILE_SIZE).floor())
