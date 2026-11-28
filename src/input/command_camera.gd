class_name CommandCamera
extends Node3D

# Pivot looking down at the focused layer; child Camera3D sits `distance` metres back along the pivot's +Z.

const MIN_DISTANCE: float = 8.0
const MAX_DISTANCE: float = 70.0
const PITCH_DEGREES: float = -55.0
const PAN_FACTOR: float = 0.0025   # metres moved per pixel dragged, per metre of distance
const WHEEL_ZOOM_STEP: float = 1.1 # desktop testing only

var distance: float = 18.0
var _touch_points: Dictionary = {}  # finger_index -> position
var _last_pinch_distance: float = 0.0

@onready var camera: Camera3D = $Camera3D

func _ready():
	rotation_degrees.x = PITCH_DEGREES
	position = Vector3(Constants.GRID_WIDTH, 0, Constants.GRID_LENGTH) * Constants.CELL_SIZE / 2.0
	_apply_distance()

func set_focus_layer(layer: int):
	position.y = -layer * Constants.CELL_SIZE

func _unhandled_input(event: InputEvent):
	if event is InputEventScreenTouch:
		if event.pressed:
			_touch_points[event.index] = event.position
		else:
			_touch_points.erase(event.index)
		if _touch_points.size() == 2:
			var points = _touch_points.values()
			_last_pinch_distance = points[0].distance_to(points[1])
	elif event is InputEventScreenDrag:
		_touch_points[event.index] = event.position
		if _touch_points.size() == 1:
			# Pan: content follows the finger
			position.x -= event.relative.x * distance * PAN_FACTOR
			position.z -= event.relative.y * distance * PAN_FACTOR
			_clamp_position()
		elif _touch_points.size() == 2:
			var points = _touch_points.values()
			var current: float = points[0].distance_to(points[1])
			if _last_pinch_distance > 0:
				distance *= _last_pinch_distance / current
				_apply_distance()
			_last_pinch_distance = current
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			distance /= WHEEL_ZOOM_STEP
			_apply_distance()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			distance *= WHEEL_ZOOM_STEP
			_apply_distance()

func _apply_distance():
	distance = clampf(distance, MIN_DISTANCE, MAX_DISTANCE)
	camera.position = Vector3(0, 0, distance)

func _clamp_position():
	position.x = clampf(position.x, 0.0, Constants.GRID_WIDTH * Constants.CELL_SIZE)
	position.z = clampf(position.z, 0.0, Constants.GRID_LENGTH * Constants.CELL_SIZE)
