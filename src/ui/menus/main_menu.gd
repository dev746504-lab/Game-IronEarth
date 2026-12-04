class_name MainMenu
extends Control

var settings_menu: SettingsMenu
var zone_panel: Control
var _music: AudioStreamPlayer

# Title screen: Chơi mới / Tiếp tục (enabled by Main when a save exists) / Tưởng niệm.

signal new_game_pressed
signal continue_pressed

const BACKGROUND := "res://assets/ui/menu_bg.jpg"  # an in-game frame: two guerrillas against the evening sun

var continue_button: Button
var memorial_panel: Control
var memorial_list: Label

func _ready():
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := TextureRect.new()
	bg.texture = load(BACKGROUND)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var shade := TextureRect.new()  # dark on the left, where the menu sits; the scene shows on the right
	var grad := GradientTexture2D.new()
	grad.gradient = Gradient.new()
	grad.gradient.set_color(0, Color(0.03, 0.02, 0.01, 0.92))
	grad.gradient.set_color(1, Color(0.03, 0.02, 0.01, 0.0))
	grad.gradient.set_offset(0, 0.3)
	grad.fill_to = Vector2(1, 0)
	shade.texture = grad
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)

	var box := VBoxContainer.new()
	box.anchor_top = 0.5
	box.anchor_bottom = 0.5
	box.offset_left = 96
	box.offset_top = -280
	box.offset_right = 96 + 420
	box.offset_bottom = 280
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 12)
	add_child(box)
	box.add_child(_label("Địa Đạo", 84, Color(0.95, 0.82, 0.55)))
	box.add_child(_label("Iron Earth", 34, Color(0.85, 0.8, 0.7)))
	box.add_child(_label("Một tổ du kích. Một mạng địa đạo. %d ngày càn quét." % Constants.MAX_DAYS_MVP, 18, Color(0.75, 0.72, 0.66)))
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 14)
	box.add_child(spacer)
	box.add_child(_button("Chơi mới", show_zones))
	continue_button = _button("Tiếp tục", continue_pressed.emit)
	continue_button.disabled = true
	box.add_child(continue_button)
	box.add_child(_button("Tưởng niệm", show_memorial))
	settings_menu = SettingsMenu.new()
	box.add_child(_button("Cài đặt", func(): settings_menu.open()))
	_build_memorial_panel()
	add_child(settings_menu)  # last: drawn over the menu
	_music = AudioStreamPlayer.new()  # the calm theme, only while the menu shows
	_music.stream = load("res://assets/audio/sfx/music_theme.wav")
	_music.stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	_music.stream.loop_end = _music.stream.data.size() / 2
	_music.volume_db = -12.0
	_music.bus = GameAudio.MUSIC_BUS
	add_child(_music)
	visibility_changed.connect(func(): if is_visible_in_tree(): _music.play() else: _music.stop())
	if is_visible_in_tree(): _music.play()

# "Chơi mới" → choose the battle zone (đặc khu)
func show_zones():
	if zone_panel: zone_panel.queue_free()
	zone_panel = Control.new()
	zone_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(zone_panel)
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.02, 0.02, 0.95)
	zone_panel.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 100
	box.offset_right = -100
	box.offset_top = 24
	box.offset_bottom = -16
	box.add_theme_constant_override("separation", 12)
	zone_panel.add_child(box)
	box.add_child(_label("Chọn đặc khu", 42, Color(0.95, 0.82, 0.55)))
	var level_row := HBoxContainer.new()  # Dễ / Thường / Khó
	level_row.add_theme_constant_override("separation", 10)
	box.add_child(level_row)
	var level_label := Label.new()
	level_label.text = "Độ khó:"
	level_label.add_theme_font_size_override("font_size", 24)
	level_row.add_child(level_label)
	var level_group := ButtonGroup.new()
	for key in Difficulty.ORDER:
		var lb := Button.new()
		lb.text = Difficulty.LEVELS[key]["name"]
		lb.toggle_mode = true
		lb.button_group = level_group
		lb.button_pressed = GameManager.difficulty == key
		lb.custom_minimum_size = Vector2(150, 52)
		lb.add_theme_font_size_override("font_size", 22)
		lb.toggled.connect(func(on: bool): if on: GameManager.difficulty = key)
		level_row.add_child(lb)
	var level_note := Label.new()
	level_note.text = "Dễ: ít lính, đỡ khát đói · Khó: nhiều lính, địch thấy xa hơn, điểm ×1,5"
	level_note.add_theme_font_size_override("font_size", 16)
	level_row.add_child(level_note)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(grid)
	for id in Zones.ORDER:
		var z: Dictionary = Zones.ZONES[id]
		var card := Button.new()
		card.custom_minimum_size = Vector2(520, 150)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.alignment = HORIZONTAL_ALIGNMENT_LEFT
		card.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		card.add_theme_font_size_override("font_size", 19)
		card.text = "%s — %s\n%s\n▸ %s" % [z["name"], z["region"], z["blurb"], z["traits"]]
		card.pressed.connect(func():
			GameManager.zone_id = id
			zone_panel.visible = false
			new_game_pressed.emit())
		grid.add_child(card)
	box.add_child(_button("Quay lại", func(): zone_panel.visible = false))

func show_memorial():
	var wall := GameManager.load_memorial()
	if wall.is_empty():
		memorial_list.text = "Chưa có ai hy sinh."
	else:
		var lines: PackedStringArray = []
		for i in range(wall.size() - 1, -1, -1):  # newest first
			var f: Dictionary = wall[i]
			lines.append("%s — ngày %d — %s   (%s)" % [f.get("name", "?"), int(f.get("day", 0)), f.get("cause", ""), f.get("date", "")])
		memorial_list.text = "\n".join(lines)
	memorial_panel.visible = true

func _build_memorial_panel():
	memorial_panel = Control.new()
	memorial_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	memorial_panel.visible = false
	add_child(memorial_panel)
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.02, 0.02, 0.92)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	memorial_panel.add_child(dim)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 120
	box.offset_right = -120
	box.offset_top = 60
	box.offset_bottom = -40
	box.add_theme_constant_override("separation", 16)
	memorial_panel.add_child(box)
	box.add_child(_label("Tưởng niệm", 48, Color(0.95, 0.82, 0.55)))
	box.add_child(_label("Những người đã nằm lại dưới lòng đất", 20, Color(0.75, 0.72, 0.66)))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(scroll)
	memorial_list = _label("", 22, Color(0.88, 0.85, 0.78))
	memorial_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(memorial_list)
	var close := _button("Đóng", func(): memorial_panel.visible = false)
	close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(close)

func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l

func _button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(360, 72)
	b.add_theme_font_size_override("font_size", 30)
	b.pressed.connect(action)
	return b
