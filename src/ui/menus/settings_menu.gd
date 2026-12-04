class_name SettingsMenu
extends Control

# "Cài đặt": graphics quality, the character to play, and the rifle carried. Saved in GameManager's
# settings file. Opened from the main menu (world = null) or the pause menu (world = the running game:
# quality, gun and — if nobody is committed yet — the character apply at once).

const KEY_HELP := "C ngồi · E nhặt · Q đổi vũ khí · J / Enter bắn (giữ = liên thanh) · M bản đồ · R giao việc · T bẫy chông · Y bẫy lựu đạn · N mìn · L đèn · WASD đi · Space leo · F đào · bấm chuột trái vào game để khóa chuột, rồi: chuột trái bắn · chuột phải ngắm · lăn chuột đổi vũ khí · Esc nhả chuột"
const QUALITIES := [["auto", "Tự động"], ["low", "Thấp"], ["medium", "Trung bình"], ["high", "Cao"]]
const QUALITY_NOTES := {
	"low": "Thấp: không bóng đổ, không cỏ, nửa độ phân giải — cho máy yếu",
	"medium": "Trung bình: bóng đổ, độ phân giải 80%, bỏ thảm cỏ thấp",
	"high": "Cao: đầy đủ cỏ cây, bóng đổ, độ phân giải gốc",
}

var world: Node  # GameWorld while a game runs, else null
var _box: VBoxContainer

func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS  # usable while the game is paused
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false

func open():
	_build()
	visible = true

func close():
	GameManager.save_settings()  # keyboard changes to a slider don't end a drag
	visible = false

func _build():
	for n in get_children():
		n.queue_free()
	var dim := ColorRect.new()
	dim.color = Color(0.04, 0.03, 0.02, 0.94)
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var scroll := ScrollContainer.new()
	add_child(scroll)
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.offset_left = 110
	scroll.offset_right = -110
	scroll.offset_top = 24
	scroll.offset_bottom = -16
	_box = VBoxContainer.new()
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_box.add_theme_constant_override("separation", 12)
	scroll.add_child(_box)
	_label("Cài đặt", 44, Color(0.95, 0.85, 0.6))

	# Sound
	_label("Âm thanh", 26, Color(0.9, 0.82, 0.62))
	_slider("Âm lượng chung", "volume")
	_slider("Nhạc nền", "music")
	_slider("Độ nhạy chuột", "mouse_sens", 0.3, 2.5)
	var again := Button.new()
	again.text = "Xem lại hướng dẫn ở ván mới" if GameManager.settings["tutorial_done"] else "Hướng dẫn sẽ hiện ở ván mới"
	again.disabled = not GameManager.settings["tutorial_done"]
	again.custom_minimum_size = Vector2(0, 52)
	again.add_theme_font_size_override("font_size", 21)
	again.pressed.connect(func(): _change("tutorial_done", false))
	_box.add_child(again)

	# Graphics
	_label("Cấu hình đồ họa", 26, Color(0.9, 0.82, 0.62))
	var row := _row()
	var group := ButtonGroup.new()
	for q in QUALITIES:
		var b := _choice(row, q[1], group, GameManager.settings["quality"] == q[0])
		b.toggled.connect(func(on: bool): if on: _change("quality", q[0]))
	var detected := "máy yếu → Thấp" if GameManager.detected_low_spec else "máy đủ mạnh → Cao"
	_label("Đang dùng: %s   ·   Tự động: %s   ·   cỏ cây đổi khi vào lại ván" % [QUALITIES.filter(func(q): return q[0] == GameManager.quality())[0][1], detected], 16, Color(0.8, 0.77, 0.7))
	_label(QUALITY_NOTES[GameManager.quality()], 16, Color(0.8, 0.77, 0.7))

	# Character
	_label("Nhân vật vào vai", 26, Color(0.9, 0.82, 0.62))
	var locked: GameCharacter = null
	if world and world.play_lock and world.play_lock.is_alive:
		locked = world.play_lock
	row = _row()
	group = ButtonGroup.new()
	var auto := _choice(row, "Chọn khi vào vai", group, GameManager.settings["character"] == "")
	auto.toggled.connect(func(on: bool): if on: _change("character", ""))
	auto.disabled = locked != null
	for d in SquadManager.STARTING_SQUAD:
		var b := _choice(row, d["name"], group, GameManager.settings["character"] == d["id"])
		b.toggled.connect(func(on: bool): if on: _change("character", d["id"]))
		var alive := true
		if world:
			for c in world.squad.characters:
				if c.stats.id == d["id"]: alive = c.is_alive
		b.disabled = locked != null or not alive
	for d in SquadManager.STARTING_SQUAD:
		var role := { "guard": "canh gác", "scout": "trinh sát", "worker": "hậu cần" }
		var best := "guard" if d["combat"] >= d["stealth"] and d["combat"] >= d["dig"] else ("scout" if d["stealth"] >= d["dig"] else "worker")
		_label("%s — máu %d · ẩn nấp %d · chiến đấu %d · đào %d · hợp %s" % [d["name"], int(d["max_hp"]), d["stealth"], d["combat"], d["dig"], role[best]], 16, Color(0.8, 0.77, 0.7))
	if locked:
		_label("Đang vào vai %s — chỉ đổi được khi người đó hy sinh" % locked.stats.display_name, 16, Color(1, 0.7, 0.5))
	else:
		_label("Người được chọn sẽ vào vai ngay từ đầu, không phải chọn lại", 16, Color(0.8, 0.77, 0.7))

	# Gun
	_label("Súng mang theo", 26, Color(0.9, 0.82, 0.62))
	row = _row()
	group = ButtonGroup.new()
	for g in Constants.GUNS:
		var b := _choice(row, Constants.WEAPON_DATA[g]["name"], group, int(GameManager.settings["gun"]) == g)
		b.toggled.connect(func(on: bool): if on: _change("gun", g))
	_label("SKS: bán tự động, ống ngắm 3,5× · AK-47: giữ nút bắn liên thanh, kém chính xác · Mosin: 1 phát hạ gục, kéo khóa nòng chậm, ống ngắm 8×", 16, Color(0.8, 0.77, 0.7))

	_label("Phím (máy tính): " + KEY_HELP, 16, Color(0.8, 0.77, 0.7))

	var done := Button.new()
	done.text = "Xong"
	done.custom_minimum_size = Vector2(0, 64)
	done.add_theme_font_size_override("font_size", 26)
	done.pressed.connect(close)
	_box.add_child(done)

func _change(key: String, value):
	GameManager.settings[key] = value
	GameManager.save_settings()
	if world:
		match key:
			"quality": world.apply_quality()
			"gun": world.combat.gun = int(value)
			"character":
				if not (world.play_lock and world.play_lock.is_alive):
					world.play_lock = null
					for c in world.squad.characters:
						if c.stats.id == value and c.is_alive: world.play_lock = c
	_build.call_deferred()  # refresh the notes

# A 0–100% slider: applies while dragging (no menu rebuild, which would drop the drag), saves on release
func _slider(text: String, key: String, min_value: float = 0.0, max_value: float = 1.0):
	var row := _row()
	var l := Label.new()
	l.text = text
	l.custom_minimum_size = Vector2(220, 0)
	l.add_theme_font_size_override("font_size", 21)
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = min_value
	s.max_value = max_value
	s.step = 0.05
	s.value = float(GameManager.settings[key])
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.custom_minimum_size = Vector2(0, 52)
	row.add_child(s)
	var pct := Label.new()
	pct.text = "%d%%" % roundi(s.value * 100)
	pct.custom_minimum_size = Vector2(70, 0)
	pct.add_theme_font_size_override("font_size", 21)
	row.add_child(pct)
	s.value_changed.connect(func(v: float):
		GameManager.settings[key] = v
		GameManager.apply_audio()
		pct.text = "%d%%" % roundi(v * 100))
	s.drag_ended.connect(func(_changed: bool): GameManager.save_settings())

func _row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_box.add_child(row)
	return row

func _choice(row: HBoxContainer, text: String, group: ButtonGroup, pressed: bool) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.button_group = group
	b.button_pressed = pressed
	b.custom_minimum_size = Vector2(190, 60)
	b.add_theme_font_size_override("font_size", 21)
	row.add_child(b)
	return b

func _label(text: String, font_size: int, color: Color):
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_box.add_child(l)
