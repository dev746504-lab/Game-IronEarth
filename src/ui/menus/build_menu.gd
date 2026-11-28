class_name BuildMenu
extends VBoxContainer

# One button per room type with its cost; disabled when unaffordable.

signal room_chosen(room_type: int)

func _ready():
	for room_type in Constants.ROOM_DATA:
		var button := Button.new()
		button.custom_minimum_size = Vector2(0, 60)  # thumb-sized
		button.add_theme_font_size_override("font_size", 22)
		button.set_meta("room_type", room_type)
		button.pressed.connect(func(): room_chosen.emit(room_type))
		add_child(button)
	GameManager.resources_changed.connect(refresh)
	refresh()

func refresh():
	for button in get_children():
		var data: Dictionary = Constants.ROOM_DATA[button.get_meta("room_type")]
		button.text = "%s — %s" % [data["name"], GameManager.cost_text(data["cost"])]
		button.disabled = not GameManager.can_afford(data["cost"])
