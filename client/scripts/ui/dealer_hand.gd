extends RefCounted
## Printed faces on real buttons. The theme still owns focus, press and disabled states.
const BLUE := Color("#165BD3")
const RED := Color("#D32C40")
const VIOLET := Color("#7634CC")


static func decorate(button: Button, index: int, s: float) -> void:
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size = Vector2(0, 100 * s)
	button.add_theme_constant_override("outline_size", 0)
	UiTheme.raise(button, UiTheme.CREAM, roundi(8 * s), roundi(9 * s))
	var art := Control.new()
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	button.add_child(art)
	# Keep the real caption available to keyboard and accessibility clients.
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color", "font_disabled_color"]:
		button.add_theme_color_override(state, Color.TRANSPARENT)
	button.draw.connect(art.queue_redraw)
	art.draw.connect(func() -> void:
		var ink := UiTheme.OUTLINE
		var tone: Color = [RED, BLUE, VIOLET][index]
		var w := art.size.x
		# A card that is off lies on its base.
		var y: float = s + (button.get_theme_stylebox("normal").travel() if button.disabled else 0.0)
		var band := StyleBoxFlat.new()
		band.bg_color = tone
		band.corner_radius_top_left = int(7 * s)
		band.corner_radius_top_right = int(7 * s)
		band.border_width_bottom = int(2 * s)
		band.border_color = ink
		art.draw_style_box(band, Rect2(s, y, w - 2 * s, 14 * s))
		var c := Vector2(w / 2, y + 37 * s)
		var r := 19 * s
		for n in 28:
			var ray := Vector2.RIGHT.rotated(n * TAU / 28)
			art.draw_line(c + ray * r, c + ray * Vector2(w * 0.44, 23 * s), Color(tone, 0.18), s, true)
		art.draw_circle(c, r, ink, true, -1, true)
		art.draw_circle(c, r - 2 * s, tone, true, -1, true)
		art.draw_arc(c, r - 4 * s, PI, TAU, 32, Color.WHITE, s, true)
		match index:
			0:
				art.draw_colored_polygon(PackedVector2Array([c + Vector2(-6,-10)*s, c + Vector2(10,0)*s, c + Vector2(-6,10)*s]), Color.WHITE)
			1:
				var face := StyleBoxFlat.new()
				face.bg_color = Color.WHITE
				face.set_corner_radius_all(int(4*s))
				art.draw_line(c, c - Vector2(0,9)*s, Color.WHITE, 2*s)
				art.draw_circle(c - Vector2(0,9)*s, 2*s, UiTheme.GOLD)
				art.draw_style_box(face, Rect2(c - Vector2(11,5)*s, Vector2(22,14)*s))
				for side in [-1,1]:
					art.draw_circle(c + Vector2(side*4,2)*s, 2.5*s, ink)
			2:
				for side in [-1,1]:
					var p := c + Vector2(side*6,0)*s
					art.draw_rect(Rect2(p - Vector2(5,7)*s, Vector2(10,15)*s), Color.WHITE)
					for line in [-3,1,5]:
						art.draw_line(p + Vector2(-3,line)*s, p + Vector2(3,line)*s, tone, s)
		var font := UiTheme.display_font()
		var px := int((22 if index == 0 else 18) * s)
		art.draw_string(font, Vector2(0, y + 81*s), button.text, HORIZONTAL_ALIGNMENT_CENTER, w, px, ink)
		art.self_modulate = Color(0.72,0.72,0.8) if button.disabled else Color.WHITE)
