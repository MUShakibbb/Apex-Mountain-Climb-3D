extends Node3D

# v4.0 AAA Asphalt-Inspired Main Menu, 3D Luxury Showroom & 11-Option Settings Suite:
# - Clean, non-overlapping Motorsport Typography (bundled Montserrat BlackItalic / ExtraBold / Bold)
# - Smooth panel slide/fade transitions + Race Launch Loading Screen
# - 100-Level 3-Star Campaign Hub across all 10 AAA World Chapters
# - 10 Genuinely Distinct World Maps with Race & Semi-Open Free-Roam Exploration Launchers
# - Complete 11-Option Engine-Backed Settings Menu with live active state highlights!

var _turntable: Node3D
var _preview_mount: Node3D
var _menu_cam: Camera3D
var _menu_sun: DirectionalLight3D

var _coins_lbl: Label
var _summary_lbl: Label
var _fps_lbl: Label
var _quick_camp_btn: Button
var _loading_overlay: PanelContainer
var _loading_title_lbl: Label
var _loading_sub_lbl: Label

var _home_panel: PanelContainer
var _campaign_panel: PanelContainer
var _multiplayer_panel: MultiplayerPanel
var _garage_panel: GaragePanel
var _levels_panel: PanelContainer
var _settings_panel: PanelContainer

var _campaign_stars_hdr_lbl: Label
var _campaign_chapter_tabs: HBoxContainer
var _campaign_stages_list: VBoxContainer
var _active_campaign_chapter: int = 0

var _levels_list_box: VBoxContainer
var _weather_btn: Button

# Dynamic Settings UI refresh registry
var _setting_button_groups: Dictionary = {}
var _lbl_sfx_val: Label
var _lbl_music_val: Label
var _lbl_sens_val: Label
var _slider_sfx: HSlider
var _slider_music: HSlider
var _slider_sens: HSlider


func _ready() -> void:
	if GameState != null and GameState.boot_direct_to_play:
		GameState.boot_direct_to_play = false
		get_tree().change_scene_to_file("res://scenes/game_world.tscn")
		return

	if AudioManager != null:
		AudioManager.set_engine_running(false)
		AudioManager.stop_ambience()
		AudioManager.play_music("menu")

	if GameState != null:
		@warning_ignore("integer_division")
		_active_campaign_chapter = clampi((GameState.selected_campaign_level - 1) / 10, 0, 9)

	_build_3d_showroom_diorama()
	_build_2d_interface()
	_spawn_preview_vehicle(GameState.selected_vehicle_id if GameState != null else "sakib")

	if MultiplayerManager != null and MultiplayerManager.is_multiplayer_active():
		MultiplayerManager.is_in_match = false
		_multiplayer_panel.on_opened()
		_show_section("multiplayer")
	else:
		_show_section("home")
	_refresh_header()
	_refresh_settings_ui()

	if GameState != null:
		GameState.coins_changed.connect(func(_c: int) -> void: _refresh_header())
		GameState.progression_updated.connect(_refresh_header)
		GameState.settings_changed.connect(_on_settings_updated)


func _on_settings_updated() -> void:
	if _menu_sun != null and GameState != null:
		_menu_sun.shadow_enabled = (int(GameState.settings.get("shadow_quality", 2)) > 0)
	_refresh_settings_ui()


func _process(delta: float) -> void:
	if _turntable != null:
		_turntable.rotate_y(delta * 0.46)
	if _fps_lbl != null and GameState != null:
		_fps_lbl.visible = bool(GameState.settings.get("show_fps", true))
		if _fps_lbl.visible:
			_fps_lbl.text = "%d FPS" % Engine.get_frames_per_second()


func _build_3d_showroom_diorama() -> void:
	var world_env := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = preload("res://shaders/atmospheric_volumetric_sky.gdshader")
	sky_mat.set_shader_parameter("sky_top_tint", Color(0.05, 0.14, 0.36))
	sky_mat.set_shader_parameter("sky_horizon_tint", Color(0.92, 0.46, 0.22))
	sky_mat.set_shader_parameter("ground_tint", Color(0.10, 0.12, 0.16))
	sky_mat.set_shader_parameter("sun_color_tint", Color(1.0, 0.74, 0.42))
	sky_mat.set_shader_parameter("cloud_coverage", 0.56)
	sky_mat.set_shader_parameter("cloud_density", 0.92)
	sky_mat.set_shader_parameter("cloud_steps", 16)
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.85
	env.ambient_light_color = Color(0.56, 0.64, 0.78)
	env.ambient_light_energy = 0.82
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.96
	env.glow_enabled = true
	env.glow_hdr_threshold = 1.48
	env.glow_intensity = 0.40
	env.glow_bloom = 0.10
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.fog_enabled = true
	env.fog_light_color = Color(0.30, 0.24, 0.32)
	env.fog_density = 0.0018
	env.fog_sky_affect = 0.14
	world_env.environment = env
	add_child(world_env)

	_menu_sun = DirectionalLight3D.new()
	_menu_sun.light_color = Color(1.0, 0.88, 0.72)
	_menu_sun.light_energy = 1.38
	_menu_sun.rotation_degrees = Vector3(-18.0, 38.0, 0.0)
	_menu_sun.shadow_enabled = (int(GameState.settings.get("shadow_quality", 2)) > 0) if GameState != null else false
	add_child(_menu_sun)

	# Cool cyan studio key fill light on the showcase turntable
	var studio_fill := OmniLight3D.new()
	studio_fill.light_color = Color(0.18, 0.84, 1.0)
	studio_fill.light_energy = 1.45
	studio_fill.omni_range = 12.0
	studio_fill.shadow_enabled = false
	studio_fill.position = Vector3(5.6, 3.2, 4.2)
	add_child(studio_fill)

	# Showroom reflective asphalt plaza floor
	var plaza_mi := MeshInstance3D.new()
	var p_plane := PlaneMesh.new()
	p_plane.size = Vector2(140.0, 140.0)
	var p_mat := StandardMaterial3D.new()
	p_mat.albedo_color = Color(0.24, 0.26, 0.32)
	p_mat.albedo_texture = WorldArchitectureBuilder.get_tex("res://assets/textures/road_asphalt_albedo.png")
	var pn := WorldArchitectureBuilder.get_tex("res://assets/textures/road_asphalt_normal.png")
	if pn != null:
		p_mat.normal_enabled = true
		p_mat.normal_texture = pn
	p_mat.uv1_scale = Vector3(24.0, 24.0, 1.0)
	p_mat.roughness = 0.28
	p_mat.metallic = 0.32
	plaza_mi.mesh = p_plane
	plaza_mi.material_override = p_mat
	plaza_mi.position.y = -0.54
	add_child(plaza_mi)

	_turntable = Node3D.new()
	_turntable.position = Vector3(3.35, 0.0, 0.0)
	add_child(_turntable)

	var carbon_mat := StandardMaterial3D.new()
	carbon_mat.albedo_color = Color(0.22, 0.25, 0.32)
	carbon_mat.albedo_texture = WorldArchitectureBuilder.get_tex("res://assets/textures/cockpit_carbon_albedo.png")
	var cn := WorldArchitectureBuilder.get_tex("res://assets/textures/cockpit_carbon_normal.png")
	if cn != null:
		carbon_mat.normal_enabled = true
		carbon_mat.normal_texture = cn
	carbon_mat.uv1_scale = Vector3(4.0, 4.0, 1.0)
	carbon_mat.metallic = 0.52
	carbon_mat.roughness = 0.26

	var rim_cyan := StandardMaterial3D.new()
	rim_cyan.albedo_color = Color(0.08, 0.86, 1.0)
	rim_cyan.emission_enabled = true
	rim_cyan.emission = Color(0.08, 0.82, 1.0)
	rim_cyan.emission_energy_multiplier = 1.8

	var rim_gold := StandardMaterial3D.new()
	rim_gold.albedo_color = Color(1.0, 0.78, 0.18)
	rim_gold.emission_enabled = true
	rim_gold.emission = Color(1.0, 0.72, 0.14)
	rim_gold.emission_energy_multiplier = 1.5

	var base_cyl := CylinderMesh.new()
	base_cyl.top_radius = 3.55; base_cyl.bottom_radius = 4.15; base_cyl.height = 0.54; base_cyl.radial_segments = 32
	var pedestal := MeshInstance3D.new()
	pedestal.mesh = base_cyl
	pedestal.position.y = -0.27
	pedestal.material_override = carbon_mat
	_turntable.add_child(pedestal)

	var ring_cyl := CylinderMesh.new()
	ring_cyl.top_radius = 3.60; ring_cyl.bottom_radius = 3.64; ring_cyl.height = 0.07; ring_cyl.radial_segments = 32
	var ring := MeshInstance3D.new()
	ring.mesh = ring_cyl
	ring.position.y = -0.04
	ring.material_override = rim_cyan
	_turntable.add_child(ring)

	var ring2_cyl := CylinderMesh.new()
	ring2_cyl.top_radius = 4.08; ring2_cyl.bottom_radius = 4.12; ring2_cyl.height = 0.06; ring2_cyl.radial_segments = 32
	var ring2 := MeshInstance3D.new()
	ring2.mesh = ring2_cyl
	ring2.position.y = -0.46
	ring2.material_override = rim_gold
	_turntable.add_child(ring2)

	_preview_mount = Node3D.new()
	_turntable.add_child(_preview_mount)

	# Textured distant alpine & skyline backdrop
	var mtn_mat := StandardMaterial3D.new()
	mtn_mat.albedo_color = Color(0.32, 0.36, 0.46)
	mtn_mat.albedo_texture = WorldArchitectureBuilder.get_tex("res://assets/textures/rock_cliff_albedo.png")
	mtn_mat.roughness = 0.90
	var snow_mat := StandardMaterial3D.new()
	snow_mat.albedo_color = Color(0.94, 0.97, 1.0)

	var peak_positions := [Vector3(-32.0, -12.0, -60.0), Vector3(6.0, -10.0, -70.0), Vector3(44.0, -12.0, -56.0)]
	var peak_heights := [40.0, 52.0, 44.0]
	for i in range(peak_positions.size()):
		var cone := CylinderMesh.new()
		cone.top_radius = 0.4; cone.bottom_radius = 28.0; cone.height = peak_heights[i]; cone.radial_segments = 8
		var mi := MeshInstance3D.new()
		mi.mesh = cone
		mi.position = peak_positions[i] + Vector3(0.0, peak_heights[i] * 0.5, 0.0)
		mi.material_override = mtn_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)

		var cap := CylinderMesh.new()
		cap.top_radius = 0.35; cap.bottom_radius = 10.0; cap.height = peak_heights[i] * 0.35; cap.radial_segments = 8
		var cap_mi := MeshInstance3D.new()
		cap_mi.mesh = cap
		cap_mi.position = peak_positions[i] + Vector3(0.0, peak_heights[i] * 0.84, 0.0)
		cap_mi.material_override = snow_mat
		cap_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(cap_mi)

	_menu_cam = Camera3D.new()
	_menu_cam.fov = 47.0
	var cam_pos := Vector3(0.55, 2.38, 9.25)
	var cam_look := Vector3(0.85, 0.82, 0.0)
	_menu_cam.global_transform = Transform3D(ChaseCamera3D._safe_look_basis(cam_pos, cam_look, Vector3.UP), cam_pos)
	add_child(_menu_cam)


func _spawn_preview_vehicle(vehicle_id: String) -> void:
	if _preview_mount == null:
		return
	for c in _preview_mount.get_children():
		c.queue_free()

	var upgs := {"engine": 2, "suspension": 2, "tires": 2, "nitro": 2}
	if GameState != null:
		upgs = {
			"engine": GameState.get_upgrade_level(vehicle_id, "engine"),
			"suspension": GameState.get_upgrade_level(vehicle_id, "suspension"),
			"tires": GameState.get_upgrade_level(vehicle_id, "tires"),
			"nitro": GameState.get_upgrade_level(vehicle_id, "nitro"),
		}
	var spec := VehicleCatalog.get_configured_vehicle(vehicle_id, upgs)
	var w_radius := float(spec.get("wheel_radius", 0.49))
	var w_width := float(spec.get("wheel_width", 0.38))
	var mount_y := float(spec.get("wheel_mount_y", -0.21))
	var rest_len := float(spec.get("wheel_rest_length", 0.28)) * 0.72
	var chassis_y := w_radius - (mount_y - rest_len)
	var rim_col: Color = spec.get("rim_color", Color.GOLD)
	var cal_col: Color = spec.get("caliper_color", Color(0.95, 0.2, 0.12))

	var rig := Node3D.new()
	rig.position = Vector3(0.0, chassis_y, 0.0)
	rig.rotation.y = 0.45
	_preview_mount.add_child(rig)

	var body_bundle := VehicleMeshFactory.build_vehicle_body(spec)
	rig.add_child(body_bundle["root"])

	var half_track := float(spec.get("track_width", 1.98)) * 0.5
	var half_wb := float(spec.get("wheelbase", 2.86)) * 0.5
	var hub_y := mount_y - rest_len
	var offsets := [
		Vector3(half_track, hub_y, half_wb),
		Vector3(-half_track, hub_y, half_wb),
		Vector3(half_track, hub_y, -half_wb),
		Vector3(-half_track, hub_y, -half_wb),
	]
	for i in range(4):
		var wm := VehicleMeshFactory.build_wheel_mesh(w_radius, w_width, rim_col, i % 2 == 0, cal_col)
		wm.position = offsets[i]
		if i < 2:
			wm.rotation.y = 0.24
		rig.add_child(wm)

		var strut := VehicleMeshFactory.build_suspension_strut(spec.get("accent_color", Color.ORANGE))
		var top_a := Vector3(offsets[i].x * 0.76, mount_y + 0.34, offsets[i].z)
		strut.position = (top_a + offsets[i]) * 0.5
		rig.add_child(strut)


func _build_2d_interface() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	var safe_margin := MarginContainer.new()
	safe_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	safe_margin.add_theme_constant_override("margin_left", 20)
	safe_margin.add_theme_constant_override("margin_right", 20)
	safe_margin.add_theme_constant_override("margin_top", 12)
	safe_margin.add_theme_constant_override("margin_bottom", 12)
	layer.add_child(safe_margin)

	var main_vbox := VBoxContainer.new()
	main_vbox.add_theme_constant_override("separation", 10)
	safe_margin.add_child(main_vbox)

	# Modern Asphalt-Inspired Top Navigation & Telemetry Header Bar
	var top_bar := PanelContainer.new()
	top_bar.add_theme_stylebox_override("panel", UIThemeHelper.make_panel_style(Color(0.03, 0.05, 0.10, 0.94), Color(0.10, 0.78, 1.0, 0.45), 14, 2))
	main_vbox.add_child(top_bar)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 14)
	top_bar.add_child(top_row)

	top_row.add_child(UIThemeHelper.make_label("▲ APEX LEGENDS 3D", 24, UIThemeHelper.COL_ACCENT, HORIZONTAL_ALIGNMENT_LEFT, true))

	_summary_lbl = UIThemeHelper.make_label("", 16, Color(0.86, 0.94, 1.0), HORIZONTAL_ALIGNMENT_CENTER)
	_summary_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(_summary_lbl)

	_fps_lbl = UIThemeHelper.make_label("60 FPS", 17, UIThemeHelper.COL_SUCCESS)
	top_row.add_child(_fps_lbl)

	_coins_lbl = UIThemeHelper.make_label("CASH: INFINITE (∞)", 18, UIThemeHelper.COL_ACCENT_GOLD, HORIZONTAL_ALIGNMENT_RIGHT, true)
	top_row.add_child(_coins_lbl)

	var body_split := HBoxContainer.new()
	body_split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_vbox.add_child(body_split)

	var left_dock := Control.new()
	left_dock.custom_minimum_size = Vector2(685, 0)
	left_dock.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_split.add_child(left_dock)

	_build_home_panel(left_dock)
	_build_campaign_panel(left_dock)
	_build_multiplayer_panel(left_dock)
	_build_garage_panel(left_dock)
	_build_levels_panel(left_dock)
	_build_settings_panel(left_dock)
	_build_loading_overlay(layer)


func _build_loading_overlay(layer: CanvasLayer) -> void:
	_loading_overlay = PanelContainer.new()
	_loading_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_loading_overlay.visible = false
	_loading_overlay.add_theme_stylebox_override("panel", UIThemeHelper.make_panel_style(Color(0.02, 0.04, 0.08, 0.96), UIThemeHelper.COL_NITRO, 0, 0))
	var center := CenterContainer.new()
	_loading_overlay.add_child(center)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	center.add_child(vb)
	_loading_title_lbl = UIThemeHelper.make_label("LOADING WORLD...", 34, UIThemeHelper.COL_NITRO, HORIZONTAL_ALIGNMENT_CENTER, true)
	_loading_sub_lbl = UIThemeHelper.make_label("PREPARING HIGH-RESOLUTION PBR ENVIRONMENT & TRAFFIC", 18, UIThemeHelper.COL_ACCENT_GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(_loading_title_lbl)
	vb.add_child(_loading_sub_lbl)
	layer.add_child(_loading_overlay)


func _launch_world_async(title_txt: String, sub_txt: String) -> void:
	if _loading_overlay != null:
		_loading_title_lbl.text = title_txt
		_loading_sub_lbl.text = sub_txt
		_loading_overlay.visible = true
		await get_tree().process_frame
		await get_tree().process_frame
	get_tree().change_scene_to_file("res://scenes/game_world.tscn")


func _build_home_panel(parent: Control) -> void:
	_home_panel = PanelContainer.new()
	_home_panel.custom_minimum_size = Vector2(540, 0)
	_home_panel.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_home_panel.add_theme_stylebox_override("panel", UIThemeHelper.make_panel_style(Color(0.04, 0.06, 0.11, 0.92), Color(0.16, 0.78, 1.0, 0.30), 18, 2))
	parent.add_child(_home_panel)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 10)
	_home_panel.add_child(vbox)

	# 1. Primary Play Action
	_quick_camp_btn = Button.new()
	_quick_camp_btn.text = "▶  PLAY CAMPAIGN LEVEL 1"
	UIThemeHelper.style_button(_quick_camp_btn, UIThemeHelper.COL_ACCENT, Vector2(485, 62), 23, true)
	_quick_camp_btn.pressed.connect(func() -> void:
		_click()
		if MultiplayerManager != null:
			MultiplayerManager.leave_room()
		var lvl_num := 1
		if GameState != null:
			lvl_num = GameState.selected_campaign_level
			GameState.select_campaign_stage(lvl_num)
			GameState.is_test_drive = false
		var spec := LevelCatalog.get_campaign_level(lvl_num)
		_launch_world_async(String(spec["name"]), String(spec["subtitle"]))
	)
	vbox.add_child(_quick_camp_btn)

	# 2. 10 Distinct AAA World Maps (Race & Free-Roam)
	var lvl_btn := Button.new()
	lvl_btn.text = "◆  10 WORLD MAPS & FREE ROAM"
	UIThemeHelper.style_button(lvl_btn, Color(0.08, 0.54, 0.44), Vector2(485, 56), 20, true)
	lvl_btn.pressed.connect(func() -> void:
		_click()
		_rebuild_level_cards()
		_show_section("levels")
	)
	vbox.add_child(lvl_btn)

	# 3. 100-Level 3-Star Campaign Selector
	var camp_hub_btn := Button.new()
	camp_hub_btn.text = "★  100-LEVEL CAREER TOUR (300★)"
	UIThemeHelper.style_button(camp_hub_btn, Color(0.72, 0.34, 0.10), Vector2(485, 54), 19)
	camp_hub_btn.pressed.connect(func() -> void:
		_click()
		_rebuild_campaign_hub()
		_show_section("campaign")
	)
	vbox.add_child(camp_hub_btn)

	# 4. Online Cloud & Hotspot Multiplayer
	var mp_btn := Button.new()
	mp_btn.text = "⚡  ONLINE MULTIPLAYER (CLOUD & LAN)"
	UIThemeHelper.style_button(mp_btn, UIThemeHelper.COL_MULTIPLAYER, Vector2(485, 56), 20, true)
	mp_btn.pressed.connect(func() -> void:
		_click()
		_multiplayer_panel.on_opened()
		_show_section("multiplayer")
	)
	vbox.add_child(mp_btn)

	# 5. 12-Car Exotic, Luxury & God-Tier Car Dealership
	var garage_btn := Button.new()
	garage_btn.text = "★  GARAGE & DEALERSHIP (12 CARS)"
	UIThemeHelper.style_button(garage_btn, Color(0.56, 0.38, 0.08), Vector2(485, 54), 19)
	garage_btn.pressed.connect(func() -> void:
		_click()
		_garage_panel.select_current_equipped()
		_show_section("garage")
	)
	vbox.add_child(garage_btn)

	# 6. Bottom Row: Complete Settings + Exit
	var row_bottom := HBoxContainer.new()
	row_bottom.add_theme_constant_override("separation", 10)
	vbox.add_child(row_bottom)

	var set_btn := Button.new()
	set_btn.text = "GRAPHICS, AUDIO & SETTINGS"
	set_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIThemeHelper.style_button(set_btn, Color(0.18, 0.26, 0.38), Vector2(300, 50), 18)
	set_btn.pressed.connect(func() -> void:
		_click()
		_refresh_settings_ui()
		_show_section("settings")
	)
	row_bottom.add_child(set_btn)

	var exit_btn := Button.new()
	exit_btn.text = "EXIT"
	UIThemeHelper.style_button(exit_btn, Color(0.48, 0.14, 0.16), Vector2(120, 50), 18)
	exit_btn.pressed.connect(func() -> void:
		_click()
		get_tree().quit()
	)
	row_bottom.add_child(exit_btn)


func _build_campaign_panel(parent: Control) -> void:
	_campaign_panel = PanelContainer.new()
	_campaign_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_campaign_panel.add_theme_stylebox_override("panel", UIThemeHelper.make_panel_style(UIThemeHelper.COL_BG_CARD, UIThemeHelper.COL_ACCENT, 16, 2))
	parent.add_child(_campaign_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	_campaign_panel.add_child(vbox)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	var t_lbl := UIThemeHelper.make_label("100-LEVEL CAREER CAMPAIGN", 21, UIThemeHelper.COL_ACCENT_GOLD, HORIZONTAL_ALIGNMENT_LEFT, true)
	t_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(t_lbl)

	_campaign_stars_hdr_lbl = UIThemeHelper.make_label("★ 0 / 300 STARS", 17, Color.WHITE)
	hdr.add_child(_campaign_stars_hdr_lbl)

	var back_btn := Button.new()
	back_btn.text = "BACK"
	UIThemeHelper.style_button(back_btn, Color(0.24, 0.29, 0.38), Vector2(96, 44), 17)
	back_btn.pressed.connect(func() -> void:
		_click()
		_show_section("home")
	)
	hdr.add_child(back_btn)
	vbox.add_child(hdr)

	_campaign_chapter_tabs = HBoxContainer.new()
	_campaign_chapter_tabs.add_theme_constant_override("separation", 4)
	vbox.add_child(_campaign_chapter_tabs)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)

	_campaign_stages_list = VBoxContainer.new()
	_campaign_stages_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_campaign_stages_list.add_theme_constant_override("separation", 8)
	scroll.add_child(_campaign_stages_list)


func _rebuild_campaign_hub() -> void:
	var total_stars := GameState.get_total_campaign_stars() if GameState != null else 0
	var cleared := GameState.get_completed_campaign_count() if GameState != null else 0
	_campaign_stars_hdr_lbl.text = "★ %d / 300  •  %d/100 CLEARED" % [total_stars, cleared]

	for c in _campaign_chapter_tabs.get_children():
		c.queue_free()
	for ch in range(10):
		var cb := Button.new()
		cb.text = "%d-%d" % [ch * 10 + 1, (ch + 1) * 10]
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var active := (ch == _active_campaign_chapter)
		UIThemeHelper.style_button(cb, UIThemeHelper.COL_ACCENT if active else Color(0.14, 0.20, 0.30), Vector2(56, 38), 13)
		var cap_ch: int = ch
		cb.pressed.connect(func() -> void:
			_click()
			_active_campaign_chapter = cap_ch
			_rebuild_campaign_hub()
		)
		_campaign_chapter_tabs.add_child(cb)

	for c in _campaign_stages_list.get_children():
		c.queue_free()

	var chap_banner := UIThemeHelper.make_label(LevelCatalog.get_chapter_title(_active_campaign_chapter).to_upper(), 18, UIThemeHelper.COL_NITRO)
	_campaign_stages_list.add_child(chap_banner)

	var start_lvl := _active_campaign_chapter * 10 + 1
	for lvl in range(start_lvl, start_lvl + 10):
		var spec := LevelCatalog.get_campaign_level(lvl)
		var rec := GameState.get_campaign_record(lvl) if GameState != null else {}
		var stars := int(rec.get("stars", 0))
		var best_t := float(rec.get("best_time", 0.0))

		var card := PanelContainer.new()
		var is_cur := (GameState != null and GameState.selected_campaign_level == lvl)
		var border_c := UIThemeHelper.COL_ACCENT_GOLD if is_cur else (UIThemeHelper.COL_SUCCESS if stars > 0 else Color(1, 1, 1, 0.16))
		card.add_theme_stylebox_override("panel", UIThemeHelper.make_panel_style(Color(0.08, 0.12, 0.19, 0.95), border_c, 12, 2))
		_campaign_stages_list.add_child(card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		card.add_child(row)

		var info_v := VBoxContainer.new()
		info_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_v.add_theme_constant_override("separation", 2)
		row.add_child(info_v)

		var star_str := "★".repeat(stars) + "☆".repeat(3 - stars)
		info_v.add_child(UIThemeHelper.make_label("%s   %s" % [String(spec["name"]), star_str], 17, Color.WHITE))
		var sub_txt := String(spec["description"])
		if best_t > 0.1:
			sub_txt += "  •  Best: %.1fs" % best_t
		var dlbl := UIThemeHelper.make_label(sub_txt, 14, UIThemeHelper.COL_MUTED)
		dlbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info_v.add_child(dlbl)

		var go_btn := Button.new()
		go_btn.text = "RACE ▶"
		UIThemeHelper.style_button(go_btn, UIThemeHelper.COL_SUCCESS, Vector2(116, 52), 18, true)
		var cap_lvl: int = lvl
		var cap_spec: Dictionary = spec
		go_btn.pressed.connect(func() -> void:
			_click()
			if MultiplayerManager != null:
				MultiplayerManager.leave_room()
			if GameState != null:
				GameState.select_campaign_stage(cap_lvl)
				GameState.is_test_drive = false
				GameState.save_game()
			_launch_world_async(String(cap_spec["name"]), String(cap_spec["subtitle"]))
		)
		row.add_child(go_btn)


func _build_multiplayer_panel(parent: Control) -> void:
	_multiplayer_panel = MultiplayerPanel.new()
	_multiplayer_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_multiplayer_panel.vehicle_preview_changed.connect(func(vid: String) -> void:
		_spawn_preview_vehicle(vid)
		_refresh_header()
	)
	_multiplayer_panel.back_requested.connect(func() -> void:
		_show_section("home")
	)
	parent.add_child(_multiplayer_panel)


func _build_garage_panel(parent: Control) -> void:
	_garage_panel = GaragePanel.new()
	_garage_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_garage_panel.vehicle_preview_changed.connect(func(vid: String) -> void:
		_spawn_preview_vehicle(vid)
		_refresh_header()
	)
	_garage_panel.back_requested.connect(func() -> void:
		_spawn_preview_vehicle(GameState.selected_vehicle_id if GameState != null else "sakib")
		_show_section("home")
	)
	_garage_panel.launch_requested.connect(func(vid: String, test_mode: bool) -> void:
		if GameState != null:
			GameState.selected_vehicle_id = vid
			GameState.is_test_drive = test_mode
		_launch_world_async("LAUNCHING " + vid.to_upper(), "CALIBRATING 4WD SUSPENSION & NITROUS TELEMETRY")
	)
	parent.add_child(_garage_panel)


func _build_levels_panel(parent: Control) -> void:
	_levels_panel = PanelContainer.new()
	_levels_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_levels_panel.add_theme_stylebox_override("panel", UIThemeHelper.make_panel_style(UIThemeHelper.COL_BG_CARD, UIThemeHelper.COL_NITRO, 16, 2))
	parent.add_child(_levels_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	_levels_panel.add_child(vbox)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	var t_lbl := UIThemeHelper.make_label("10 SIGNATURE RACING WORLDS", 21, UIThemeHelper.COL_ACCENT_GOLD, HORIZONTAL_ALIGNMENT_LEFT, true)
	t_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(t_lbl)

	_weather_btn = Button.new()
	UIThemeHelper.style_button(_weather_btn, UIThemeHelper.COL_INFO, Vector2(215, 42), 14)
	_weather_btn.pressed.connect(_cycle_weather_override)
	_update_weather_btn_label()
	hdr.add_child(_weather_btn)

	var back_btn := Button.new()
	back_btn.text = "BACK"
	UIThemeHelper.style_button(back_btn, Color(0.24, 0.29, 0.38), Vector2(92, 42), 17)
	back_btn.pressed.connect(func() -> void:
		_click()
		_show_section("home")
	)
	hdr.add_child(back_btn)
	vbox.add_child(hdr)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)

	_levels_list_box = VBoxContainer.new()
	_levels_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_levels_list_box.add_theme_constant_override("separation", 8)
	scroll.add_child(_levels_list_box)


func _cycle_weather_override() -> void:
	_click()
	if GameState == null:
		return
	var opts := ["default", "clear", "sunset", "rain", "storm", "snow", "night_clear"]
	var idx := opts.find(GameState.selected_weather_override)
	GameState.selected_weather_override = opts[(idx + 1) % opts.size()]
	GameState.save_game()
	_update_weather_btn_label()


func _update_weather_btn_label() -> void:
	if _weather_btn == null or GameState == null:
		return
	var names := {
		"default": "WEATHER: MAP DEFAULT",
		"clear": "WEATHER: CLEAR DAY",
		"sunset": "WEATHER: GOLDEN SUNSET",
		"rain": "WEATHER: RAINSHOWER",
		"storm": "WEATHER: THUNDERSTORM",
		"snow": "WEATHER: WINTER SNOW",
		"night_clear": "WEATHER: NIGHT NEON",
	}
	_weather_btn.text = String(names.get(GameState.selected_weather_override, "WEATHER: AUTO"))


func _rebuild_level_cards() -> void:
	for c in _levels_list_box.get_children():
		c.queue_free()
	_update_weather_btn_label()

	var levels := LevelCatalog.get_all_levels()
	for i in range(levels.size()):
		var lv: Dictionary = levels[i]
		var rec := GameState.get_level_record(i) if GameState != null else {}
		var stars := int(rec.get("stars", 0))

		var card := PanelContainer.new()
		var is_sel := (GameState != null and GameState.selected_level_index == i)
		var border_col := UIThemeHelper.COL_ACCENT_GOLD if is_sel else Color(1, 1, 1, 0.18)
		card.add_theme_stylebox_override("panel", UIThemeHelper.make_panel_style(Color(0.08, 0.12, 0.19, 0.95), border_col, 13, 2))
		_levels_list_box.add_child(card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		card.add_child(row)

		var info_v := VBoxContainer.new()
		info_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_v.add_theme_constant_override("separation", 3)
		row.add_child(info_v)

		var star_str := "★".repeat(stars) + "☆".repeat(3 - stars)
		info_v.add_child(UIThemeHelper.make_label("%s   %s" % [String(lv["name"]), star_str], 18, Color.WHITE))
		var sub_col := UIThemeHelper.COL_NITRO if bool(lv.get("is_night", false)) else UIThemeHelper.COL_ACCENT_GOLD
		info_v.add_child(UIThemeHelper.make_label(String(lv["subtitle"]), 14, sub_col))
		var desc := UIThemeHelper.make_label(String(lv["description"]), 13, UIThemeHelper.COL_MUTED)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info_v.add_child(desc)

		var action_col := VBoxContainer.new()
		action_col.alignment = BoxContainer.ALIGNMENT_CENTER
		action_col.add_theme_constant_override("separation", 6)
		row.add_child(action_col)

		var go_btn := Button.new()
		go_btn.text = "RACE ▶"
		UIThemeHelper.style_button(go_btn, UIThemeHelper.COL_SUCCESS, Vector2(128, 42), 17, true)
		var captured_idx: int = i
		var captured_lv: Dictionary = lv
		go_btn.pressed.connect(func() -> void:
			_click()
			if MultiplayerManager != null:
				MultiplayerManager.leave_room()
			if GameState != null:
				GameState.select_biome_map(captured_idx, false)
				GameState.is_test_drive = false
				GameState.save_game()
			_launch_world_async(String(captured_lv["name"]), String(captured_lv["subtitle"]))
		)
		action_col.add_child(go_btn)

		var roam_btn := Button.new()
		roam_btn.text = "FREE ROAM"
		UIThemeHelper.style_button(roam_btn, Color(0.14, 0.44, 0.76), Vector2(128, 36), 14)
		roam_btn.pressed.connect(func() -> void:
			_click()
			if MultiplayerManager != null:
				MultiplayerManager.leave_room()
			if GameState != null:
				GameState.select_biome_map(captured_idx, true)
				GameState.is_test_drive = false
				GameState.save_game()
			_launch_world_async("FREE ROAM • " + String(captured_lv["short_biome"]).to_upper(), "OPEN EXPLORATION • UNLIMITED NITRO GATE LOOP")
		)
		action_col.add_child(roam_btn)


func _build_settings_panel(parent: Control) -> void:
	_settings_panel = PanelContainer.new()
	_settings_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_settings_panel.add_theme_stylebox_override("panel", UIThemeHelper.make_panel_style(Color(0.04, 0.06, 0.12, 0.96), UIThemeHelper.COL_NITRO, 16, 2))
	parent.add_child(_settings_panel)

	var outer_vbox := VBoxContainer.new()
	outer_vbox.add_theme_constant_override("separation", 10)
	_settings_panel.add_child(outer_vbox)

	var hdr := HBoxContainer.new()
	var t_lbl := UIThemeHelper.make_label("GRAPHICS, AUDIO & CONTROL SETTINGS", 21, UIThemeHelper.COL_ACCENT_GOLD, HORIZONTAL_ALIGNMENT_LEFT, true)
	t_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(t_lbl)
	var back_btn := Button.new()
	back_btn.text = "APPLY & BACK"
	UIThemeHelper.style_button(back_btn, UIThemeHelper.COL_SUCCESS, Vector2(150, 42), 16)
	back_btn.pressed.connect(func() -> void:
		_click()
		_show_section("home")
	)
	hdr.add_child(back_btn)
	outer_vbox.add_child(hdr)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer_vbox.add_child(scroll)

	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 9)
	scroll.add_child(list)

	# --- SECTION A: GRAPHICS & DISPLAY (Settings 1 to 7) ---
	list.add_child(UIThemeHelper.make_label("DISPLAY & GRAPHICS ENGINE", 15, UIThemeHelper.COL_NITRO))

	_add_segmented_setting_row(list, "Graphics Quality", "graphics_quality", [
		["auto", "AUTO"], ["low", "LOW"], ["medium", "MED"], ["high", "HIGH"], ["ultra", "ULTRA"]
	])
	_add_segmented_setting_row(list, "3D Resolution", "resolution_scale", [
		[0.58, "60%"], [0.74, "75%"], [0.85, "85%"], [1.00, "100%"]
	])
	_add_segmented_setting_row(list, "Shadow Quality", "shadow_quality", [
		[0, "OFF"], [1, "LOW"], [2, "MEDIUM"], [3, "HIGH"]
	])
	_add_segmented_setting_row(list, "Texture Quality", "texture_quality", [
		[0, "LOW"], [1, "MEDIUM"], [2, "HIGH"], [3, "ULTRA"]
	])
	_add_segmented_setting_row(list, "Anti-Aliasing", "anti_aliasing", [
		[0, "OFF"], [1, "FXAA"], [2, "2X MSAA"], [3, "4X MSAA"]
	])
	_add_segmented_setting_row(list, "Motion Blur", "motion_blur", [
		[true, "ON (SPEED FX)"], [false, "OFF"]
	])
	_add_segmented_setting_row(list, "Frame Rate", "target_fps", [
		[30, "30 FPS"], [60, "60 FPS"], [90, "90 FPS"], [120, "120 MAX"]
	])

	# --- SECTION B: AUDIO & SOUNDTRACK (Settings 8 & 9) ---
	list.add_child(UIThemeHelper.make_label("STEREO AUDIO & SOUNDTRACK", 15, UIThemeHelper.COL_NITRO))

	var sfx_bundle := _add_slider_setting_row(list, "Sound Volume", "sound_volume", 0.0, 1.0, 0.05, true)
	_slider_sfx = sfx_bundle["slider"]
	_lbl_sfx_val = sfx_bundle["label"]

	var mus_bundle := _add_slider_setting_row(list, "Music Volume", "music_volume", 0.0, 1.0, 0.05, true)
	_slider_music = mus_bundle["slider"]
	_lbl_music_val = mus_bundle["label"]

	# --- SECTION C: CAMERA & CONTROLS (Settings 10 & 11) ---
	list.add_child(UIThemeHelper.make_label("CAMERA & DRIVING CONTROLS", 15, UIThemeHelper.COL_NITRO))

	_add_segmented_setting_row(list, "Camera Selection", "camera_distance_preset", [
		[0, "CHASE"], [1, "CLOSE"], [2, "HOOD"], [3, "COCKPIT"], [4, "CINEMA"]
	])

	var sens_bundle := _add_slider_setting_row(list, "Control Sensitivity", "steering_sensitivity", 0.60, 1.40, 0.05, false)
	_slider_sens = sens_bundle["slider"]
	_lbl_sens_val = sens_bundle["label"]


func _add_segmented_setting_row(parent: VBoxContainer, title: String, setting_key: String, options: Array) -> void:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UIThemeHelper.make_panel_style(Color(0.08, 0.11, 0.18, 0.92), Color(1, 1, 1, 0.12), 10, 1))
	parent.add_child(card)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	card.add_child(row)

	var lbl := UIThemeHelper.make_label(title, 16, Color.WHITE)
	lbl.custom_minimum_size = Vector2(168, 0)
	row.add_child(lbl)

	var btn_box := HBoxContainer.new()
	btn_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_box.add_theme_constant_override("separation", 5)
	row.add_child(btn_box)

	var btns: Array[Dictionary] = []
	for opt in options:
		var val: Variant = opt[0]
		var txt := String(opt[1])
		var b := Button.new()
		b.text = txt
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UIThemeHelper.style_button(b, Color(0.15, 0.21, 0.31), Vector2(62, 38), 13)
		var cap_key := setting_key
		var cap_val: Variant = val
		b.pressed.connect(func() -> void:
			_click()
			if GameState != null:
				GameState.update_setting(cap_key, cap_val)
			_refresh_settings_ui()
		)
		btn_box.add_child(b)
		btns.append({"btn": b, "val": val})

	_setting_button_groups[setting_key] = btns


func _add_slider_setting_row(parent: VBoxContainer, title: String, setting_key: String, min_v: float, max_v: float, step_v: float, is_pct: bool) -> Dictionary:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UIThemeHelper.make_panel_style(Color(0.08, 0.11, 0.18, 0.92), Color(1, 1, 1, 0.12), 10, 1))
	parent.add_child(card)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)

	var lbl := UIThemeHelper.make_label(title, 16, Color.WHITE)
	lbl.custom_minimum_size = Vector2(168, 0)
	row.add_child(lbl)

	var slider := HSlider.new()
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = step_v
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.custom_minimum_size = Vector2(180, 36)
	row.add_child(slider)

	var val_lbl := UIThemeHelper.make_label("", 16, UIThemeHelper.COL_ACCENT_GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
	val_lbl.custom_minimum_size = Vector2(66, 0)
	row.add_child(val_lbl)

	var cap_key := setting_key
	var cap_pct := is_pct
	slider.value_changed.connect(func(v: float) -> void:
		if GameState != null:
			GameState.update_setting(cap_key, v)
		val_lbl.text = ("%d%%" % int(roundf(v * 100.0))) if cap_pct else ("%.2fx" % v)
	)
	return {"slider": slider, "label": val_lbl}


func _refresh_settings_ui() -> void:
	if GameState == null:
		return
	for key in _setting_button_groups.keys():
		var cur_v: Variant = GameState.settings.get(key)
		var arr: Array = _setting_button_groups[key]
		for entry_v in arr:
			var entry: Dictionary = entry_v
			var btn: Button = entry["btn"]
			var target_v: Variant = entry["val"]
			var is_match := false
			if typeof(target_v) == TYPE_FLOAT:
				is_match = (absf(float(cur_v) - float(target_v)) < 0.05)
			elif typeof(target_v) == TYPE_INT:
				is_match = (int(roundf(float(cur_v))) == int(target_v))
			elif typeof(target_v) == TYPE_BOOL:
				is_match = (bool(cur_v) == bool(target_v))
			else:
				is_match = (String(cur_v) == String(target_v))
			UIThemeHelper.style_button(btn, UIThemeHelper.COL_ACCENT if is_match else Color(0.14, 0.19, 0.28), Vector2(58, 38), 13)

	if _slider_sfx != null:
		var sv := float(GameState.settings.get("sound_volume", 0.86))
		_slider_sfx.set_value_no_signal(sv)
		_lbl_sfx_val.text = "%d%%" % int(roundf(sv * 100.0))
	if _slider_music != null:
		var mv := float(GameState.settings.get("music_volume", 0.74))
		_slider_music.set_value_no_signal(mv)
		_lbl_music_val.text = "%d%%" % int(roundf(mv * 100.0))
	if _slider_sens != null:
		var cv := float(GameState.settings.get("steering_sensitivity", 0.95))
		_slider_sens.set_value_no_signal(cv)
		_lbl_sens_val.text = "%.2fx" % cv


func _exit_tree() -> void:
	if GameState != null and GameState.settings_changed.is_connected(_on_settings_updated):
		GameState.settings_changed.disconnect(_on_settings_updated)


func _show_section(section: String) -> void:
	var panels := {
		"home": _home_panel,
		"campaign": _campaign_panel,
		"multiplayer": _multiplayer_panel,
		"garage": _garage_panel,
		"levels": _levels_panel,
		"settings": _settings_panel,
	}
	for k in panels.keys():
		var k_str: String = String(k)
		var p: Control = panels[k_str] as Control
		if p == null:
			continue
		var active: bool = (k_str == section)
		p.visible = active
		if active:
			p.modulate.a = 0.0
			var tw := create_tween()
			tw.tween_property(p, "modulate:a", 1.0, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_refresh_header()


func _refresh_header() -> void:
	if GameState == null:
		return
	_coins_lbl.text = GameState.get_coins_display_text()
	var v_spec := VehicleCatalog.get_vehicle_by_id(GameState.selected_vehicle_id)
	var total_stars := GameState.get_total_campaign_stars()
	_summary_lbl.text = "%s  •  CAREER LV.%d (%d★)" % [String(v_spec["name"]).to_upper(), GameState.selected_campaign_level, total_stars]
	if _quick_camp_btn != null:
		_quick_camp_btn.text = "▶  PLAY CAMPAIGN LEVEL %d" % GameState.selected_campaign_level


func _click() -> void:
	if AudioManager != null:
		AudioManager.play_sfx("click", 1.0, -6.0)
