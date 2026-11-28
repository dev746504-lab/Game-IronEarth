class_name TouchInput
extends Node

# Command-mode taps: turns a screen tap into the grid cell on the currently viewed layer.

signal cell_tapped(cell: Vector3i)
signal cell_long_pressed(cell: Vector3i)

const LONG_PRESS_DURATION: float = 0.5
const TAP_MAX_DISTANCE: float = 10.0

var view_layer: int = 0  # set by GameWorld when the cutaway layer changes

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

	var cell := screen_to_cell(event.position)
	if cell == WorldGrid.INVALID_CELL: return
	if Time.get_ticks_msec() / 1000.0 - _press_start_time >= LONG_PRESS_DURATION:
		cell_long_pressed.emit(cell)
	else:
		cell_tapped.emit(cell)

# Intersects the tap ray with the top face of the viewed layer (no physics needed).
func screen_to_cell(screen_pos: Vector2) -> Vector3i:
	var cam := get_viewport().get_camera_3d()
	var plane := Plane(Vector3.UP, -view_layer * Constants.CELL_SIZE)
	var hit = plane.intersects_ray(cam.project_ray_origin(screen_pos), cam.project_ray_normal(screen_pos))
	if hit == null: return WorldGrid.INVALID_CELL
	var c := Constants.CELL_SIZE
	return Vector3i(floori(hit.x / c), view_layer, floori(hit.z / c))
