class_name SpeedometerWidget
extends Control

# v3.0 Motorsport Digital Instrument Cluster:
# Rounded glassmorphic HUD card with Montserrat BlackItalic Speed & Gear readouts,
# glowing RPM tachometer arc, live Electric-Cyan NITRO Boost Gauge, and Terrain/Water status pill!

var speed_kmh: float = 0.0
var rpm_ratio: float = 0.15
var gear_text: String = "1"
var slope_deg: float = 0.0
var nitro_pct: float = 100.0
var nitro_firing: bool = false
var slip_warning: bool = false
var mud_warning: bool = false
var water_warning: bool = false
var water_depth_m: float = 0.0
var air_warning: bool = false

var _card_style: StyleBoxFlat
var _gear_style: StyleBoxFlat
var _badge_style: StyleBoxFlat


func _ready() -> void:
	custom_minimum_size = Vector2(288, 158)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_card_style = StyleBoxFlat.new()
	_card_style.bg_color = Color(0.03, 0.05, 0.09, 0.90)
	_card_style.border_color = Color(1.0, 1.0, 1.0, 0.22)
	_card_style.set_border_width_all(2)
	_card_style.set_corner_radius_all(16)

	_gear_style = StyleBoxFlat.new()
	_gear_style.bg_color = Color(0.09, 0.12, 0.18, 0.98)
	_gear_style.set_border_width_all(3)
	_gear_style.set_corner_radius_all(10)

	_badge_style = StyleBoxFlat.new()
	_badge_style.set_corner_radius_all(7)


func update_telemetry(spd: float, rpm_norm: float, gear: String, slope: float, nos_charge: float, nos_active: bool, slip: bool, mud: bool, water: bool, w_depth: float, air: bool) -> void:
	speed_kmh = spd
	rpm_ratio = clampf(rpm_norm, 0.0, 1.0)
	gear_text = gear
	slope_deg = slope
	nitro_pct = clampf(nos_charge, 0.0, 100.0)
	nitro_firing = nos_active
	slip_warning = slip
	mud_warning = mud
	water_warning = water
	water_depth_m = w_depth
	air_warning = air
	queue_redraw()


func _draw() -> void:
	var disp_font := UIThemeHelper.get_display_italic_font()
	var bold_font := UIThemeHelper.get_extrabold_font()

	_card_style.border_color = UIThemeHelper.COL_NITRO if nitro_firing else Color(1.0, 1.0, 1.0, 0.24)
	draw_style_box(_card_style, Rect2(Vector2.ZERO, size))

	# 1. Tachometer Arc + Bold Italic Speed Readout
	var center := Vector2(92.0, 86.0)
	var radius := 64.0
	var start_a := deg_to_rad(145.0)
	var end_a := deg_to_rad(395.0)
	draw_arc(center, radius, start_a, end_a, 32, Color(0.16, 0.20, 0.28, 0.96), 12.0, true)

	var active_a := lerpf(start_a, end_a, rpm_ratio)
	var arc_col := UIThemeHelper.COL_NITRO if nitro_firing else Color(0.16, 0.86, 0.48)
	if not nitro_firing:
		if rpm_ratio > 0.85:
			arc_col = Color(0.98, 0.22, 0.20)
		elif rpm_ratio > 0.62:
			arc_col = Color(0.98, 0.60, 0.10)
	if rpm_ratio > 0.01:
		draw_arc(center, radius, start_a, active_a, 28, arc_col, 12.0, true)

	var spd_str := "%d" % int(round(speed_kmh))
	draw_string_outline(disp_font, Vector2(center.x - 46.0, center.y + 8.0), spd_str, HORIZONTAL_ALIGNMENT_CENTER, 92.0, 38, 4, Color(0.01, 0.02, 0.05, 0.9))
	draw_string(disp_font, Vector2(center.x - 46.0, center.y + 8.0), spd_str, HORIZONTAL_ALIGNMENT_CENTER, 92.0, 38, Color(0.75, 0.96, 1.0) if nitro_firing else Color.WHITE)
	draw_string(bold_font, Vector2(center.x - 36.0, center.y + 29.0), "KM/H", HORIZONTAL_ALIGNMENT_CENTER, 72.0, 14, UIThemeHelper.COL_MUTED)

	# 2. Motorsport Gear Box
	var g_rect := Rect2(Vector2(182.0, 12.0), Vector2(92.0, 62.0))
	var g_col := UIThemeHelper.COL_NITRO if nitro_firing else (Color(0.98, 0.54, 0.10) if gear_text != "R" else Color(0.94, 0.22, 0.22))
	_gear_style.border_color = g_col
	draw_style_box(_gear_style, g_rect)
	draw_string(bold_font, Vector2(182.0, 29.0), "GEAR", HORIZONTAL_ALIGNMENT_CENTER, 92.0, 12, UIThemeHelper.COL_MUTED)
	draw_string(disp_font, Vector2(182.0, 64.0), gear_text, HORIZONTAL_ALIGNMENT_CENTER, 92.0, 32, g_col)

	# 3. Slope & Terrain/River Status Pill
	var badge_txt := "4WD GRIP  %+d°" % int(round(slope_deg))
	var badge_col := Color(0.14, 0.66, 0.38, 0.96)
	if nitro_firing:
		badge_txt = "NOS BOOST!"
		badge_col = Color(0.05, 0.68, 0.98, 0.98)
	elif water_warning:
		badge_txt = "RIVER %.1fm" % water_depth_m
		badge_col = Color(0.08, 0.56, 0.88, 0.98)
	elif air_warning:
		badge_txt = "AIR JUMP!"
		badge_col = Color(0.22, 0.60, 0.96, 0.96)
	elif mud_warning:
		badge_txt = "MUD BANK"
		badge_col = Color(0.82, 0.44, 0.12, 0.96)
	elif slip_warning:
		badge_txt = "DRIFT / SPIN"
		badge_col = Color(0.92, 0.64, 0.10, 0.96)

	_badge_style.bg_color = badge_col
	draw_style_box(_badge_style, Rect2(Vector2(182.0, 82.0), Vector2(92.0, 26.0)))
	draw_string(bold_font, Vector2(182.0, 100.0), badge_txt, HORIZONTAL_ALIGNMENT_CENTER, 92.0, 11, Color.WHITE)

	# 4. Bottom Full-Width Glowing NITRO / NOS Tank Bar!
	var nos_bg := Rect2(Vector2(16.0, 130.0), Vector2(256.0, 16.0))
	_badge_style.bg_color = Color(0.10, 0.14, 0.22, 0.96)
	draw_style_box(_badge_style, nos_bg)
	if nitro_pct > 1.0:
		var fill_w := clampf((nitro_pct / 100.0) * 256.0, 10.0, 256.0)
		_badge_style.bg_color = Color(0.45, 0.95, 1.0) if nitro_firing else Color(0.06, 0.72, 0.98)
		draw_style_box(_badge_style, Rect2(Vector2(16.0, 130.0), Vector2(fill_w, 16.0)))
	var nos_txt := "NITRO %d%%" % int(round(nitro_pct))
	draw_string_outline(bold_font, Vector2(16.0, 143.0), nos_txt, HORIZONTAL_ALIGNMENT_CENTER, 256.0, 12, 3, Color(0.01, 0.03, 0.07, 0.92))
	draw_string(bold_font, Vector2(16.0, 143.0), nos_txt, HORIZONTAL_ALIGNMENT_CENTER, 256.0, 12, Color.WHITE)
