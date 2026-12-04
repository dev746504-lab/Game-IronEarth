class_name MiniMap
extends Control

# Play mode map, north up. Small: top-left corner, 60 m around the player — squad (green), enemies (red),
# the player as an arrow, tunnels under the ground. Tap → the whole area: tunnels, entrances, the paddy,
# the enemy strongholds (where patrols come in), everyone. Tap again to close. Legends under both.

const SMALL := Rect2(16, 80, 150, 150)    # map square (PlayHud space), under the pause button; legend below
const SMALL_RANGE: float = 60.0           # metres across the small map
const WORLD := Rect2(-30, -30, 140, 124)  # x, z shown on the big map
const PADDY := Rect2(68, 0, 36, 64)
const C_BG := Color(0.17, 0.2, 0.12, 0.82)
const C_CLEARING := Color(0.24, 0.27, 0.16, 0.9)
var C_PADDY := Color(0.2, 0.32, 0.3, 0.9)  # the zone's water (sea is bluer)
const C_TUNNEL := Color(0.62, 0.46, 0.26)
const C_ENTRANCE := Color(1.0, 0.85, 0.35)
const C_ALLY := Color(0.3, 0.9, 0.35)
const C_ENEMY := Color(0.95, 0.22, 0.2)
const C_ME := Color(0.55, 1.0, 0.6)
const C_SUPPLY := Color(1.0, 0.9, 0.3)

var world: Node  # GameWorld (no class_name): play, squad, spawner, world_grid
var expanded: bool = false
var _tunnels: Array[Vector2i] = []   # grid columns with a tunnel at any depth
var _dirty: bool = true
const REDRAW_EVERY: float = 0.1  # 10 Hz is plenty for dots; redrawing every frame cost a few ms on the phone
var _redraw_left: float = 0.0

func _ready():
	mouse_filter = Control.MOUSE_FILTER_STOP
	C_PADDY = Color(Zones.current()["water_color"].lerp(Color(0.2, 0.45, 0.48), 0.65), 0.9)
	EventBus.cell_dug.connect(func(_p, _s): _dirty = true)
	_layout()

func _layout():
	if expanded:
		set_anchors_preset(Control.PRESET_FULL_RECT)
		offset_left = 0; offset_top = 0; offset_right = 0; offset_bottom = 0
	else:
		set_anchors_preset(Control.PRESET_TOP_LEFT)
		position = SMALL.position
		size = SMALL.size + Vector2(0, 26)
	queue_redraw()

func _gui_input(event: InputEvent):
	# Touch only: mouse clicks arrive as touches too (emulate_touch_from_mouse), never toggle twice
	if event is InputEventScreenTouch and event.pressed:
		expanded = not expanded
		_layout()
		accept_event()

func _process(delta: float):
	if is_visible_in_tree():
		_redraw_left -= delta
		if _redraw_left <= 0.0:
			_redraw_left = REDRAW_EVERY
			queue_redraw()
	elif expanded:  # left Play mode with the big map open
		expanded = false
		_layout()

func _rebuild_tunnels():
	_tunnels.clear()
	var g: WorldGrid = world.world_grid
	for z in g.length:
		for x in g.width:
			for y in range(1, g.layers):
				if g.is_walkable(Vector3i(x, y, z)):
					_tunnels.append(Vector2i(x, z))
					break
	_dirty = false

func _draw():
	if world == null or world.play.character == null: return
	if _dirty: _rebuild_tunnels()
	if expanded:
		_draw_big()
	else:
		_draw_small()

# --- Small map ---

func _draw_small():
	var me: Vector3 = world.play.character.global_position
	var area := Rect2(Vector2.ZERO, SMALL.size)
	var k := SMALL.size.x / SMALL_RANGE
	var to_map := func(x: float, z: float) -> Vector2: return SMALL.size / 2 + (Vector2(x, z) - Vector2(me.x, me.z)) * k
	draw_rect(area, C_BG)
	_draw_ground(to_map, k, area)
	_draw_camps(to_map, k, area, 6.0)
	_draw_supplies(to_map, area, 2.0)
	_draw_people(to_map, area, 3.5)
	draw_rect(area, Color(1, 1, 1, 0.5), false, 2.0)
	_legend([["Ta", C_ALLY, "dot"], ["Địch", C_ENEMY, "dot"], ["Bạn", C_ME, "arrow"], ["Vật tư", C_SUPPLY, "square"]], Vector2(0, SMALL.size.y + 4), 12)

# --- Big map ---

func _draw_big():
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.55))
	var legend_h := 92.0
	var k := minf((size.x - 80) / WORLD.size.x, (size.y - 60 - legend_h) / WORLD.size.y)
	var map_size := WORLD.size * k
	var origin := Vector2((size.x - map_size.x) / 2, 24)
	var area := Rect2(origin, map_size)
	var to_map := func(x: float, z: float) -> Vector2: return origin + (Vector2(x, z) - WORLD.position) * k
	draw_rect(area, C_BG)
	_draw_ground(to_map, k, area)
	_draw_camps(to_map, k, area, 11.0)
	# Whose tunnels are whose
	var cs := Constants.CELL_SIZE
	var main_at: Vector2 = to_map.call(Constants.GRID_WIDTH / 2 * cs, Constants.GRID_LENGTH / 2 * cs)
	_draw_text("Hầm ta", main_at + Vector2(-26, -14), 15, C_ENTRANCE)
	for b in world.ALLY_BASES:
		var at: Vector2 = to_map.call(b["x"] * cs, b["z"] * cs)
		_draw_text(b["name"], at + Vector2(-24, -14), 15, C_ALLY)
	_draw_supplies(to_map, area, 3.0)
	_draw_people(to_map, area, 5.5)
	draw_rect(area, Color(1, 1, 1, 0.6), false, 2.0)
	_draw_text("Bắc ↑", origin + Vector2(map_size.x - 54, 20), 16, Color.WHITE)
	_legend([["Quân ta / tổ bạn", C_ALLY, "dot"], ["Bạn", C_ME, "arrow"], ["Lính địch", C_ENEMY, "dot"], ["Cứ điểm địch", C_ENEMY, "camp"], ["Đã chiếm", C_ALLY, "ours"],
		["Hầm", C_TUNNEL, "square"], ["Cửa hầm", C_ENTRANCE, "ring"], [Zones.current()["water_name"], C_PADDY, "square"], ["Vật tư", C_SUPPLY, "square"]],
		Vector2(origin.x, area.end.y + 12), 17)
	_draw_text("Chạm để đóng bản đồ", Vector2(origin.x, area.end.y + 82), 14, Color(1, 1, 1, 0.6))

# --- Shared drawing ---

func _draw_ground(to_map: Callable, k: float, clip: Rect2):
	var cs := Constants.CELL_SIZE
	var clearing := Vector2(Constants.GRID_WIDTH, Constants.GRID_LENGTH) * cs
	_rect(Rect2(to_map.call(0.0, 0.0), clearing * k), C_CLEARING, clip)
	_rect(Rect2(to_map.call(PADDY.position.x, PADDY.position.y), PADDY.size * k), C_PADDY, clip)
	for t in _tunnels:
		_rect(Rect2(to_map.call(t.x * cs, t.y * cs), Vector2(cs, cs) * k), C_TUNNEL, clip)
	for e in world.world_grid.entrances:
		var p: Vector2 = to_map.call((e.x + 0.5) * cs, (e.z + 0.5) * cs)
		if clip.has_point(p):
			draw_arc(p, maxf(3.0, cs * k * 0.6), 0, TAU, 16, C_ENTRANCE, 2.0)

func _draw_camps(to_map: Callable, k: float, clip: Rect2, r: float):
	for i in EnemyCamps.CAMPS.size():  # taken ones: their ground is ours
		var at: Vector2 = to_map.call(EnemyCamps.CAMPS[i]["pos"].x, EnemyCamps.CAMPS[i]["pos"].z)
		if not clip.grow(-r).has_point(at): continue
		if world.camps.captured[i]:
			if expanded: draw_circle(at, EnemyCamps.ZONE_RADIUS * k, Color(C_ALLY, 0.18))
			_our_camp(at, r)
		else:
			_stronghold(at, r)

func _draw_supplies(to_map: Callable, clip: Rect2, r: float):
	for s in world.loot.spots:
		var p: Vector2 = to_map.call(s.position.x, s.position.z)
		if clip.has_point(p):
			draw_rect(Rect2(p - Vector2(r, r), Vector2(r, r) * 2), C_SUPPLY)

func _draw_people(to_map: Callable, clip: Rect2, r: float):
	for e in world.spawner.enemies:
		if e.hp <= 0.0: continue
		var p: Vector2 = to_map.call(e.global_position.x, e.global_position.z)
		if clip.has_point(p): _dot(p, r, C_ENEMY)
	var me: GameCharacter = world.play.character
	for c in world.squad.characters + world.allies.characters:
		if c == me or not c.is_alive or c.is_away: continue
		var p: Vector2 = to_map.call(c.global_position.x, c.global_position.z)
		if clip.has_point(p): _dot(p, r, C_ALLY)
	var p: Vector2 = to_map.call(me.global_position.x, me.global_position.z)
	var yaw: float = world.play._yaw
	var half: float = deg_to_rad(world.play.camera.fov) * 0.5  # what the camera sees, as a fading wedge
	var reach := r * 9.0
	var cone := PackedVector2Array([p])
	for a in [-half, 0.0, half]:
		cone.append(p + Vector2(-sin(yaw + a), -cos(yaw + a)) * reach)
	draw_colored_polygon(cone, Color(C_ME, 0.18))
	_arrow(p, Vector2(-sin(yaw), -cos(yaw)), r * 2.2)

func _rect(r: Rect2, color: Color, clip: Rect2):
	var cut := r.abs().intersection(clip)
	if cut.has_area():
		draw_rect(cut, color)

func _dot(p: Vector2, r: float, color: Color):
	draw_circle(p, r + 1.2, Color(0, 0, 0, 0.7))
	draw_circle(p, r, color)

func _arrow(p: Vector2, dir: Vector2, length: float):
	var side := Vector2(-dir.y, dir.x)
	var pts := PackedVector2Array([p + dir * length, p - dir * length * 0.6 + side * length * 0.6, p - dir * length * 0.3, p - dir * length * 0.6 - side * length * 0.6])
	draw_colored_polygon(pts, C_ME)
	pts.append(pts[0])
	draw_polyline(pts, Color.BLACK, 1.5)

func _our_camp(p: Vector2, r: float):
	draw_rect(Rect2(p - Vector2(r, r), Vector2(r, r) * 2), Color(0.05, 0.3, 0.08, 0.9))
	draw_rect(Rect2(p - Vector2(r, r), Vector2(r, r) * 2), C_ALLY, false, 2.0)
	draw_circle(p, r * 0.35, Color(1.0, 0.85, 0.1))

func _stronghold(p: Vector2, r: float):
	draw_rect(Rect2(p - Vector2(r, r), Vector2(r, r) * 2), Color(0.35, 0.05, 0.05, 0.9))
	draw_rect(Rect2(p - Vector2(r, r), Vector2(r, r) * 2), C_ENEMY, false, 2.0)
	draw_line(p + Vector2(-r, -r) * 0.6, p + Vector2(r, r) * 0.6, C_ENEMY, 2.0)
	draw_line(p + Vector2(-r, r) * 0.6, p + Vector2(r, -r) * 0.6, C_ENEMY, 2.0)

func _draw_text(text: String, at: Vector2, font_size: int, color: Color):
	var font := get_theme_default_font()
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 4, Color(0, 0, 0, 0.8))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)

# One row of [label, colour, symbol]; symbols match what the map draws
func _legend(items: Array, at: Vector2, font_size: int):
	var font := get_theme_default_font()
	var x := at.x
	var y := at.y + font_size * 0.5
	var s := font_size * 0.4
	for item in items:
		var c: Color = item[1]
		var need: float = s * 2 + 19 + font.get_string_size(item[0], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		if expanded and x + need > size.x - at.x and x > at.x:  # wrap the big map's legend
			x = at.x
			y += font_size * 1.6

		var centre := Vector2(x + s, y)
		match item[2]:
			"dot": _dot(centre, s * 0.8, c)
			"arrow": _arrow(centre, Vector2.UP, s * 1.2)
			"camp": _stronghold(centre, s)
			"ours": _our_camp(centre, s)
			"square": draw_rect(Rect2(centre - Vector2(s, s), Vector2(s, s) * 2), c)
			"ring": draw_arc(centre, s * 0.9, 0, TAU, 16, c, 2.0)
		x += s * 2 + 5
		_draw_text(item[0], Vector2(x, y + font_size * 0.35), font_size, Color.WHITE)
		x += font.get_string_size(item[0], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + 14
