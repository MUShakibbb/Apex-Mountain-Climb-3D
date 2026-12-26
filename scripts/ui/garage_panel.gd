class_name GaragePanel
extends PanelContainer

signal vehicle_preview_changed(vehicle_id: String)
signal launch_requested(vehicle_id: String, is_test_drive: bool)
signal back_requested()

var _vehicles: Array[Dictionary] = []
var _preview_idx: int = 0

var _pills_grid: GridContainer
var _pill_buttons: Array[Button] = []
var _title_lbl: Label
var _cat_lbl: Label
var _tagline_lbl: Label
var _specs_lbl: Label
var _stat_bars: Dictionary = {}
var _upgrade_buttons: Dictionary = {}
var _upgrade_labels: Dictionary = {}
var _primary_action_btn: Button


func _ready() -> void:
	_vehicles = VehicleCatalog.get_all_vehicles()
	add_theme_stylebox_override("panel", UIThemeHelper.make_panel_style(UIThemeHelper.COL_BG_CARD, Color(1, 1, 1, 0.22), 16, 2))
	_build_ui()
	if GameState != null:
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
	root_v.add_theme_constant_override("separation", 7)
	add_child(root_v)

	# Dealership Header Row: Title + [MAX ALL 12 CARS (∞)] + [BACK]
	var top_hdr := HBoxContainer.new()
	top_hdr.add_theme_constant_override("separation", 8)
	var d_title := UIThemeHelper.make_label("EXOTIC & GOD-TIER DEALERSHIP", 20, UIThemeHelper.COL_ACCENT_GOLD, HORIZONTAL_ALIGNMENT_LEFT, true)
	d_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_hdr.add_child(d_title)

	var max_all_btn := Button.new()
	max_all_btn.text = "MAX ALL CARS (∞)"
	UIThemeHelper.style_button(max_all_btn, UIThemeHelper.COL_NITRO.darkened(0.18), Vector2(175, 42), 15)
	max_all_btn.pressed.connect(func() -> void:
		if GameState != null:
			GameState.max_upgrade_all_vehicles()
		if AudioManager != null:
			AudioManager.play_sfx("coin", 1.05, -3.0)
		refresh()
	)
	top_hdr.add_child(max_all_btn)

	var back_btn := Button.new()
	back_btn.text = "BACK"
	UIThemeHelper.style_button(back_btn, Color(0.24, 0.29, 0.38), Vector2(92, 42), 17)
	back_btn.pressed.connect(func() -> void:
		_click()
		back_requested.emit()
	)
	top_hdr.add_child(back_btn)
	root_v.add_child(top_hdr)

	# 12-Car 2x6 Showroom Selector Grid (Sakib, Nasrullah, Mahir, Lambo, McLaren, Rolls, Porsche, BMW, Bugatti, G63, Jeep, Raptor!)
	_pills_grid = GridContainer.new()
	_pills_grid.columns = 6
	_pills_grid.add_theme_constant_override("h_separation", 5)
	_pills_grid.add_theme_constant_override("v_separation", 5)
	root_v.add_child(_pills_grid)

	var short_labels := {
		"sakib": "SAKIB",
		"nasrullah": "NASRULLAH",
		"mahir": "MAHIR",
		"lamborghini": "LAMBO",
		"mclaren": "MCLAREN",
		"rolls_royce": "ROLLS",
		"porsche": "PORSCHE",
		"bmw": "BMW M4",
		"bugatti": "BUGATTI",
		"g63": "AMG G63",
		"jeep": "RUBICON",
		"pickup": "RAPTOR",
	}

	for i in range(_vehicles.size()):
		var v_item: Dictionary = _vehicles[i]
		var vid := String(v_item["id"])
		var qb := Button.new()
		qb.text = String(short_labels.get(vid, String(v_item["name"]).split(" ")[0].to_upper()))
		qb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var is_god := bool(v_item.get("is_god_tier", false))
		UIThemeHelper.style_button(qb, Color(0.54, 0.36, 0.08) if is_god else Color(0.16, 0.24, 0.36), Vector2(72, 36), 13)
		var cap_idx: int = i
		qb.pressed.connect(func() -> void:
			_click()
			_preview_idx = cap_idx
			refresh()
			vehicle_preview_changed.emit(get_current_vehicle_id())
		)
		_pills_grid.add_child(qb)
		_pill_buttons.append(qb)

	# Car Title Switcher Row: [<]  BRAND / MODEL  [>]
	var nav_row := HBoxContainer.new()
	nav_row.add_theme_constant_override("separation", 10)
	root_v.add_child(nav_row)

	var prev_btn := Button.new()
	prev_btn.text = "◀"
	UIThemeHelper.style_button(prev_btn, Color(0.20, 0.26, 0.36), Vector2(58, 50), 22)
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
	_title_lbl = UIThemeHelper.make_label("SAKIB", 25, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, true)
	_cat_lbl = UIThemeHelper.make_label("GOD-TIER", 14, UIThemeHelper.COL_ACCENT_GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	title_box.add_child(_title_lbl)
	title_box.add_child(_cat_lbl)
	nav_row.add_child(title_box)

	var next_btn := Button.new()
	next_btn.text = "▶"
	UIThemeHelper.style_button(next_btn, Color(0.20, 0.26, 0.36), Vector2(58, 50), 22)
	next_btn.pressed.connect(func() -> void:
		_click()
		_preview_idx = (_preview_idx + 1) % _vehicles.size()
		refresh()
		vehicle_preview_changed.emit(get_current_vehicle_id())
	)
	nav_row.add_child(next_btn)

	_tagline_lbl = UIThemeHelper.make_label("", 14, UIThemeHelper.COL_MUTED)
	_tagline_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root_v.add_child(_tagline_lbl)

	_specs_lbl = UIThemeHelper.make_label("", 16, Color(0.88, 0.96, 1.0))
	root_v.add_child(_specs_lbl)

	# 5 Performance Stat Bars including NITRO BOOST!
	var stats_grid := GridContainer.new()
	stats_grid.columns = 2
	stats_grid.add_theme_constant_override("h_separation", 10)
	stats_grid.add_theme_constant_override("v_separation", 5)
	root_v.add_child(stats_grid)

	var stat_defs := [
		["power", "POWER", Color(0.98, 0.44, 0.14)],
		["torque", "TORQUE", Color(0.98, 0.78, 0.16)],
		["suspension", "SUSPENSION", Color(0.22, 0.74, 0.94)],
		["grip", "RIVER / GRIP", Color(0.18, 0.86, 0.48)],
		["nitro", "NITRO BOOST", UIThemeHelper.COL_NITRO],
	]
	for sd in stat_defs:
		var lbl := UIThemeHelper.make_label(String(sd[1]), 15, Color.WHITE)
		lbl.custom_minimum_size = Vector2(118, 0)
		var bar := UIThemeHelper.make_stat_bar(95.0, sd[2])
		stats_grid.add_child(lbl)
		stats_grid.add_child(bar)
		_stat_bars[String(sd[0])] = bar

	# 4-Category Tuning Shop (ENGINE, SUSP, TIRES, NITRO — FREE with Infinite Cash!)
	var upg_row := HBoxContainer.new()
	upg_row.add_theme_constant_override("separation", 6)
	root_v.add_child(upg_row)

	for cat_info in [["engine", "ENGINE"], ["suspension", "SUSP"], ["tires", "TIRES"], ["nitro", "NITRO"]]:
		var key: String = String(cat_info[0])
		var col_box := VBoxContainer.new()
		col_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col_box.add_theme_constant_override("separation", 2)
		var ulbl := UIThemeHelper.make_label("%s 2/4" % cat_info[1], 13, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
		var ubtn := Button.new()
		var btn_c := UIThemeHelper.COL_NITRO.darkened(0.22) if key == "nitro" else Color(0.14, 0.44, 0.72)
		UIThemeHelper.style_button(ubtn, btn_c, Vector2(90, 40), 14)
		var captured_key: String = key
		ubtn.pressed.connect(func() -> void:
			_on_upgrade_pressed(captured_key)
		)
		col_box.add_child(ulbl)
		col_box.add_child(ubtn)
		upg_row.add_child(col_box)
		_upgrade_labels[key] = ulbl
		_upgrade_buttons[key] = ubtn

	# Primary Equip & Race Action Button
	_primary_action_btn = Button.new()
	_primary_action_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIThemeHelper.style_button(_primary_action_btn, UIThemeHelper.COL_ACCENT, Vector2(260, 52), 21, true)
	_primary_action_btn.pressed.connect(_on_primary_action)
	root_v.add_child(_primary_action_btn)


func get_current_vehicle_id() -> String:
	if _vehicles.is_empty():
		return "sakib"
	return String(_vehicles[_preview_idx]["id"])


func refresh() -> void:
	if _vehicles.is_empty():
		return
	var base_v: Dictionary = _vehicles[_preview_idx]
	var vid := String(base_v["id"])
	var upgs := {"engine": 2, "suspension": 2, "tires": 2, "nitro": 2}
	if GameState != null:
		upgs = {
			"engine": GameState.get_upgrade_level(vid, "engine"),
			"suspension": GameState.get_upgrade_level(vid, "suspension"),
			"tires": GameState.get_upgrade_level(vid, "tires"),
			"nitro": GameState.get_upgrade_level(vid, "nitro"),
		}

	for i in range(_pill_buttons.size()):
		var is_sel := (i == _preview_idx)
		var is_god := bool(_vehicles[i].get("is_god_tier", false))
		var base_c := UIThemeHelper.COL_ACCENT if is_sel else (Color(0.50, 0.34, 0.08) if is_god else Color(0.16, 0.23, 0.34))
		UIThemeHelper.style_button(_pill_buttons[i], base_c, Vector2(72, 36), 13)

	var cfg := VehicleCatalog.get_configured_vehicle(vid, upgs)
	_title_lbl.text = String(cfg["name"]).to_upper()
	var price := int(cfg.get("dealer_price", 0))
	var price_tag := "SIGNATURE EDITION" if price <= 0 else ("VALUED $%s • OWNED (∞)" % _format_commas(price))
	_cat_lbl.text = "%s  •  %s" % [String(cfg["category"]), price_tag]
	_tagline_lbl.text = String(cfg["tagline"])
	_specs_lbl.text = "%d HP  •  %d N·m Torque  •  %d kg  •  %.1fs Nitro Tank" % [
		int(cfg.get("horsepower_rating", 800)),
		int(cfg["peak_torque_nm"]),
		int(cfg["mass_kg"]),
		float(cfg.get("nitro_duration_sec", 4.5))
	]

	var ui_s: Dictionary = cfg.get("ui_stats", {})
	(_stat_bars["power"] as ProgressBar).value = minf(100.0, float(ui_s.get("power", 85)) + float(upgs["engine"]) * 2.5)
	(_stat_bars["torque"] as ProgressBar).value = minf(100.0, float(ui_s.get("torque", 85)) + float(upgs["engine"]) * 2.5)
	(_stat_bars["suspension"] as ProgressBar).value = minf(100.0, float(ui_s.get("suspension", 85)) + float(upgs["suspension"]) * 2.5)
	(_stat_bars["grip"] as ProgressBar).value = minf(100.0, float(ui_s.get("grip", 85)) + float(upgs["tires"]) * 2.5)
	(_stat_bars["nitro"] as ProgressBar).value = minf(100.0, float(ui_s.get("nitro", 88)) + float(upgs["nitro"]) * 3.0)

	for cat_pair in [["engine", "ENG"], ["suspension", "SUSP"], ["tires", "TIRE"], ["nitro", "NOS"]]:
		var k: String = String(cat_pair[0])
		var lvl := int(upgs[k])
		(_upgrade_labels[k] as Label).text = "%s %d/4" % [cat_pair[1], lvl]
		var ubtn: Button = _upgrade_buttons[k]
		if lvl >= 4:
			ubtn.text = "MAXED"
			ubtn.disabled = true
		else:
			ubtn.text = "UPGRADE (∞)"
			ubtn.disabled = false

	var is_equipped := (GameState != null and GameState.selected_vehicle_id == vid)
	_primary_action_btn.text = ("▶  RACE WITH %s" % String(cfg["name"]).split(" ")[0].to_upper()) if is_equipped else ("EQUIP & RACE %s ▶" % String(cfg["name"]).split(" ")[0].to_upper())


func _format_commas(num: int) -> String:
	var s := str(num)
	var out := ""
	var count := 0
	for i in range(s.length() - 1, -1, -1):
		if count > 0 and count % 3 == 0:
			out = "," + out
		out = s[i] + out
		count += 1
	return out


func _on_upgrade_pressed(category: String) -> void:
	if GameState == null:
		return
	var vid := get_current_vehicle_id()
	if GameState.purchase_upgrade(vid, category):
		if AudioManager != null:
			AudioManager.play_sfx("coin", 1.05, -4.0)
		refresh()
		vehicle_preview_changed.emit(vid)


func _on_primary_action() -> void:
	var vid := get_current_vehicle_id()
	if GameState != null:
		GameState.force_unlock_vehicle(vid)
		GameState.selected_vehicle_id = vid
		GameState.save_game()
	_click()
	launch_requested.emit(vid, false)


func _click() -> void:
	if AudioManager != null:
		AudioManager.play_sfx("click", 1.0, -6.0)
