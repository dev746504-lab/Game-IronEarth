class_name DebugOverlay
extends CanvasLayer

# Debug builds only: FPS, draw calls, primitives — for measuring on real devices.

var _label: Label

func _ready():
	layer = 50
	_label = Label.new()
	_label.position = Vector2(110, 16)
	_label.add_theme_font_size_override("font_size", 16)
	_label.add_theme_constant_override("outline_size", 4)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)

func _process(_delta: float):
	_label.text = "%d fps · %d draws · %dk tris" % [
		Engine.get_frames_per_second(),
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000]
