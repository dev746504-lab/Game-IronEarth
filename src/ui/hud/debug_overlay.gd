class_name DebugOverlay
extends CanvasLayer

# Debug builds only: FPS, draw calls, primitives — for measuring on real devices.

var _label: Label

func _ready():
	layer = 0  # under the UI layer: the big map and menus cover it
	_label = Label.new()
	_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_label.offset_left = 16  # bottom-left corner, under the joystick area: no buttons there
	_label.offset_top = -24
	_label.add_theme_font_size_override("font_size", 13)
	_label.modulate = Color(1, 1, 1, 0.6)
	_label.add_theme_constant_override("outline_size", 4)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)
	SafeArea.apply(self)

var _log_timer: float = 0.0

func _process(delta: float):
	# Also log it on mobile, where there is no terminal to watch
	_log_timer += delta
	if OS.has_feature("mobile") and _log_timer > 5.0:
		_log_timer = 0.0
		print("PERF ", _label.text, " · process %.0f ms · physics %.0f ms" % [
			Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
			Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0])
	_label.text = "%d fps · %d draws · %dk tris" % [
		Engine.get_frames_per_second(),
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000]
