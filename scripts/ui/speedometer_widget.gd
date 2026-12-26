class_name SpeedometerWidget
extends Control

# High-visibility large-font vector rally speedometer, RPM arc, Gear box, and Water/Traction status indicator.

var speed_kmh: float = 0.0
var rpm_ratio: float = 0.15
var gear_text: String = "1"
var slope_deg: float = 0.0
var slip_warning: bool = false
var mud_warning: bool = false
var water_warning: bool = false
var water_depth_m: float = 0.0
var air_warning: bool = false


func _ready() -> void:
	custom_minimum_size = Vector2(276, 148)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func update_telemetry(spd: float, rpm_norm: float, gear: String, slope: float, slip: bool, mud: bool, water: bool, w_depth: float, air: bool) -> void:
	speed_kmh = spd
	rpm_ratio = clampf(rpm_norm, 0.0, 1.0)
	gear_text = gear
	slope_deg = slope
	slip_warning = slip
	mud_warning = mud
	water_warning = water
	water_depth_m = w_depth
	air_warning = air
	queue_redraw()


func _draw() -> void:
	var font := ThemeDB.fallback_font
	var center := Vector2(94.0, 96.0)
	var radius := 70.0

	draw_rect(Rect2(Vector2.ZERO, size), Color(0.04, 0.06, 0.09, 0.88), true)
	draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, 1.0, 1.0, 0.20), false, 2.0)

	var start_a := deg_to_rad(145.0)
	var end_a := deg_to_rad(395.0)
	draw_arc(center, radius, start_a, end_a, 32, Color(0.18, 0.22, 0.28, 0.96), 13.0, true)

	var active_a := lerpf(start_a, end_a, rpm_ratio)
	var arc_col := Color(0.18, 0.84, 0.48)
	if rpm_ratio > 0.84:
		arc_col = Color(0.96, 0.22, 0.18)
	elif rpm_ratio > 0.62:
		arc_col = Color(0.98, 0.62, 0.12)
	if rpm_ratio > 0.01:
		draw_arc(center, radius, start_a, active_a, 28, arc_col, 13.0, true)

	# Large 38px Digital Speed inside arc
	var spd_str := "%d" % int(round(speed_kmh))
	draw_string(font, Vector2(center.x - 42.0, center.y + 8.0), spd_str, HORIZONTAL_ALIGNMENT_CENTER, 84.0, 38, Color.WHITE)
	draw_string(font, Vector2(center.x - 34.0, center.y + 32.0), "KM/H", HORIZONTAL_ALIGNMENT_CENTER, 68.0, 16, Color(0.76, 0.82, 0.90))

	# Large Gear Box (34px gear letter!)
	var g_rect := Rect2(Vector2(182.0, 12.0), Vector2(80.0, 68.0))
	var g_col := Color(0.98, 0.56, 0.12, 0.98) if gear_text != "R" else Color(0.92, 0.22, 0.22, 0.98)
	draw_rect(g_rect, Color(0.11, 0.14, 0.20, 0.98), true)
	draw_rect(g_rect, g_col, false, 3.0)
	draw_string(font, Vector2(182.0, 30.0), "GEAR", HORIZONTAL_ALIGNMENT_CENTER, 80.0, 14, Color(0.78, 0.84, 0.90))
	draw_string(font, Vector2(182.0, 69.0), gear_text, HORIZONTAL_ALIGNMENT_CENTER, 80.0, 34, g_col)

	var slope_str := "SLOPE %+d°" % int(round(slope_deg))
	draw_string(font, Vector2(176.0, 102.0), slope_str, HORIZONTAL_ALIGNMENT_CENTER, 92.0, 15, Color(0.90, 0.94, 0.98))

	# Water / Mud / Slip / Air badge (15px bold!)
	var badge_txt := "4WD GRIP"
	var badge_col := Color(0.16, 0.68, 0.38, 0.96)
	if water_warning:
		badge_txt = "RIVER %.1fm" % water_depth_m
		badge_col = Color(0.08, 0.56, 0.88, 0.98)
	elif air_warning:
		badge_txt = "AIRBORNE"
		badge_col = Color(0.22, 0.62, 0.96, 0.96)
	elif mud_warning:
		badge_txt = "MUD SLIP"
		badge_col = Color(0.84, 0.44, 0.12, 0.96)
	elif slip_warning:
		badge_txt = "SPIN"
		badge_col = Color(0.94, 0.68, 0.12, 0.96)

	var b_rect := Rect2(Vector2(176.0, 110.0), Vector2(92.0, 28.0))
	draw_rect(b_rect, badge_col, true)
	draw_string(font, Vector2(176.0, 130.0), badge_txt, HORIZONTAL_ALIGNMENT_CENTER, 92.0, 14, Color.WHITE)
