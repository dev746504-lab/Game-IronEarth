class_name SafeArea

# Phones with a notch / Dynamic Island / rounded corners / home bar: moves every Control placed directly
# under a CanvasLayer into the display's safe area, keeping its anchors (a control anchored right stays
# right, just inset). Left and right insets are made equal: the notch swaps sides when the phone turns over.

static var forced := Vector4.ZERO  # left, top, right, bottom in viewport units — for desktop previews

static func insets(vp: Viewport) -> Vector4:
	if forced != Vector4.ZERO:
		return forced
	if not OS.has_feature("mobile"):
		return Vector4.ZERO  # desktop safe area is the monitor, not the window
	var screen := Vector2(DisplayServer.window_get_size())
	var safe := Rect2(DisplayServer.get_display_safe_area())
	if screen.x <= 0.0 or safe.size.x <= 0.0:
		return Vector4.ZERO
	var k := vp.get_visible_rect().size / screen
	var side := maxf(safe.position.x, screen.x - safe.end.x) * k.x
	return Vector4(side, safe.position.y * k.y, side, (screen.y - safe.end.y) * k.y)

static func apply(layer: CanvasLayer):
	var i := insets(layer.get_viewport())
	if i == Vector4.ZERO: return
	for c in layer.get_children():
		if c is Control and not c.has_meta("safe_area"):
			c.set_meta("safe_area", true)
			# position = anchor·size + offset → map [0, size] onto [inset_l, size − inset_r]
			c.offset_left += i.x - c.anchor_left * (i.x + i.z)
			c.offset_right += i.x - c.anchor_right * (i.x + i.z)
			c.offset_top += i.y - c.anchor_top * (i.y + i.w)
			c.offset_bottom += i.y - c.anchor_bottom * (i.y + i.w)
