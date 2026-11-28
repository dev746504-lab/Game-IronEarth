class_name SurvivalHud
extends VBoxContainer

# Day/clock line + one bar per survival stat. Bars turn red when critical (exposure: when high).

var survival: SurvivalManager
var cycle: DayNightCycle
var _bars: Dictionary = {}  # stat -> ProgressBar
var _day_label: Label

func setup(p_survival: SurvivalManager, p_cycle: DayNightCycle):
	survival = p_survival
	cycle = p_cycle
	_day_label = Label.new()
	_day_label.add_theme_font_size_override("font_size", 22)
	_day_label.add_theme_constant_override("outline_size", 6)
	add_child(_day_label)
	for stat in SurvivalManager.STAT_NAMES:
		var row := HBoxContainer.new()
		var name_label := Label.new()
		name_label.text = SurvivalManager.STAT_NAMES[stat]
		name_label.custom_minimum_size = Vector2(110, 0)
		name_label.add_theme_font_size_override("font_size", 17)
		name_label.add_theme_constant_override("outline_size", 5)
		var bar := ProgressBar.new()
		bar.custom_minimum_size = Vector2(150, 18)
		bar.show_percentage = false
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var fill := StyleBoxFlat.new()
		fill.bg_color = Color(0.85, 0.75, 0.45) if stat == Constants.Stat.EXPOSURE else Color(0.55, 0.75, 0.45)
		fill.set_corner_radius_all(3)
		bar.add_theme_stylebox_override("fill", fill)
		var background := StyleBoxFlat.new()
		background.bg_color = Color(0, 0, 0, 0.45)
		background.set_corner_radius_all(3)
		bar.add_theme_stylebox_override("background", background)
		row.add_child(name_label)
		row.add_child(bar)
		add_child(row)
		_bars[stat] = bar
	EventBus.stat_changed.connect(func(_s, _o, _n): _refresh_bars())
	EventBus.room_built.connect(func(_p, _t): _refresh_bars.call_deferred())  # storage raises the food cap
	_refresh_bars()

func _process(_delta: float):
	if cycle:
		_day_label.text = "Ngày %d · %s · %s" % [cycle.current_day, cycle.get_clock_text(), "Đêm" if cycle.is_night else "Ngày"]

func _refresh_bars():
	for stat in _bars:
		var bar: ProgressBar = _bars[stat]
		bar.max_value = survival.get_max(stat)
		bar.value = survival.stats[stat]
		var bad: bool = bar.value >= 80.0 if stat == Constants.Stat.EXPOSURE else bar.value <= SurvivalManager.CRITICAL
		bar.modulate = Color(1.0, 0.35, 0.3) if bad else Color.WHITE
