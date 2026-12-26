class_name UIThemeHelper
extends RefCounted

# v3.0 Motorsport Typography & Glassmorphic Mobile UI Toolkit:
# - Uses bundled Montserrat BlackItalic, ExtraBold, Bold, and SemiBold TrueType fonts
#   with custom letter-spacing (tracking), crisp drop-shadows, and clean outlines.
# - Zero broken system emojis — 100% sharp vector-clean glyphs on every Android phone!

const COL_BG_CARD := Color(0.06, 0.08, 0.13, 0.93)
const COL_BG_DARK := Color(0.03, 0.05, 0.09, 0.96)
const COL_ACCENT := Color(0.98, 0.48, 0.08, 1.0)
const COL_ACCENT_GOLD := Color(1.0, 0.80, 0.18, 1.0)
const COL_NITRO := Color(0.06, 0.76, 1.0, 1.0)
const COL_MULTIPLAYER := Color(0.08, 0.56, 0.94, 1.0)
const COL_SUCCESS := Color(0.14, 0.78, 0.42, 1.0)
const COL_DANGER := Color(0.88, 0.20, 0.20, 1.0)
const COL_INFO := Color(0.16, 0.52, 0.88, 1.0)
const COL_MUTED := Color(0.76, 0.83, 0.91, 1.0)

static var _font_display_italic: Font
static var _font_extrabold: Font
static var _font_bold: Font
static var _font_semibold: Font


static func get_display_italic_font() -> Font:
	if _font_display_italic == null:
		var base: Font = load("res://assets/fonts/Montserrat-BlackItalic.ttf") as Font if ResourceLoader.exists("res://assets/fonts/Montserrat-BlackItalic.ttf") else ThemeDB.fallback_font
		var fv := FontVariation.new()
		fv.base_font = base
		fv.spacing_glyph = 1
		_font_display_italic = fv
	return _font_display_italic


static func get_extrabold_font() -> Font:
	if _font_extrabold == null:
		var base: Font = load("res://assets/fonts/Montserrat-ExtraBold.ttf") as Font if ResourceLoader.exists("res://assets/fonts/Montserrat-ExtraBold.ttf") else ThemeDB.fallback_font
		var fv := FontVariation.new()
		fv.base_font = base
		fv.spacing_glyph = 1
		_font_extrabold = fv
	return _font_extrabold


static func get_bold_font() -> Font:
	if _font_bold == null:
		var base: Font = load("res://assets/fonts/Montserrat-Bold.ttf") as Font if ResourceLoader.exists("res://assets/fonts/Montserrat-Bold.ttf") else ThemeDB.fallback_font
		_font_bold = base
	return _font_bold


static func get_semibold_font() -> Font:
	if _font_semibold == null:
		var base: Font = load("res://assets/fonts/Montserrat-SemiBold.ttf") as Font if ResourceLoader.exists("res://assets/fonts/Montserrat-SemiBold.ttf") else ThemeDB.fallback_font
		_font_semibold = base
	return _font_semibold


static func make_panel_style(bg: Color = COL_BG_CARD, border: Color = Color(1, 1, 1, 0.22), radius: int = 14, border_w: int = 2) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
	sb.shadow_size = 5
	sb.shadow_offset = Vector2(0.0, 2.0)
	sb.content_margin_left = 15
	sb.content_margin_right = 15
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	return sb


static func style_button(btn: Button, base_color: Color = COL_ACCENT, min_size: Vector2 = Vector2(150, 54), font_sz: int = 21, sporty_italic: bool = false) -> void:
	btn.custom_minimum_size = min_size
	btn.add_theme_font_override("font", get_display_italic_font() if sporty_italic else get_extrabold_font())
	btn.add_theme_font_size_override("font_size", font_sz)
	btn.add_theme_color_override("font_color", Color.WHITE)
	btn.add_theme_color_override("font_focus_color", Color.WHITE)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", Color(1.0, 0.96, 0.86))
	btn.add_theme_color_override("font_disabled_color", Color(0.58, 0.63, 0.70))
	btn.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.06, 0.88))
	btn.add_theme_constant_override("outline_size", 3)

	var normal := make_panel_style(base_color, base_color.lightened(0.36), 12, 2)
	var hover := make_panel_style(base_color.lightened(0.10), base_color.lightened(0.48), 12, 2)
	var pressed := make_panel_style(base_color.darkened(0.18), COL_ACCENT_GOLD, 12, 3)
	var disabled := make_panel_style(Color(0.18, 0.21, 0.27, 0.88), Color(1, 1, 1, 0.10), 12, 1)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("focus", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("disabled", disabled)


static func make_label(text: String, font_sz: int = 19, color: Color = Color.WHITE, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, sporty_display: bool = false) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.horizontal_alignment = align
	var chosen_font := get_semibold_font()
	if sporty_display:
		chosen_font = get_display_italic_font()
	elif font_sz >= 22:
		chosen_font = get_extrabold_font()
	elif font_sz >= 18:
		chosen_font = get_bold_font()

	lbl.add_theme_font_override("font", chosen_font)
	lbl.add_theme_font_size_override("font_size", font_sz)
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.06, 0.88))
	lbl.add_theme_constant_override("outline_size", 3 if font_sz >= 20 else 2)
	lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.65))
	lbl.add_theme_constant_override("shadow_offset_x", 0)
	lbl.add_theme_constant_override("shadow_offset_y", 2)
	return lbl


static func style_line_edit(le: LineEdit, placeholder: String, font_sz: int = 21, min_sz: Vector2 = Vector2(180, 52)) -> void:
	le.placeholder_text = placeholder
	le.custom_minimum_size = min_sz
	le.add_theme_font_override("font", get_bold_font())
	le.add_theme_font_size_override("font_size", font_sz)
	le.add_theme_color_override("font_color", Color.WHITE)
	le.add_theme_color_override("font_placeholder_color", Color(0.56, 0.64, 0.74))
	var sb := make_panel_style(Color(0.09, 0.12, 0.19, 0.96), COL_MULTIPLAYER, 10, 2)
	le.add_theme_stylebox_override("normal", sb)
	le.add_theme_stylebox_override("focus", make_panel_style(Color(0.12, 0.16, 0.25, 0.98), COL_ACCENT_GOLD, 10, 3))


static func make_stat_bar(value_0_100: float, fill_color: Color = COL_ACCENT) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = 100.0
	bar.value = clampf(value_0_100, 0.0, 100.0)
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(140, 15)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.12, 0.15, 0.22, 0.96)
	bg.set_corner_radius_all(7)

	var fg := StyleBoxFlat.new()
	fg.bg_color = fill_color
	fg.set_corner_radius_all(7)

	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fg)
	return bar
