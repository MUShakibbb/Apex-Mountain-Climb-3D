class_name HUDController
extends CanvasLayer

signal recover_requested()
signal camera_cycle_requested()
signal camera_preset_selected(preset_idx: int)
signal camera_zoom_changed(delta_zoom: float)
signal restart_requested()
signal main_menu_requested()
signal next_level_requested()
signal garage_requested()

var touch_throttle: float = 0.0
var touch_brake: float = 0.0
var touch_steer: float = 0.0
var touch_handbrake: float = 0.0
var touch_nitro: float = 0.0

var qa_override_active: bool = false
var qa_throttle: float = 0.0
var qa_brake: float = 0.0
var qa_steer: float = 0.0
var qa_handbrake: float = 0.0
var qa_nitro: float = 0.0

var _hud_root: Control
var _speedo: SpeedometerWidget
var _dist_lbl: Label
var _alt_lbl: Label
var _fps_ping_lbl: Label
var _mp_rank_lbl: Label
var _progress_bar: ProgressBar
var _coins_lbl: Label
var _score_lbl: Label
var _cam_btn: Button
var _toast_lbl: Label
var _countdown_lbl: Label
var _toast_timer: float = 0.0

var _pad_left: PanelContainer
var _pad_right: PanelContainer
var _pad_brake: PanelContainer
var _pad_handbrake: PanelContainer
var _pad_nitro: PanelContainer
var _pad_nitro_lbl: Label
var _pad_gas: PanelContainer

var _active_touches: Dictionary = {}
var _mouse_down: bool = false
var _mouse_pos: Vector2 = Vector2.ZERO

var _overturn_banner: PanelContainer
var _pause_modal: PanelContainer
var _pause_cam_btns: Array[Button] = []
var _victory_modal: PanelContainer
var _victory_title_lbl: Label
var _victory_details_lbl: Label
var _victory_stars_lbl: Label
var _next_lvl_btn: Button


func _ready() -> void:
	layer = 2
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_hud()


func _build_hud() -> void:
	_hud_root = Control.new()
	_hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud_root.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_hud_root)

	# 1. MODERN ASPHALT-STYLE TOP TELEMETRY BAR
	var top_margin := MarginContainer.new()
	top_margin.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_margin.add_theme_constant_override("margin_left", 16)
	top_margin.add_theme_constant_override("margin_right", 16)
	top_margin.add_theme_constant_override("margin_top", 10)
	_hud_root.add_child(top_margin)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 8)
	top_margin.add_child(top_row)

	var dist_card := PanelContainer.new()
	dist_card.add_theme_stylebox_override("panel", UIThemeHelper.make_panel_style(UIThemeHelper.COL_BG_DARK, Color(1, 1, 1, 0.22), 12, 2))
	var dist_v := VBoxContainer.new()
	dist_v.add_theme_constant_override("separation", 1)
	_dist_lbl = UIThemeHelper.make_label("0 / 1200 m", 19, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT, true)
	_alt_lbl = UIThemeHelper.make_label("ALT +0m  •  00:00", 14, UIThemeHelper.COL_MUTED)
	dist_v.add_child(_dist_lbl)
	dist_v.add_child(_alt_lbl)
	dist_card.add_child(dist_v)
	top_row.add_child(dist_card)

	var prog_card := PanelContainer.new()
	prog_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prog_card.add_theme_stylebox_override("panel", UIThemeHelper.make_panel_style(UIThemeHelper.COL_BG_DARK, Color(0.10, 0.78, 1.0, 0.35), 12, 2))
	var prog_v := VBoxContainer.new()
	prog_v.add_theme_constant_override("separation", 4)
	var prog_hdr := HBoxContainer.new()
	_mp_rank_lbl = UIThemeHelper.make_label("STAGE 1", 15, Color(0.28, 0.92, 1.0))
	_mp_rank_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fps_ping_lbl = UIThemeHelper.make_label("60 FPS", 15, UIThemeHelper.COL_SUCCESS, HORIZONTAL_ALIGNMENT_RIGHT)
	prog_hdr.add_child(_mp_rank_lbl)
	prog_hdr.add_child(_fps_ping_lbl)
	_progress_bar = UIThemeHelper.make_stat_bar(0.0, UIThemeHelper.COL_NITRO)
	_progress_bar.custom_minimum_size = Vector2(140, 13)
	prog_v.add_child(prog_hdr)
	prog_v.add_child(_progress_bar)
	prog_card.add_child(prog_v)
	top_row.add_child(prog_card)

	var score_card := PanelContainer.new()
	score_card.add_theme_stylebox_override("panel", UIThemeHelper.make_panel_style(UIThemeHelper.COL_BG_DARK, Color(1, 1, 1, 0.22), 12, 2))
	var score_v := VBoxContainer.new()
	score_v.add_theme_constant_override("separation", 1)
	_coins_lbl = UIThemeHelper.make_label("CASH: ∞", 18, UIThemeHelper.COL_ACCENT_GOLD, HORIZONTAL_ALIGNMENT_RIGHT, true)
	_score_lbl = UIThemeHelper.make_label("PTS 0", 14, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT)
	score_v.add_child(_coins_lbl)
	score_v.add_child(_score_lbl)
	score_card.add_child(score_v)
	top_row.add_child(score_card)

	_cam_btn = Button.new()
	_cam_btn.text = "CAM: CHASE"
	UIThemeHelper.style_button(_cam_btn, Color(0.12, 0.42, 0.72), Vector2(130, 56), 15)
	_cam_btn.pressed.connect(func() -> void:
		_click()
		camera_cycle_requested.emit()
	)
	top_row.add_child(_cam_btn)

	var rec_btn := Button.new()
	rec_btn.text = "RESET"
	UIThemeHelper.style_button(rec_btn, Color(0.74, 0.38, 0.10), Vector2(96, 56), 17)
	rec_btn.pressed.connect(func() -> void:
		_click()
		recover_requested.emit()
	)
	top_row.add_child(rec_btn)

	var pause_btn := Button.new()
	pause_btn.text = "II"
	UIThemeHelper.style_button(pause_btn, Color(0.22, 0.27, 0.36), Vector2(60, 56), 21, true)
	pause_btn.pressed.connect(func() -> void:
		_click()
		set_paused(true)
	)
	top_row.add_child(pause_btn)

	# 2. TOP-LEFT ASPHALT-STYLE SPEEDOMETER CLUSTER + TOAST, COUNTDOWN & OVERTURN PROMPT
	# Docked cleanly below the top-left Distance/Alt card so the entire center 3D viewport (car, wheels,
	# taillights, twin Nitro flames, and 3D cockpit steering wheel) is 100% unobstructed!
	_speedo = SpeedometerWidget.new()
	_speedo.position = Vector2(16, 78)
	_hud_root.add_child(_speedo)

	_toast_lbl = UIThemeHelper.make_label("", 18, UIThemeHelper.COL_ACCENT_GOLD, HORIZONTAL_ALIGNMENT_CENTER, true)
	_toast_lbl.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_toast_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_toast_lbl.offset_left = 326
	_toast_lbl.offset_right = -24
	_toast_lbl.offset_top = 80
	_toast_lbl.offset_bottom = 136
	_toast_lbl.visible = false
	_hud_root.add_child(_toast_lbl)

	_countdown_lbl = UIThemeHelper.make_label("", 66, UIThemeHelper.COL_ACCENT_GOLD, HORIZONTAL_ALIGNMENT_CENTER, true)
	_countdown_lbl.set_anchors_preset(Control.PRESET_CENTER)
	_countdown_lbl.offset_left = -320
	_countdown_lbl.offset_right = 320
	_countdown_lbl.offset_top = -60
	_countdown_lbl.offset_bottom = 60
	_countdown_lbl.pivot_offset = Vector2(320, 60)
	_countdown_lbl.visible = false
	_hud_root.add_child(_countdown_lbl)

	_overturn_banner = PanelContainer.new()
	_overturn_banner.set_anchors_preset(Control.PRESET_CENTER)
	_overturn_banner.offset_left = -220
	_overturn_banner.offset_right = 220
	_overturn_banner.offset_top = -135
	_overturn_banner.offset_bottom = -5
	_overturn_banner.visible = false
	_overturn_banner.add_theme_stylebox_override("panel", UIThemeHelper.make_panel_style(Color(0.24, 0.05, 0.06, 0.94), UIThemeHelper.COL_DANGER, 16, 3))
	var ov_v := VBoxContainer.new()
	ov_v.alignment = BoxContainer.ALIGNMENT_CENTER
	ov_v.add_theme_constant_override("separation", 10)
	ov_v.add_child(UIThemeHelper.make_label("VEHICLE OVERTURNED!", 22, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, true))
	var ov_btn := Button.new()
	ov_btn.text = "TAP TO RECOVER"
	UIThemeHelper.style_button(ov_btn, UIThemeHelper.COL_ACCENT, Vector2(300, 54), 21, true)
	ov_btn.pressed.connect(func() -> void:
		_click()
		recover_requested.emit()
	)
	ov_v.add_child(ov_btn)
	_overturn_banner.add_child(ov_v)
	_hud_root.add_child(_overturn_banner)

	# 3. ERGONOMIC SMARTPHONE TOUCH CONTROLS (center driving corridor kept 100% clear!)
	var bot_margin := MarginContainer.new()
	bot_margin.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bot_margin.offset_top = -238
	bot_margin.add_theme_constant_override("margin_left", 20)
	bot_margin.add_theme_constant_override("margin_right", 20)
	bot_margin.add_theme_constant_override("margin_bottom", 16)
	_hud_root.add_child(bot_margin)

	var bot_row := HBoxContainer.new()
	bot_row.add_theme_constant_override("separation", 12)
	bot_margin.add_child(bot_row)

	var steer_row := HBoxContainer.new()
	steer_row.size_flags_vertical = Control.SIZE_SHRINK_END
	steer_row.add_theme_constant_override("separation", 14)
	_pad_left = _make_touch_pad("◀\nLEFT", Vector2(144, 134), Color(0.09, 0.16, 0.26, 0.84), 22)
	_pad_right = _make_touch_pad("▶\nRIGHT", Vector2(144, 134), Color(0.09, 0.16, 0.26, 0.84), 22)
	steer_row.add_child(_pad_left)
	steer_row.add_child(_pad_right)
	bot_row.add_child(steer_row)

	var center_spacer := Control.new()
	center_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bot_row.add_child(center_spacer)

	var pedals_row := HBoxContainer.new()
	pedals_row.size_flags_vertical = Control.SIZE_SHRINK_END
	pedals_row.add_theme_constant_override("separation", 12)

	_pad_handbrake = _make_touch_pad("DRIFT", Vector2(100, 118), Color(0.48, 0.26, 0.08, 0.86), 19)
	_pad_brake = _make_touch_pad("▼\nBRAKE", Vector2(128, 134), Color(0.62, 0.12, 0.14, 0.86), 21)

	var gas_nitro_col := VBoxContainer.new()
	gas_nitro_col.size_flags_vertical = Control.SIZE_SHRINK_END
	gas_nitro_col.add_theme_constant_override("separation", 10)
	_pad_nitro = _make_touch_pad("⚡ NITRO", Vector2(154, 72), Color(0.04, 0.56, 0.90, 0.90), 20)
	_pad_nitro_lbl = _pad_nitro.get_child(0) as Label
	_pad_gas = _make_touch_pad("▲\nGAS", Vector2(154, 134), Color(0.10, 0.58, 0.28, 0.88), 24)
	gas_nitro_col.add_child(_pad_nitro)
	gas_nitro_col.add_child(_pad_gas)

	pedals_row.add_child(_pad_handbrake)
	pedals_row.add_child(_pad_brake)
	pedals_row.add_child(gas_nitro_col)
	bot_row.add_child(pedals_row)

	_build_pause_modal()
	_build_victory_modal()


func set_camera_mode_badge(mode_idx: int, _mode_name: String) -> void:
	var short_names := ["CHASE", "CLOSE", "HOOD", "COCKPIT", "CINEMA"]
	var s_lbl: String = short_names[clampi(mode_idx, 0, short_names.size() - 1)]
	if _cam_btn != null:
		_cam_btn.text = "CAM: %s" % s_lbl
	# In First-Person Cockpit mode, hide duplicate 2D center dial so the 3D steering wheel & live 3D gauges are 100% unobstructed!
	if _speedo != null:
		_speedo.visible = (mode_idx != 3)
	for i in range(_pause_cam_btns.size()):
		UIThemeHelper.style_button(_pause_cam_btns[i], UIThemeHelper.COL_ACCENT if i == mode_idx else Color(0.16, 0.24, 0.36), Vector2(82, 42), 13)


func _make_touch_pad(title: String, min_sz: Vector2, bg_col: Color, font_sz: int) -> PanelContainer:
	var pad := PanelContainer.new()
	pad.custom_minimum_size = min_sz
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.set_meta("base_color", bg_col)
	pad.add_theme_stylebox_override("panel", UIThemeHelper.make_panel_style(bg_col, Color(1, 1, 1, 0.36), 16, 2))
	var lbl := UIThemeHelper.make_label(title, font_sz, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, true)
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pad.add_child(lbl)
	return pad


func _set_pad_visual_pressed(pad: PanelContainer, pressed: bool, highlight_border: Color = UIThemeHelper.COL_ACCENT_GOLD) -> void:
	if pad == null:
		return
	var base: Color = pad.get_meta("base_color")
	var style: StyleBoxFlat = pad.get_theme_stylebox("panel") as StyleBoxFlat
	if style != null:
		style.bg_color = base.lightened(0.28) if pressed else base
		style.border_color = highlight_border if pressed else Color(1, 1, 1, 0.34)


func _input(event: InputEvent) -> void:
	if get_tree().paused or (_victory_modal != null and _victory_modal.visible):
		_active_touches.clear()
		_mouse_down = false
		_recompute_touch_axes()
		return

	var inv_canvas := _hud_root.get_global_transform_with_canvas().affine_inverse()

	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_active_touches[st.index] = inv_canvas * st.position
		else:
			_active_touches.erase(st.index)
		_recompute_touch_axes()
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		_active_touches[sd.index] = inv_canvas * sd.position
		_recompute_touch_axes()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_mouse_down = mb.pressed
			_mouse_pos = inv_canvas * mb.position
			_recompute_touch_axes()
	elif event is InputEventMouseMotion and _mouse_down:
		var mm := event as InputEventMouseMotion
		_mouse_pos = inv_canvas * mm.position
		_recompute_touch_axes()


func _recompute_touch_axes() -> void:
	var hit_left := false
	var hit_right := false
	var hit_brake := false
	var hit_hb := false
	var hit_nitro := false
	var hit_gas := false

	var r_left := _pad_left.get_global_rect().grow(10.0)
	var r_right := _pad_right.get_global_rect().grow(10.0)
	var r_brake := _pad_brake.get_global_rect().grow(8.0)
	var r_hb := _pad_handbrake.get_global_rect().grow(8.0)
	var r_nitro := _pad_nitro.get_global_rect().grow(6.0)
	var r_gas := _pad_gas.get_global_rect().grow(8.0)

	var points: Array[Vector2] = []
	for k in _active_touches.keys():
		points.append(_active_touches[k])
	if _mouse_down and _active_touches.is_empty():
		points.append(_mouse_pos)

	for p in points:
		if r_left.has_point(p):
			hit_left = true
		if r_right.has_point(p):
			hit_right = true
		if r_brake.has_point(p):
			hit_brake = true
		if r_hb.has_point(p):
			hit_hb = true
		if r_nitro.has_point(p):
			hit_nitro = true
		if r_gas.has_point(p):
			hit_gas = true

	touch_steer = (-1.0 if hit_left else 0.0) + (1.0 if hit_right else 0.0)
	touch_brake = 1.0 if hit_brake else 0.0
	touch_handbrake = 1.0 if hit_hb else 0.0
	touch_nitro = 1.0 if hit_nitro else 0.0
	touch_throttle = 1.0 if (hit_gas or hit_nitro) else 0.0

	_set_pad_visual_pressed(_pad_left, hit_left)
	_set_pad_visual_pressed(_pad_right, hit_right)
	_set_pad_visual_pressed(_pad_brake, hit_brake)
	_set_pad_visual_pressed(_pad_handbrake, hit_hb)
	_set_pad_visual_pressed(_pad_nitro, hit_nitro, UIThemeHelper.COL_NITRO)
	_set_pad_visual_pressed(_pad_gas, hit_gas)


func get_combined_inputs() -> Dictionary:
	if qa_override_active:
		return {
			"throttle": qa_throttle,
			"brake": qa_brake,
			"steer": qa_steer,
			"handbrake": qa_handbrake,
			"nitro": qa_nitro,
		}

	var k_gas := Input.get_action_strength("throttle")
	var k_brk := Input.get_action_strength("brake")
	var k_steer := Input.get_action_strength("steer_right") - Input.get_action_strength("steer_left")
	var k_hb := Input.get_action_strength("handbrake")
	var k_nit := Input.get_action_strength("nitro") if InputMap.has_action("nitro") else 0.0

	return {
		"throttle": clampf(maxf(touch_throttle, k_gas), 0.0, 1.0),
		"brake": clampf(maxf(touch_brake, k_brk), 0.0, 1.0),
		"steer": clampf(touch_steer if absf(touch_steer) > 0.05 else k_steer, -1.0, 1.0),
		"handbrake": clampf(maxf(touch_handbrake, k_hb), 0.0, 1.0),
		"nitro": clampf(maxf(touch_nitro, k_nit), 0.0, 1.0),
	}


func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0 and _toast_lbl != null:
			_toast_lbl.visible = false

	if Input.is_action_just_pressed("recover") and not get_tree().paused:
		recover_requested.emit()
	if Input.is_action_just_pressed("camera_cycle") and not get_tree().paused:
		camera_cycle_requested.emit()


func set_countdown_banner(txt: String) -> void:
	if _countdown_lbl == null:
		return
	_countdown_lbl.text = txt
	_countdown_lbl.visible = not txt.is_empty()
	if not txt.is_empty():
		var col := UIThemeHelper.COL_SUCCESS if "GO" in txt else UIThemeHelper.COL_ACCENT_GOLD
		_countdown_lbl.add_theme_color_override("font_color", col)
		_countdown_lbl.scale = Vector2(1.26, 1.26)
		var tw := create_tween()
		tw.tween_property(_countdown_lbl, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func update_hud(vehicle: OffroadVehicle, progress_info: Dictionary, elapsed_sec: float, score: int, stage_title: String = "", mp_rank_text: String = "") -> void:
	if vehicle != null and _speedo != null:
		var redline := maxf(2000.0, float(vehicle.spec.get("redline_rpm", 7200.0)))
		var idle := float(vehicle.spec.get("idle_rpm", 950.0))
		var rpm_norm := (vehicle.engine_rpm - idle) / maxf(500.0, redline - idle)
		_speedo.update_telemetry(
			vehicle.speed_kmh,
			rpm_norm,
			vehicle.get_gear_label(),
			vehicle.slope_deg,
			vehicle.nitro_charge,
			vehicle.is_nitro_active,
			vehicle.max_wheel_slip > 0.36,
			vehicle.is_in_mud,
			vehicle.is_in_water,
			vehicle.water_depth_m,
			vehicle.is_airborne
		)
		if _pad_nitro_lbl != null:
			_pad_nitro_lbl.text = "⚡ NITRO %d%%" % int(roundf(vehicle.nitro_charge))

	var dist_m := int(roundf(float(progress_info.get("distance_m", 0.0))))
	var total_m := int(roundf(float(progress_info.get("total_m", 1200.0)) * 0.965))
	var alt_m := int(roundf(float(progress_info.get("altitude_m", 0.0))))
	var prog := float(progress_info.get("progress", 0.0)) * 100.0

	_dist_lbl.text = "%d / %d m" % [mini(dist_m, total_m), total_m]
	var mins := int(elapsed_sec) / 60
	var secs := fmod(elapsed_sec, 60.0)
	_alt_lbl.text = "ALT %+dm  •  %02d:%04.1f" % [alt_m, mins, secs]
	_progress_bar.value = prog
	_coins_lbl.text = "CASH: ∞"
	_score_lbl.text = "PTS %d" % score

	if not mp_rank_text.is_empty():
		_mp_rank_lbl.text = mp_rank_text
	elif not stage_title.is_empty():
		_mp_rank_lbl.text = stage_title
	else:
		_mp_rank_lbl.text = String(vehicle.spec.get("name", "SOLO")) if vehicle != null else "SOLO"

	var show_fps := bool(GameState.settings.get("show_fps", true)) if GameState != null else true
	if show_fps:
		var fps := Engine.get_frames_per_second()
		if MultiplayerManager != null and MultiplayerManager.is_multiplayer_active() and MultiplayerManager.ping_ms > 0:
			_fps_ping_lbl.text = "%d FPS • %dms" % [fps, MultiplayerManager.ping_ms]
		else:
			_fps_ping_lbl.text = "%d FPS" % fps
	else:
		_fps_ping_lbl.text = "360° LOOP" if ("FREE ROAM" in stage_title) else "FINISH ▶"


func show_toast(msg: String, duration: float = 2.4) -> void:
	if _toast_lbl == null:
		return
	_toast_lbl.text = msg
	_toast_lbl.visible = true
	_toast_timer = duration


func set_overturn_prompt(visible_now: bool) -> void:
	if _overturn_banner != null:
		_overturn_banner.visible = visible_now


func _build_pause_modal() -> void:
	_pause_modal = PanelContainer.new()
	_pause_modal.set_anchors_preset(Control.PRESET_CENTER)
	_pause_modal.offset_left = -280
	_pause_modal.offset_right = 280
	_pause_modal.offset_top = -235
	_pause_modal.offset_bottom = 235
	_pause_modal.visible = false
	_pause_modal.add_theme_stylebox_override("panel", UIThemeHelper.make_panel_style(UIThemeHelper.COL_BG_DARK, UIThemeHelper.COL_NITRO, 18, 3))
	_hud_root.add_child(_pause_modal)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 10)
	_pause_modal.add_child(vbox)

	vbox.add_child(UIThemeHelper.make_label("RACE PAUSED", 26, UIThemeHelper.COL_ACCENT_GOLD, HORIZONTAL_ALIGNMENT_CENTER, true))

	var res_btn := Button.new()
	res_btn.text = "▶  RESUME RACE"
	UIThemeHelper.style_button(res_btn, UIThemeHelper.COL_SUCCESS, Vector2(440, 52), 21, true)
	res_btn.pressed.connect(func() -> void:
		_click()
		set_paused(false)
	)
	vbox.add_child(res_btn)

	# Direct 5-Camera Mode Quick-Selector Bar inside Pause!
	vbox.add_child(UIThemeHelper.make_label("SELECT CAMERA VIEW", 14, UIThemeHelper.COL_NITRO, HORIZONTAL_ALIGNMENT_CENTER))
	var cam_modes_row := HBoxContainer.new()
	cam_modes_row.alignment = BoxContainer.ALIGNMENT_CENTER
	cam_modes_row.add_theme_constant_override("separation", 6)
	var mode_labels := ["CHASE", "CLOSE", "HOOD", "COCKPIT", "CINEMA"]
	_pause_cam_btns.clear()
	for idx in range(mode_labels.size()):
		var mb := Button.new()
		mb.text = mode_labels[idx]
		UIThemeHelper.style_button(mb, Color(0.16, 0.24, 0.36), Vector2(84, 42), 13)
		var cap_idx := idx
		mb.pressed.connect(func() -> void:
			_click()
			camera_preset_selected.emit(cap_idx)
		)
		cam_modes_row.add_child(mb)
		_pause_cam_btns.append(mb)
	vbox.add_child(cam_modes_row)

	var cam_row := HBoxContainer.new()
	cam_row.alignment = BoxContainer.ALIGNMENT_CENTER
	cam_row.add_theme_constant_override("separation", 10)
	var zoom_in := Button.new()
	zoom_in.text = "ZOOM IN (-)"
	UIThemeHelper.style_button(zoom_in, Color(0.18, 0.36, 0.58), Vector2(215, 42), 15)
	zoom_in.pressed.connect(func() -> void:
		_click()
		camera_zoom_changed.emit(-0.9)
	)
	var zoom_out := Button.new()
	zoom_out.text = "ZOOM OUT (+)"
	UIThemeHelper.style_button(zoom_out, Color(0.18, 0.36, 0.58), Vector2(215, 42), 15)
	zoom_out.pressed.connect(func() -> void:
		_click()
		camera_zoom_changed.emit(0.9)
	)
	cam_row.add_child(zoom_in)
	cam_row.add_child(zoom_out)
	vbox.add_child(cam_row)

	var rec_btn := Button.new()
	rec_btn.text = "RECOVER TO CHECKPOINT"
	UIThemeHelper.style_button(rec_btn, Color(0.72, 0.38, 0.10), Vector2(440, 46), 18)
	rec_btn.pressed.connect(func() -> void:
		_click()
		set_paused(false)
		recover_requested.emit()
	)
	vbox.add_child(rec_btn)

	var rst_btn := Button.new()
	rst_btn.text = "RESTART STAGE"
	UIThemeHelper.style_button(rst_btn, Color(0.24, 0.30, 0.40), Vector2(440, 46), 18)
	rst_btn.pressed.connect(func() -> void:
		_click()
		set_paused(false)
		restart_requested.emit()
	)
	vbox.add_child(rst_btn)

	var menu_btn := Button.new()
	menu_btn.text = "EXIT TO MAIN MENU"
	UIThemeHelper.style_button(menu_btn, Color(0.50, 0.16, 0.18), Vector2(440, 46), 18)
	menu_btn.pressed.connect(func() -> void:
		_click()
		set_paused(false)
		main_menu_requested.emit()
	)
	vbox.add_child(menu_btn)


func set_paused(paused: bool) -> void:
	var is_mp := (MultiplayerManager != null and MultiplayerManager.is_multiplayer_active())
	if not is_mp:
		get_tree().paused = paused
	if _pause_modal != null:
		_pause_modal.visible = paused


func _build_victory_modal() -> void:
	_victory_modal = PanelContainer.new()
	_victory_modal.set_anchors_preset(Control.PRESET_CENTER)
	_victory_modal.offset_left = -315
	_victory_modal.offset_right = 315
	_victory_modal.offset_top = -230
	_victory_modal.offset_bottom = 230
	_victory_modal.visible = false
	_victory_modal.add_theme_stylebox_override("panel", UIThemeHelper.make_panel_style(UIThemeHelper.COL_BG_DARK, UIThemeHelper.COL_SUCCESS, 20, 3))
	_hud_root.add_child(_victory_modal)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 10)
	_victory_modal.add_child(vbox)

	_victory_title_lbl = UIThemeHelper.make_label("STAGE CONQUERED!", 30, UIThemeHelper.COL_SUCCESS, HORIZONTAL_ALIGNMENT_CENTER, true)
	vbox.add_child(_victory_title_lbl)

	_victory_stars_lbl = UIThemeHelper.make_label("★ ★ ★", 38, UIThemeHelper.COL_ACCENT_GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	vbox.add_child(_victory_stars_lbl)

	_victory_details_lbl = UIThemeHelper.make_label("", 18, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	_victory_details_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_victory_details_lbl)

	var btn_row1 := HBoxContainer.new()
	btn_row1.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row1.add_theme_constant_override("separation", 12)
	_next_lvl_btn = Button.new()
	_next_lvl_btn.text = "NEXT LEVEL ▶"
	UIThemeHelper.style_button(_next_lvl_btn, UIThemeHelper.COL_ACCENT, Vector2(250, 58), 22, true)
	_next_lvl_btn.pressed.connect(func() -> void:
		_click()
		next_level_requested.emit()
	)
	var gar_btn := Button.new()
	gar_btn.text = "CAR DEALER"
	UIThemeHelper.style_button(gar_btn, Color(0.14, 0.44, 0.74), Vector2(200, 58), 20)
	gar_btn.pressed.connect(func() -> void:
		_click()
		garage_requested.emit()
	)
	btn_row1.add_child(_next_lvl_btn)
	btn_row1.add_child(gar_btn)
	vbox.add_child(btn_row1)

	var btn_row2 := HBoxContainer.new()
	btn_row2.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row2.add_theme_constant_override("separation", 12)
	var rep_btn := Button.new()
	rep_btn.text = "REPLAY"
	UIThemeHelper.style_button(rep_btn, Color(0.24, 0.30, 0.40), Vector2(220, 50), 19)
	rep_btn.pressed.connect(func() -> void:
		_click()
		restart_requested.emit()
	)
	var hm_btn := Button.new()
	hm_btn.text = "MAIN MENU"
	UIThemeHelper.style_button(hm_btn, Color(0.24, 0.28, 0.34), Vector2(220, 50), 19)
	hm_btn.pressed.connect(func() -> void:
		_click()
		main_menu_requested.emit()
	)
	btn_row2.add_child(rep_btn)
	btn_row2.add_child(hm_btn)
	vbox.add_child(btn_row2)


func show_victory(stars: int, elapsed_sec: float, par_sec: float, score: int, run_coins: int, has_next_level: bool, next_btn_label: String, mp_standings_text: String = "") -> void:
	_overturn_banner.visible = false
	_victory_stars_lbl.text = "★ ".repeat(stars) + "☆ ".repeat(3 - stars)
	var txt := "Finish Time: %.1fs (3★ Target: %.0fs)  •  Score: %d\nGold Coins Collected: +%d  •  Wallet: INFINITE CASH (∞)" % [
		elapsed_sec, par_sec, score, run_coins
	]
	if not mp_standings_text.is_empty():
		_victory_title_lbl.text = "MULTIPLAYER RACE FINISH!"
		txt += "\n\n" + mp_standings_text
	else:
		_victory_title_lbl.text = "SUMMIT CONQUERED! (%d★)" % stars
	_victory_details_lbl.text = txt
	_next_lvl_btn.text = next_btn_label if not next_btn_label.is_empty() else "NEXT LEVEL ▶"
	_next_lvl_btn.visible = has_next_level and (MultiplayerManager == null or not MultiplayerManager.is_multiplayer_active())
	_victory_modal.visible = true


func _click() -> void:
	if AudioManager != null:
		AudioManager.play_sfx("click", 1.0, -6.0)
