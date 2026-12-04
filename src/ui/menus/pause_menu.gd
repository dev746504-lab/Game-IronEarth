class_name PauseMenu
extends Control

# Pause overlay (button, or automatically when the app goes to the background).

signal save_and_quit_pressed
signal settings_pressed

func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0.04, 0.03, 0.02, 0.8)
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var centre := CenterContainer.new()
	add_child(centre)
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 18)
	centre.add_child(box)
	var title := Label.new()
	title.text = "Tạm dừng"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 52)
	title.add_theme_color_override("font_color", Color(0.95, 0.85, 0.6))
	box.add_child(title)
	box.add_child(_button("Chơi tiếp", close))
	box.add_child(_button("Cài đặt", settings_pressed.emit))
	box.add_child(_button("Lưu và về menu", save_and_quit_pressed.emit))

func open():
	visible = true
	get_tree().paused = true
	EventBus.game_paused.emit()  # lets go of a captured mouse

func close():
	visible = false
	get_tree().paused = false

func _button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(360, 72)
	b.add_theme_font_size_override("font_size", 28)
	b.pressed.connect(action)
	return b
