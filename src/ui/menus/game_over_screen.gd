class_name GameOverScreen
extends Control

# Win/lose overlay. Shown while the game is paused, so it processes regardless of pause.

signal restart_pressed
signal menu_pressed

var title: Label
var subtitle: Label
var details: Label
var score_label: Label

# Score: 100 a day survived, 25 a soldier, 300 a stronghold, 200 a survivor, +500 for winning; × the difficulty
static func score(won: bool, days: int, kills: int, camps: int, survivors: int) -> int:
	var raw := days * 100 + kills * 25 + camps * 300 + survivors * 200 + (500 if won else 0)
	return roundi(raw * float(Difficulty.current()["score"]))

func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)  # created in code: fill the screen explicitly
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0.04, 0.03, 0.02, 0.85)
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var centre := CenterContainer.new()
	add_child(centre)
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 18)
	box.custom_minimum_size = Vector2(760, 0)
	centre.add_child(box)
	title = _label(56, Color(0.95, 0.85, 0.6))
	subtitle = _label(26, Color(0.9, 0.88, 0.82))
	score_label = _label(30, Color(1.0, 0.9, 0.55))
	details = _label(22, Color(0.8, 0.78, 0.72))
	details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(title)
	box.add_child(subtitle)
	box.add_child(score_label)
	box.add_child(details)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 24)
	box.add_child(buttons)
	buttons.add_child(_button("Chơi lại", restart_pressed.emit))
	buttons.add_child(_button("Về menu", menu_pressed.emit))

# stats: kills, camps (taken, of EnemyCamps.CAMPS)
func show_result(won: bool, day: int, survivors: Array[String], fallen: Array[Dictionary], stats: Dictionary = {}):
	title.text = "Chiến thắng" if won else "Thất bại"
	if won:
		subtitle.text = "Tổ du kích đã trụ vững %d ngày càn quét" % Constants.MAX_DAYS_MVP
	else:
		subtitle.text = "Cả tổ đã hy sinh vào ngày %d" % day
	var lines: PackedStringArray = []
	if not stats.is_empty():
		var points := score(won, day, stats["kills"], stats["camps"], survivors.size())
		var best: int = int(GameManager.settings["best_score"])
		score_label.text = "Điểm: %d" % points + ("   —   KỶ LỤC MỚI!" if points > best else "   (kỷ lục: %d)" % best)
		if points > best:
			GameManager.settings["best_score"] = points
			GameManager.save_settings()
		lines.append("%d ngày · hạ %d lính · chiếm %d/%d cứ điểm · độ khó %s" % [day, stats["kills"], stats["camps"], EnemyCamps.CAMPS.size(), Difficulty.current()["name"]])
	if not survivors.is_empty():
		lines.append("Còn sống: " + ", ".join(survivors))
	if fallen.is_empty():
		lines.append("Không ai hy sinh.")
	else:
		lines.append("Đã hy sinh:")
		for f in fallen:
			lines.append("%s — ngày %d — %s" % [f["name"], f["day"], f["cause"]])
	details.text = "\n".join(lines)
	visible = true

func _label(size: int, color: Color) -> Label:
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l

func _button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(220, 72)
	b.add_theme_font_size_override("font_size", 28)
	b.pressed.connect(action)
	return b
