class_name GaragePanel
extends PanelContainer

signal vehicle_preview_changed(vehicle_id: String)
signal launch_requested(vehicle_id: String, is_test_drive: bool)
signal back_requested()

var _vehicles: Array[Dictionary] = []
var _preview_idx: int = 0

var _quick_pills_row: HBoxContainer
var _title_lbl: Label
var _cat_lbl: Label
var _tagline_lbl: Label
var _specs_lbl: Label
var _stat_bars: Dictionary = {}
var _upgrade_buttons: Dictionary = {}
var _upgrade_labels: Dictionary = {}
var _primary_action_btn: Button
var _test_drive_btn: Button
var _status_badge: Label


func _ready() -> void:
	_vehicles = VehicleCatalog.get_all_vehicles()
	add_theme_stylebox_override("panel", UIThemeHelper.make_panel_style(UIThemeHelper.COL_BG_CARD, Color(1, 1, 1, 0.20), 16, 2))
	_build_ui()
	if GameState != null:
		GameState.coins_changed.connect(func(_c: int) -> void: refresh())
		GameState.progression_updated.connect(refresh)
	select_current_equipped()


func select_current_equipped() -> void:
	if GameState != null:
		for i in range(_vehicles.size()):
			if String(_vehicles[i]["id"]) == GameState.selected_vehicle_id:
				_preview_idx = i
				break
	refresh()


func _build_ui() -> void:
	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 8)
	add_child(root_v)

	# 1-Tap God-Tier Quick Selector Pills (NASRULLAH, MAHIR, SAKIB + Classic 4x4s!)
	_quick_pills_row = HBoxContainer.new()
	_quick_pills_row.add_theme_constant_override("separation", 6)
	root_v.add_child(_quick_pills_row)
	for i in range(_vehicles.size()):
		var v_item: Dictionary = _vehicles[i]
		var qb := Button.new()
		var short_name := String(v_item["name"]).split(" ")[0].to_upper()
		qb.text = short_name
		qb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var is_god := bool(v_item.get("is_god_tier", false))
		UIThemeHelper.style_button(qb, Color(0.56, 0.38, 0.08) if is_god else Color(0.20, 0.26, 0.34), Vector2(68, 42), 15)
		var cap_idx: int = i
		qb.pressed.connect(func() -> void:
			_click()
			_preview_idx = cap_idx
			refresh()
			vehicle_preview_changed.emit(get_current_vehicle_id())
		)
		_quick_pills_row.add_child(qb)

	# Header switcher row: [< PREV]  Vehicle Name  [NEXT >]
	var nav_row := HBoxContainer.new()
	nav_row.add_theme_constant_override("separation", 10)
	root_v.add_child(nav_row)

	var prev_btn := Button.new()
	prev_btn.text = "◀"
	UIThemeHelper.style_button(prev_btn, Color(0.22, 0.28, 0.36), Vector2(64, 54), 24)
	prev_btn.pressed.connect(func() -> void:
		_click()
		_preview_idx = (_preview_idx - 1 + _vehicles.size()) % _vehicles.size()
		refresh()
		vehicle_preview_changed.emit(get_current_vehicle_id())
	)
	nav_row.add_child(prev_btn)

	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_theme_constant_override("separation", 1)
	_title_lbl = UIThemeHelper.make_label("SAKIB", 28, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	_cat_lbl = UIThemeHelper.make_label("GOD-TIER", 17, UIThemeHelper.COL_ACCENT_GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	title_box.add_child(_title_lbl)
	title_box.add_child(_cat_lbl)
	nav_row.add_child(title_box)

	var next_btn := Button.new()
	next_btn.text = "▶"
	UIThemeHelper.style_button(next_btn, Color(0.22, 0.28, 0.36), Vector2(64, 54), 24)
	next_btn.pressed.connect(func() -> void:
		_click()
		_preview_idx = (_preview_idx + 1) % _vehicles.size()
		refresh()
		vehicle_preview_changed.emit(get_current_vehicle_id())
	)
	nav_row.add_child(next_btn)

	_tagline_lbl = UIThemeHelper.make_label("", 16, UIThemeHelper.COL_MUTED)
	_tagline_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root_v.add_child(_tagline_lbl)

	_specs_lbl = UIThemeHelper.make_label("", 18, Color(0.90, 0.95, 1.0))
	root_v.add_child(_specs_lbl)

	# 5 Stat bars with large legible labels
	var stats_grid := GridContainer.new()
	stats_grid.columns = 2
	stats_grid.add_theme_constant_override("h_separation", 12)
	stats_grid.add_theme_constant_override("v_separation", 6)
	root_v.add_child(stats_grid)

	var stat_defs := [
		["power", "Power", Color(0.96, 0.45, 0.16)],
		["torque", "Torque", Color(0.98, 0.76, 0.16)],
		["suspension", "Suspension", Color(0.22, 0.74, 0.94)],
		["grip", "Water/Grip", Color(0.24, 0.84, 0.48)],
		["stability", "Stability", Color(0.68, 0.52, 0.96)],
	]
	for sd in stat_defs:
		var lbl := UIThemeHelper.make_label(String(sd[1]), 18, Color.WHITE)
		lbl.custom_minimum_size = Vector2(115, 0)
		var bar := UIThemeHelper.make_stat_bar(95.0, sd[2])
		stats_grid.add_child(lbl)
		stats_grid.add_child(bar)
		_stat_bars[String(sd[0])] = bar

	# 3-Tier Performance Upgrades
	var upg_row := HBoxContainer.new()
	upg_row.add_theme_constant_override("separation", 8)
	root_v.add_child(upg_row)

	for cat_info in [["engine", "ENGINE"], ["suspension", "SUSP"], ["tires", "TIRES"]]:
		var key: String = String(cat_info[0])
		var col_box := VBoxContainer.new()
		col_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col_box.add_theme_constant_override("separation", 3)
		var ulbl := UIThemeHelper.make_label("%s 0/3" % cat_info[1], 16, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
		var ubtn := Button.new()
		UIThemeHelper.style_button(ubtn, Color(0.16, 0.46, 0.72), Vector2(110, 46), 17)
		var captured_key: String = key
		ubtn.pressed.connect(func() -> void:
			_on_upgrade_pressed(captured_key)
		)
		col_box.add_child(ulbl)
		col_box.add_child(ubtn)
		upg_row.add_child(col_box)
		_upgrade_labels[key] = ulbl
		_upgrade_buttons[key] = ubtn

	_status_badge = UIThemeHelper.make_label("", 17, UIThemeHelper.COL_SUCCESS, HORIZONTAL_ALIGNMENT_CENTER)
	root_v.add_child(_status_badge)

	# Bottom action buttons
	var act_row := HBoxContainer.new()
	act_row.add_theme_constant_override("separation", 10)
	root_v.add_child(act_row)

	var back_btn := Button.new()
	back_btn.text = "BACK"
	UIThemeHelper.style_button(back_btn, Color(0.26, 0.30, 0.38), Vector2(106, 56), 20)
	back_btn.pressed.connect(func() -> void:
		_click()
		back_requested.emit()
	)
	act_row.add_child(back_btn)

	_test_drive_btn = Button.new()
	_test_drive_btn.text = "TEST DRIVE"
	UIThemeHelper.style_button(_test_drive_btn, UIThemeHelper.COL_INFO, Vector2(140, 56), 19)
	_test_drive_btn.pressed.connect(func() -> void:
		_click()
		launch_requested.emit(get_current_vehicle_id(), true)
	)
	act_row.add_child(_test_drive_btn)

	_primary_action_btn = Button.new()
	_primary_action_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIThemeHelper.style_button(_primary_action_btn, UIThemeHelper.COL_ACCENT, Vector2(180, 56), 22)
	_primary_action_btn.pressed.connect(_on_primary_action)
	act_row.add_child(_primary_action_btn)


func get_current_vehicle_id() -> String:
	if _vehicles.is_empty():
		return "sakib"
	return String(_vehicles[_preview_idx]["id"])


func refresh() -> void:
	if _vehicles.is_empty():
		return
	var base_v: Dictionary = _vehicles[_preview_idx]
	var vid := String(base_v["id"])
	var upgs := {"engine": 0, "suspension": 0, "tires": 0}
	var unlocked := true
	var coins_avail := 0
	if GameState != null:
		unlocked = GameState.is_vehicle_unlocked(vid)
		coins_avail = GameState.coins
		upgs = {
			"engine": GameState.get_upgrade_level(vid, "engine"),
			"suspension": GameState.get_upgrade_level(vid, "suspension"),
			"tires": GameState.get_upgrade_level(vid, "tires"),
		}

	var cfg := VehicleCatalog.get_configured_vehicle(vid, upgs)
	_title_lbl.text = String(cfg["name"])
	_cat_lbl.text = String(cfg["category"])
	_tagline_lbl.text = String(cfg["tagline"])
	_specs_lbl.text = "%d kg  •  %d N·m Torque  •  %d cm Travel" % [
		int(cfg["mass_kg"]),
		int(cfg["peak_torque_nm"]),
		int(round(float(cfg["suspension_travel"]) * 100.0))
	]

	var ui_s: Dictionary = cfg.get("ui_stats", {})
	(_stat_bars["power"] as ProgressBar).value = minf(100.0, float(ui_s.get("power", 70)) + float(upgs["engine"]) * 4.0)
	(_stat_bars["torque"] as ProgressBar).value = minf(100.0, float(ui_s.get("torque", 70)) + float(upgs["engine"]) * 4.0)
	(_stat_bars["suspension"] as ProgressBar).value = minf(100.0, float(ui_s.get("suspension", 70)) + float(upgs["suspension"]) * 4.0)
	(_stat_bars["grip"] as ProgressBar).value = minf(100.0, float(ui_s.get("grip", 70)) + float(upgs["tires"]) * 4.0)
	(_stat_bars["stability"] as ProgressBar).value = minf(100.0, float(ui_s.get("stability", 70)) + float(upgs["suspension"]) * 2.5)

	for cat_pair in [["engine", "ENG"], ["suspension", "SUSP"], ["tires", "TIRE"]]:
		var k: String = String(cat_pair[0])
		var lvl := int(upgs[k])
		(_upgrade_labels[k] as Label).text = "%s %d/3" % [cat_pair[1], lvl]
		var ubtn: Button = _upgrade_buttons[k]
		if not unlocked:
			ubtn.text = "LOCKED"
			ubtn.disabled = true
		elif lvl >= 3:
			ubtn.text = "MAX"
			ubtn.disabled = true
		else:
			var cost := GameState.get_upgrade_cost(lvl) if GameState != null else 150
			ubtn.text = "+%d 🪙" % cost
			ubtn.disabled = (coins_avail < cost)

	if unlocked:
		_test_drive_btn.visible = false
		var is_equipped := (GameState != null and GameState.selected_vehicle_id == vid)
		_status_badge.text = "★ EQUIPPED & READY TO RACE" if is_equipped else "✓ UNLOCKED"
		_status_badge.add_theme_color_override("font_color", UIThemeHelper.COL_ACCENT_GOLD if bool(cfg.get("is_god_tier", false)) else UIThemeHelper.COL_SUCCESS)
		_primary_action_btn.disabled = false
		_primary_action_btn.text = "RACE NOW ▶" if is_equipped else "EQUIP CAR"
		UIThemeHelper.style_button(_primary_action_btn, UIThemeHelper.COL_SUCCESS if is_equipped else UIThemeHelper.COL_ACCENT, Vector2(180, 56), 22)
	else:
		_test_drive_btn.visible = true
		var cost := int(base_v.get("unlock_cost", 300))
		_status_badge.text = String(base_v.get("unlock_hint", "Unlock with Coins"))
		_status_badge.add_theme_color_override("font_color", UIThemeHelper.COL_ACCENT_GOLD)
		_primary_action_btn.text = "UNLOCK (%d 🪙)" % cost
		_primary_action_btn.disabled = (coins_avail < cost)
		UIThemeHelper.style_button(_primary_action_btn, UIThemeHelper.COL_ACCENT, Vector2(180, 56), 20)


func _on_upgrade_pressed(category: String) -> void:
	if GameState == null:
		return
	var vid := get_current_vehicle_id()
	if GameState.purchase_upgrade(vid, category):
		if AudioManager != null:
			AudioManager.play_sfx("coin", 1.12, -4.0)
		refresh()
		vehicle_preview_changed.emit(vid)


func _on_primary_action() -> void:
	if GameState == null:
		return
	var base_v: Dictionary = _vehicles[_preview_idx]
	var vid := String(base_v["id"])
	if GameState.is_vehicle_unlocked(vid):
		_click()
		if GameState.selected_vehicle_id == vid:
			launch_requested.emit(vid, false)
		else:
			GameState.selected_vehicle_id = vid
			GameState.is_test_drive = false
			GameState.save_game()
			if MultiplayerManager != null:
				MultiplayerManager.update_local_selection()
			refresh()
			vehicle_preview_changed.emit(vid)
	else:
		var cost := int(base_v.get("unlock_cost", 300))
		if GameState.unlock_vehicle(vid, cost):
			GameState.selected_vehicle_id = vid
			GameState.is_test_drive = false
			GameState.save_game()
			if AudioManager != null:
				AudioManager.play_sfx("checkpoint", 1.0, -3.0)
			refresh()
			vehicle_preview_changed.emit(vid)


func _click() -> void:
	if AudioManager != null:
		AudioManager.play_sfx("click", 1.0, -6.0)
