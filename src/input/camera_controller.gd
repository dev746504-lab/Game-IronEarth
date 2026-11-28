class_name CameraController
extends Camera2D

const MIN_ZOOM: float = 0.5
const MAX_ZOOM: float = 3.0

var _touch_points: Dictionary = {}  # finger_index -> position
var _last_pinch_distance: float = 0.0

func _ready():
	zoom = Vector2(2.0, 2.0)  # Start zoomed in
	# Center on initial tunnel area
	position = Vector2(
		Constants.GRID_WIDTH * Constants.TILE_SIZE / 2.0,
		(Constants.SURFACE_Y + 5) * Constants.TILE_SIZE
	)
	_clamp_position.call_deferred()  # viewport size is final after the first frame setup

func _unhandled_input(event: InputEvent):
	if event is InputEventScreenTouch:
		_handle_touch(event)
	elif event is InputEventScreenDrag:
		_handle_drag(event)

func _handle_touch(event: InputEventScreenTouch):
	if event.pressed:
		_touch_points[event.index] = event.position
	else:
		_touch_points.erase(event.index)

	if _touch_points.size() == 2:
		var points = _touch_points.values()
		_last_pinch_distance = points[0].distance_to(points[1])

func _handle_drag(event: InputEventScreenDrag):
	_touch_points[event.index] = event.position

	if _touch_points.size() == 1:
		# Pan
		position -= event.relative / zoom
		_clamp_position()
	elif _touch_points.size() == 2:
		# Pinch zoom
		var points = _touch_points.values()
		var current_distance = points[0].distance_to(points[1])
		if _last_pinch_distance > 0:
			zoom *= current_distance / _last_pinch_distance
			zoom = zoom.clamp(Vector2(MIN_ZOOM, MIN_ZOOM), Vector2(MAX_ZOOM, MAX_ZOOM))
			_clamp_position()
		_last_pinch_distance = current_distance

func _clamp_position():
	var half_view = get_viewport_rect().size / zoom / 2.0
	var world_size = Vector2(
		Constants.GRID_WIDTH * Constants.TILE_SIZE,
		Constants.GRID_HEIGHT * Constants.TILE_SIZE
	)
	# When zoomed out past the world size, max() keeps min <= max so clamp stays valid
	position = position.clamp(half_view, (world_size - half_view).max(half_view))
