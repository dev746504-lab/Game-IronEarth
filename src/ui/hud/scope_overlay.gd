class_name ScopeOverlay
extends Control

# Looking through the rifle scope: black all around a round lens, thin cross hairs with thicker outer
# posts and a dark ring at the lens edge. Fades in with PlayController's scope blend.

var play: PlayController

func _ready():
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _process(_delta: float):
	var k := play.scope_amount() if play and play.is_active() and play.scope_lens else 0.0
	visible = k > 0.01
	modulate.a = k
	if visible:
		queue_redraw()

func _draw():
	var c := size / 2
	var r := size.y * 0.44
	var big := size.length()
	var n := 72
	for i in n:  # everything outside the lens: a ring of quads out past the screen corners
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var d0 := Vector2(cos(a0), sin(a0))
		var d1 := Vector2(cos(a1), sin(a1))
		draw_colored_polygon(PackedVector2Array([c + d0 * r, c + d0 * big, c + d1 * big, c + d1 * r]), Color.BLACK)
	draw_arc(c, r - 6, 0, TAU, 96, Color(0, 0, 0, 0.55), 14)      # lens edge shadow
	var ink := Color(0.02, 0.02, 0.02, 0.95)
	for d: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		draw_line(c + d * r * 0.55, c + d * r, ink, 6.0)          # outer posts
		draw_line(c + d * 6, c + d * r * 0.55, ink, 1.5)          # fine hairs to the centre
	for i in range(1, 4):                                          # range marks below the centre
		var y := c.y + r * 0.12 * i
		draw_line(Vector2(c.x - 10 + i * 2, y), Vector2(c.x + 10 - i * 2, y), ink, 1.5)
	draw_circle(c, 2.0, Color(0.9, 0.15, 0.1))
