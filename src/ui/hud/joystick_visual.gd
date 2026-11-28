class_name JoystickVisual
extends Control

# Draws the virtual joystick where the thumb went down (input itself is read by PlayController).

var controller: PlayController

func _process(_delta: float):
	queue_redraw()

func _draw():
	if controller == null: return
	var joy := controller.get_joystick()
	var r := PlayController.JOY_RADIUS
	if not joy["active"]:
		draw_arc(Vector2(150, size.y - 150), r, 0, TAU, 48, Color(1, 1, 1, 0.15), 3.0)  # hint
		return
	var origin: Vector2 = joy["origin"]
	draw_circle(origin, r, Color(1, 1, 1, 0.08))
	draw_arc(origin, r, 0, TAU, 48, Color(1, 1, 1, 0.3), 3.0)
	draw_circle(origin + joy["vector"] * r, 34.0, Color(1, 1, 1, 0.35))
