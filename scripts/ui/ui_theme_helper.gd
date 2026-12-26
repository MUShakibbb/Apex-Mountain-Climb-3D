class_name UIThemeHelper
extends RefCounted

# Large-font, high-contrast mobile racing UI toolkit designed specifically for 6-to-7-inch Android smartphones.

const COL_BG_CARD := Color(0.07, 0.09, 0.13, 0.91)
const COL_BG_DARK := Color(0.04, 0.05, 0.08, 0.95)
const COL_ACCENT := Color(0.96, 0.50, 0.10, 1.0)
const COL_ACCENT_GOLD := Color(1.0, 0.80, 0.16, 1.0)
const COL_MULTIPLAYER := Color(0.08, 0.58, 0.92, 1.0)
const COL_SUCCESS := Color(0.16, 0.76, 0.40, 1.0)
const COL_DANGER := Color(0.88, 0.22, 0.18, 1.0)
const COL_INFO := Color(0.18, 0.54, 0.88, 1.0)
const COL_MUTED := Color(0.76, 0.82, 0.88, 1.0)


static func make_panel_style(bg: Color = COL_BG_CARD, border: Color = Color(1, 1, 1, 0.18), radius: int = 14, border_w: int = 2) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	return sb


static func style_button(btn: Button, base_color: Color = COL_ACCENT, min_size: Vector2 = Vector2(160, 58), font_sz: int = 22) -> void:
	btn.custom_minimum_size = min_size
	btn.add_theme_font_size_override("font_size", font_sz)
	btn.add_theme_color_override("font_color", Color.WHITE)
	btn.add_theme_color_override("font_focus_color", Color.WHITE)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", Color(0.94, 0.96, 1.0))
	btn.add_theme_color_override("font_disabled_color", Color(0.58, 0.62, 0.66))
	btn.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.05, 0.85))
	btn.add_theme_constant_override("outline_size", 4)

	var normal := make_panel_style(base_color, base_color.lightened(0.30), 12, 2)
	var hover := make_panel_style(base_color.lightened(0.10), base_color.lightened(0.42), 12, 2)
	var pressed := make_panel_style(base_color.darkened(0.18), COL_ACCENT_GOLD, 12, 3)
	var disabled := make_panel_style(Color(0.20, 0.23, 0.28, 0.85), Color(1, 1, 1, 0.10), 12, 1)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("focus", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("disabled", disabled)


static func make_label(text: String, font_sz: int = 20, color: Color = Color.WHITE, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.horizontal_alignment = align
	lbl.add_theme_font_size_override("font_size", font_sz)
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.05, 0.90))
	lbl.add_theme_constant_override("outline_size", 4)
	return lbl


static func style_line_edit(le: LineEdit, placeholder: String, font_sz: int = 22, min_sz: Vector2 = Vector2(180, 54)) -> void:
	le.placeholder_text = placeholder
	le.custom_minimum_size = min_sz
	le.add_theme_font_size_override("font_size", font_sz)
	le.add_theme_color_override("font_color", Color.WHITE)
	le.add_theme_color_override("font_placeholder_color", Color(0.58, 0.64, 0.72))
	var sb := make_panel_style(Color(0.11, 0.14, 0.20, 0.96), COL_MULTIPLAYER, 10, 2)
	le.add_theme_stylebox_override("normal", sb)
	le.add_theme_stylebox_override("focus", make_panel_style(Color(0.14, 0.18, 0.26, 0.98), COL_ACCENT_GOLD, 10, 3))


static func make_stat_bar(value_0_100: float, fill_color: Color = COL_ACCENT) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = 100.0
	bar.value = clampf(value_0_100, 0.0, 100.0)
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(150, 16)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.14, 0.17, 0.23, 0.96)
	bg.set_corner_radius_all(8)

	var fg := StyleBoxFlat.new()
	fg.bg_color = fill_color
	fg.set_corner_radius_all(8)

	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fg)
	return bar
