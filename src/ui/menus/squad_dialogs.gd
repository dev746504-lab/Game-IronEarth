class_name SquadDialogs
extends Node

# The two squad dialogs of the game screen: "Chọn người vào vai" (the character picker) and "Giao việc"
# (each mate's job). Both are opaque panels added to the world's UI layer.

var world: Node  # GameWorld
var picker: Control
var roles_panel: Control

func _init(p_world: Node = null):
	world = p_world

# Opaque dark panel for the picker / jobs dialogs (the default one lets the HUD show through)
static func dialog_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.09, 0.07, 0.96)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(18)
	panel.add_theme_stylebox_override("panel", style)
	return panel

func show_picker():
	world.play.release_mouse()
	if picker: picker.queue_free()
	var panel := dialog_panel()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	var title := Label.new()
	title.text = "Chọn người vào vai"
	title.add_theme_font_size_override("font_size", 28)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var note := Label.new()
	note.text = "Đã chọn thì không đổi được cho tới khi người đó hy sinh · những người còn lại tự làm việc theo vai trò"
	note.add_theme_font_size_override("font_size", 16)
	note.modulate = Color(1, 0.85, 0.6)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(note)
	for c: GameCharacter in world.squad.characters:
		var b := Button.new()
		b.custom_minimum_size = Vector2(560, 64)
		b.add_theme_font_size_override("font_size", 20)
		var s: CharacterStats = c.stats
		b.text = "%s (%s)  ·  Máu %d  Ẩn nấp %d  Chiến đấu %d  Đào %d" % [s.display_name, SquadAI.ROLE_NAMES[world.squad_ai.role_for(c)], int(s.hp), s.stealth, s.combat_skill, s.dig_speed]
		if not c.is_alive:
			b.text = "%s   ·   đã hy sinh" % s.display_name
			b.disabled = true
		elif c.is_away:
			b.text = "%s   ·   đang đi kiếm ăn" % s.display_name
			b.disabled = true
		b.pressed.connect(func():
			close_picker()
			world.enter_play(c))
		box.add_child(b)
	var cancel := Button.new()
	cancel.text = "Hủy"
	cancel.custom_minimum_size = Vector2(0, 52)
	cancel.add_theme_font_size_override("font_size", 20)
	cancel.pressed.connect(close_picker)
	box.add_child(cancel)
	world.get_node("UI").add_child(panel)
	picker = panel

# "Giao việc": each mate's job (guard / scout / worker) — ★ marks the one their skills suit

func show_roles():
	world.play.release_mouse()  # the dialog needs a cursor
	if roles_panel: roles_panel.queue_free()
	var panel := dialog_panel()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	var title := Label.new()
	title.text = "Giao việc cho đồng đội"
	title.add_theme_font_size_override("font_size", 28)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var note := Label.new()
	note.text = "Canh gác: giữ cửa hầm, bắn địch tới gần · Trinh sát: lẩn trong bụi quan sát, chỉ bắn trả · Hậu cần: ở lại hầm làm việc\n★ = hợp sở trường · có tác dụng khi bạn vào vai"
	note.add_theme_font_size_override("font_size", 15)
	note.modulate = Color(1, 0.85, 0.6)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(note)
	for c: GameCharacter in world.squad.characters:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var name_label := Label.new()
		name_label.custom_minimum_size = Vector2(170, 0)
		name_label.add_theme_font_size_override("font_size", 20)
		name_label.text = c.stats.display_name
		row.add_child(name_label)
		var group := ButtonGroup.new()
		for role in ["guard", "scout", "worker"]:
			var b := Button.new()
			b.toggle_mode = true
			b.button_group = group
			b.custom_minimum_size = Vector2(150, 56)
			b.add_theme_font_size_override("font_size", 19)
			b.text = SquadAI.ROLE_NAMES[role] + (" ★" if SquadAI.role_of(c) == role else "")
			b.button_pressed = world.squad_ai.role_for(c) == role
			b.disabled = not c.is_alive
			b.toggled.connect(func(on: bool): if on: world.squad_ai.set_role(c, role))
			row.add_child(b)
		if not c.is_alive:
			name_label.text += " (hy sinh)"
		elif c == world.play.character:
			name_label.text += " (bạn)"
		box.add_child(row)
	var done := Button.new()
	done.text = "Xong"
	done.custom_minimum_size = Vector2(0, 52)
	done.add_theme_font_size_override("font_size", 20)
	done.pressed.connect(func():
		roles_panel.queue_free()
		roles_panel = null)
	box.add_child(done)
	world.get_node("UI").add_child(panel)
	roles_panel = panel

func close_picker():
	if picker:
		picker.queue_free()
		picker = null

