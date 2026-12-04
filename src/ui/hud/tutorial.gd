class_name Tutorial
extends PanelContainer

# First-game walkthrough: one hint at a time at the top of the screen, each moving on when the player
# does the thing (or after a few seconds for the read-only ones). "Bỏ qua bước" skips one; "Tắt hướng dẫn"
# ends it for good (GameManager.settings["tutorial_done"]). Started by Main for a new game from the menu only.

signal finished

var world: Node  # GameWorld
var _steps: Array[Dictionary] = []
var _i: int = -1
var _label: Label
var _age: float = 0.0
var _start_pos: Vector3
var _start_yaw: float = 0.0
var _dug: bool = false

func _ready():
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	offset_top = 126  # under the status line (it can take two lines)
	custom_minimum_size = Vector2(560, 0)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	var box := VBoxContainer.new()
	add_child(box)
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 20)
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_label)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	box.add_child(row)
	for b in [["Bỏ qua bước", _next], ["Tắt hướng dẫn", _finish]]:
		var btn := Button.new()
		btn.text = b[0]
		btn.add_theme_font_size_override("font_size", 16)
		btn.pressed.connect(b[1])
		row.add_child(btn)
	EventBus.cell_dug.connect(func(_p, _s): _dug = true)
	_steps = [
		{ "text": "Chạm nút «Vào vai» (góc dưới bên phải) để tự tay điều khiển một người", "done": func(): return world.play.is_active() },
		{ "text": "Kéo cần bên trái màn hình để đi", "done": func(): return _moved() > 4.0 },
		{ "text": "Vuốt bên phải màn hình để xoay camera", "done": func(): return absf(world.play._yaw - _start_yaw) > 0.8 },
		{ "text": "Bấm nút Ngồi: ngồi trong bụi cỏ thì địch khó thấy bạn", "done": func(): return world.play.character.crouching },
		{ "text": "Nhìn xuống đất rồi giữ nút Đào để đào thêm một cửa hầm", "done": func(): return _dug },
		{ "text": "Bấm nút Ngắm để dùng ống ngắm, nút hình viên đạn để bắn", "done": func(): return world.play.scoped },
		{ "text": "Nút Giao việc: giao canh gác, trinh sát hay hậu cần cho đồng đội — họ tự làm, không đi theo bạn", "seconds": 9.0 },
		{ "text": "Bản đồ nhỏ góc trái: chạm để phóng to. Sống sót 15 ngày, hoặc chiếm cả 3 cứ điểm địch để thắng. Chúc may mắn!", "seconds": 10.0 },
	]
	_next()

func _moved() -> float:
	return Vector2(world.play.character.global_position.x - _start_pos.x, world.play.character.global_position.z - _start_pos.z).length()

func _next():
	_i += 1
	_age = 0.0
	if _i >= _steps.size():
		_finish()
		return
	if world.play.is_active():
		_start_pos = world.play.character.global_position
		_start_yaw = world.play._yaw
	_label.text = "Hướng dẫn %d/%d — %s" % [_i + 1, _steps.size(), _steps[_i]["text"]]

func _process(delta: float):
	if _i < 0 or _i >= _steps.size(): return
	_age += delta
	var step: Dictionary = _steps[_i]
	if step.has("seconds"):
		if _age > step["seconds"]: _next()
	elif _age > 0.5 and (_i == 0 or world.play.is_active()) and step["done"].call():
		_next()

func _finish():
	GameManager.settings["tutorial_done"] = true
	GameManager.save_settings()
	finished.emit()
	queue_free()
