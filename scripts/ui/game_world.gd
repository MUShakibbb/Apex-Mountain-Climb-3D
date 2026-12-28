class_name GameWorld
extends Node3D

# v4.0 Master AAA 10-World, 100-Level Campaign, Free-Roam & Cloud Multiplayer Orchestrator:
# - Orchestrates MountainTerrainBuilder + WorldArchitectureBuilder + TrafficAndObstacles + CockpitInterior3D
# - Toggleable Radial Velocity Speed & Nitro Motion Blur post-processing shader layer
# - Automatic 3D Vehicle High-Beam Headlights at night, in rainstorms, and inside 3D Tunnels!
# - Map-matched 44.1 kHz Stereo Racing Soundtracks + Stereo Environmental Ambience Loops

var level_index: int = 100
var level_data: Dictionary = {}
var active_weather: String = "clear"

var world_env: WorldEnvironment
var sun_light: DirectionalLight3D
var terrain_builder: MountainTerrainBuilder
var traffic_system: TrafficAndObstacles
var weather_system: WeatherSystem
var vehicle: OffroadVehicle
var chase_camera: ChaseCamera3D
var tire_tracks: TireTrackSystem
var vehicle_vfx: VehicleVFX
var hud: HUDController

var _motion_blur_layer: CanvasLayer
var _motion_blur_rect: ColorRect
var _motion_blur_mat: ShaderMaterial

var is_multiplayer_race: bool = false
var is_free_roam: bool = false
var remote_avatars: Dictionary = {}
var _net_send_accum: float = 0.0
var _countdown_remaining: float = 0.0
var _last_countdown_int: int = -1
var _progress_hint_idx: int = 0

var _fps_eval_timer: float = 0.0
var _fps_frame_counter: int = 0
var _adaptive_scale_cur: float = 0.78

var last_checkpoint_transform: Transform3D = Transform3D.IDENTITY
var elapsed_sec: float = 0.0
var max_distance_reached: float = 0.0
var checkpoints_cleared: int = 0
var run_coins_collected: int = 0
var recovery_count: int = 0
var clean_airtime_bonus: int = 0
var live_score: int = 0
var level_finished: bool = false


func _ready() -> void:
	get_tree().paused = false
	is_multiplayer_race = (MultiplayerManager != null and MultiplayerManager.is_multiplayer_active())

	if GameState != null:
		if not is_multiplayer_race and GameState.play_mode == "campaign" and GameState.selected_level_index < 100:
			GameState.select_campaign_stage(GameState.selected_campaign_level)
		level_index = GameState.selected_level_index
		is_free_roam = (GameState.free_roam_mode and not is_multiplayer_race and level_index < 100)
	level_data = LevelCatalog.get_level(level_index)

	active_weather = String(level_data.get("weather", "clear"))
	if GameState != null and GameState.selected_weather_override != "default":
		active_weather = GameState.selected_weather_override

	_setup_environment_and_lighting()
	_setup_terrain_weather_and_vehicles()
	_setup_motion_blur_layer()
	_setup_hud()
	if GameState != null:
		GameState.apply_runtime_settings()
	_apply_graphics_settings()

	if GameState != null and not GameState.settings_changed.is_connected(_apply_graphics_settings):
		GameState.settings_changed.connect(_apply_graphics_settings)

	if is_multiplayer_race:
		_setup_multiplayer_hooks()
		_countdown_remaining = 3.2
		vehicle.controls_enabled = false
	elif not is_free_roam:
		_countdown_remaining = 1.9
		vehicle.controls_enabled = false

	if AudioManager != null:
		AudioManager.set_engine_running(true)
		AudioManager.play_music(String(level_data.get("music", "rush")))
		var amb_key := "rain" if active_weather in ["rain", "storm"] else String(level_data.get("ambience", "wind"))
		AudioManager.play_ambience(amb_key)


func _exit_tree() -> void:
	if GameState != null and GameState.settings_changed.is_connected(_apply_graphics_settings):
		GameState.settings_changed.disconnect(_apply_graphics_settings)
	if AudioManager != null:
		AudioManager.set_engine_running(false)
		AudioManager.stop_ambience()


var _post_fx_strength: float = 0.85
var _motion_blur_enabled: bool = true


func _setup_environment_and_lighting() -> void:
	var env_cfg: Dictionary = level_data.get("environment", {})
	var is_night := bool(level_data.get("is_night", false))

	world_env = WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = preload("res://shaders/atmospheric_volumetric_sky.gdshader")
	sky_mat.set_shader_parameter("sky_top_tint", env_cfg.get("sky_top", Color(0.12, 0.42, 0.84)))
	sky_mat.set_shader_parameter("sky_horizon_tint", env_cfg.get("sky_horizon", Color(0.66, 0.84, 0.97)))
	sky_mat.set_shader_parameter("ground_tint", env_cfg.get("ground_horizon", Color(0.30, 0.38, 0.34)))
	sky_mat.set_shader_parameter("sun_color_tint", env_cfg.get("sun_color", Color(1.0, 0.92, 0.78)))
	sky_mat.set_shader_parameter("night_factor", 1.0 if is_night else 0.0)
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.88
	env.ambient_light_color = env_cfg.get("sky_horizon", Color(0.68, 0.80, 0.92)).lerp(Color.WHITE, 0.30)
	env.ambient_light_energy = 0.88
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.98
	env.glow_enabled = true
	env.glow_hdr_threshold = 1.48
	env.glow_hdr_scale = 1.4
	env.glow_intensity = 0.38
	env.glow_strength = 0.88
	env.glow_bloom = 0.10
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.fog_enabled = true
	env.fog_light_color = env_cfg.get("fog_color", Color(0.66, 0.80, 0.92))
	env.fog_density = float(env_cfg.get("fog_density", 0.00075))
	env.fog_sky_affect = 0.14
	world_env.environment = env
	add_child(world_env)

	sun_light = DirectionalLight3D.new()
	sun_light.light_color = env_cfg.get("sun_color", Color(1.0, 0.94, 0.84))
	sun_light.light_energy = float(env_cfg.get("sun_energy", 1.42))
	sun_light.rotation_degrees = Vector3(
		float(env_cfg.get("sun_pitch_deg", -34.0)),
		float(env_cfg.get("sun_yaw_deg", 32.0)),
		0.0
	)
	sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun_light.directional_shadow_max_distance = 82.0
	add_child(sun_light)


func _sync_vehicle_pbr_wetness(wet: float) -> void:
	if vehicle == null:
		return
	var w := clampf(wet, 0.0, 1.0)
	var stack: Array[Node] = [vehicle]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			var mat := mi.material_override as ShaderMaterial
			if mat == null and mi.mesh != null and mi.mesh.get_surface_count() > 0:
				mat = mi.mesh.surface_get_material(0) as ShaderMaterial
			if mat != null and mat.shader != null:
				var sp := String(mat.shader.resource_path)
				if sp.ends_with("vehicle_pbr_paint.gdshader") or sp.ends_with("wheel_pbr.gdshader"):
					mat.set_shader_parameter("wetness", w)
		for ch in cur.get_children():
			stack.append(ch)


func _setup_terrain_weather_and_vehicles() -> void:
	terrain_builder = MountainTerrainBuilder.new()
	terrain_builder.name = "MountainWorld"
	terrain_builder.free_roam_mode = is_free_roam
	add_child(terrain_builder)
	terrain_builder.build_level(level_data)

	terrain_builder.checkpoint_reached.connect(_on_checkpoint_reached)
	terrain_builder.coin_collected.connect(_on_coin_collected)
	terrain_builder.finish_reached.connect(_on_finish_reached)

	var total_racers := MultiplayerManager.players.size() if is_multiplayer_race else 1
	var my_slot := MultiplayerManager.get_slot_for_uid(MultiplayerManager.local_uid) if is_multiplayer_race else 0
	last_checkpoint_transform = terrain_builder.get_spawn_transform_for_slot(my_slot, total_racers)

	var vid := "sakib"
	var upgs := {"engine": 2, "suspension": 2, "tires": 2, "nitro": 2}
	if GameState != null:
		vid = GameState.selected_vehicle_id
		upgs = {
			"engine": GameState.get_upgrade_level(vid, "engine"),
			"suspension": GameState.get_upgrade_level(vid, "suspension"),
			"tires": GameState.get_upgrade_level(vid, "tires"),
			"nitro": GameState.get_upgrade_level(vid, "nitro"),
		}
	var v_spec := VehicleCatalog.get_configured_vehicle(vid, upgs)

	vehicle = OffroadVehicle.new()
	vehicle.name = "PlayerOffroadVehicle"
	vehicle.surface_query_callable = terrain_builder.query_surface_at
	add_child(vehicle)
	vehicle.setup_from_spec(v_spec)
	vehicle.global_transform = last_checkpoint_transform
	_progress_hint_idx = terrain_builder.find_exact_station_index(vehicle.global_position)
	vehicle.station_hint_idx = _progress_hint_idx
	vehicle.overturned_changed.connect(_on_vehicle_overturned_changed)

	tire_tracks = TireTrackSystem.new()
	tire_tracks.vehicle = vehicle
	add_child(tire_tracks)

	vehicle_vfx = VehicleVFX.new()
	add_child(vehicle_vfx)
	vehicle_vfx.setup(vehicle, bool(level_data.get("is_paved", true)))

	chase_camera = ChaseCamera3D.new()
	chase_camera.current = true
	add_child(chase_camera)
	chase_camera.attach_to_vehicle(vehicle)

	weather_system = WeatherSystem.new()
	add_child(weather_system)
	weather_system.setup(active_weather, chase_camera, sun_light, world_env, level_data.get("environment", {}), terrain_builder)
	var wet_amt := weather_system.get_wetness_amount()
	terrain_builder.set_wetness(wet_amt)
	_sync_vehicle_pbr_wetness(wet_amt)

	traffic_system = TrafficAndObstacles.new()
	traffic_system.name = "TrafficAndObstacles"
	add_child(traffic_system)
	traffic_system.setup(terrain_builder, vehicle, level_data, is_multiplayer_race)

	var need_lights := bool(level_data.get("is_night", false)) or weather_system.is_dark_condition()
	vehicle_vfx.set_headlights_active(need_lights)

	if is_multiplayer_race:
		for uid in MultiplayerManager.players.keys():
			if uid == MultiplayerManager.local_uid:
				continue
			_spawn_or_update_remote_avatar(uid, MultiplayerManager.players[uid])


func _setup_motion_blur_layer() -> void:
	_motion_blur_layer = CanvasLayer.new()
	_motion_blur_layer.layer = 1 # Below HUDController (layer = 2) so HUD stays 100% sharp!
	add_child(_motion_blur_layer)

	_motion_blur_rect = ColorRect.new()
	_motion_blur_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_motion_blur_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_motion_blur_mat = ShaderMaterial.new()
	_motion_blur_mat.shader = preload("res://shaders/speed_motion_blur.gdshader")
	_motion_blur_mat.set_shader_parameter("is_night_map", 1.0 if bool(level_data.get("is_night", false)) else 0.0)
	_motion_blur_mat.set_shader_parameter("post_fx_strength", _post_fx_strength)
	_motion_blur_rect.material = _motion_blur_mat
	_motion_blur_layer.add_child(_motion_blur_rect)


func _setup_multiplayer_hooks() -> void:
	MultiplayerManager.remote_vehicle_state_received.connect(_on_remote_vehicle_state)
	MultiplayerManager.remote_racer_finished.connect(_on_remote_racer_finished)
	MultiplayerManager.lobby_players_updated.connect(func(pdict: Dictionary) -> void:
		for uid in pdict.keys():
			if uid != MultiplayerManager.local_uid and not remote_avatars.has(uid):
				_spawn_or_update_remote_avatar(uid, pdict[uid])
		for existing in remote_avatars.keys().duplicate():
			if not pdict.has(existing):
				(remote_avatars[existing] as Node3D).queue_free()
				remote_avatars.erase(existing)
	)


func _spawn_or_update_remote_avatar(uid: String, pinfo: Dictionary) -> void:
	var slot := MultiplayerManager.get_slot_for_uid(uid)
	var xf := terrain_builder.get_spawn_transform_for_slot(slot, maxi(2, MultiplayerManager.players.size()))
	var av := RemoteRacerAvatar.new()
	add_child(av)
	av.setup(uid, String(pinfo.get("name", "Friend")), String(pinfo.get("vehicle_id", "nasrullah")), xf)
	remote_avatars[uid] = av


func _on_remote_vehicle_state(uid: String, pkt: Dictionary) -> void:
	if not remote_avatars.has(uid):
		if MultiplayerManager.players.has(uid):
			_spawn_or_update_remote_avatar(uid, MultiplayerManager.players[uid])
		else:
			_spawn_or_update_remote_avatar(uid, {"name": "Friend", "vehicle_id": "nasrullah"})
	(remote_avatars[uid] as RemoteRacerAvatar).apply_network_state(pkt)


func _on_remote_racer_finished(_uid: String, pname: String, ftime: float) -> void:
	if hud != null:
		hud.show_toast("%s FINISHED IN %.1fs!" % [pname.to_upper(), ftime], 3.0)
		if level_finished:
			_refresh_mp_victory_standings()


func _setup_hud() -> void:
	hud = HUDController.new()
	add_child(hud)
	var mode_tag := " [FREE ROAM]" if is_free_roam else ""
	hud.show_toast("%s%s  —  %s" % [String(level_data["name"]), mode_tag, String(level_data["subtitle"])], 2.8)
	if chase_camera != null:
		hud.set_camera_mode_badge(chase_camera.preset_index, chase_camera.get_current_mode_name())
		chase_camera.camera_mode_changed.connect(func(m_idx: int, m_name: String) -> void:
			hud.set_camera_mode_badge(m_idx, m_name)
		)

	hud.recover_requested.connect(recover_vehicle)
	hud.camera_cycle_requested.connect(func() -> void:
		var mode_name := chase_camera.cycle_preset()
		hud.show_toast("CAMERA: %s" % mode_name.to_upper(), 1.6)
	)
	hud.camera_preset_selected.connect(func(p_idx: int) -> void:
		var mode_name := chase_camera.set_preset_index(p_idx, true)
		hud.show_toast("CAMERA: %s" % mode_name.to_upper(), 1.6)
	)
	hud.camera_zoom_changed.connect(func(dz: float) -> void:
		chase_camera.adjust_distance(dz)
	)
	hud.restart_requested.connect(func() -> void:
		get_tree().reload_current_scene()
	)
	hud.main_menu_requested.connect(func() -> void:
		get_tree().change_scene_to_file("res://scenes/main.tscn")
	)
	hud.garage_requested.connect(func() -> void:
		get_tree().change_scene_to_file("res://scenes/main.tscn")
	)
	hud.next_level_requested.connect(func() -> void:
		if GameState != null:
			if level_index >= 100 and level_index < 199:
				GameState.select_campaign_stage((level_index - 99) + 1)
			elif level_index < 9:
				GameState.select_biome_map(level_index + 1, is_free_roam)
			GameState.save_game()
		get_tree().reload_current_scene()
	)


func _apply_graphics_settings() -> void:
	if GameState == null:
		return
	var quality := String(GameState.settings.get("graphics_quality", "high"))
	var shadow_q := clampi(int(GameState.settings.get("shadow_quality", 2)), 0, 3)
	var tex_q := clampi(int(GameState.settings.get("texture_quality", 2)), 0, 3)
	_motion_blur_enabled = bool(GameState.settings.get("motion_blur", true))

	match quality:
		"turbo":
			_post_fx_strength = 0.0
		"low":
			_post_fx_strength = 0.35
		"medium", "auto":
			_post_fx_strength = 0.72
		_:
			_post_fx_strength = 0.88

	if sun_light != null:
		sun_light.shadow_enabled = (shadow_q > 0)
		var shadow_dists: Array[float] = [0.0, 52.0, 82.0, 125.0]
		sun_light.directional_shadow_max_distance = shadow_dists[shadow_q]

	if terrain_builder != null:
		terrain_builder.set_texture_detail_level(tex_q)

	if weather_system != null:
		weather_system.set_cloud_quality(quality)

	if world_env != null and world_env.environment != null:
		var env := world_env.environment
		env.fog_enabled = not (quality in ["turbo", "low"])
		env.glow_enabled = not (quality == "turbo")
		env.glow_intensity = 0.28 if quality == "low" else (0.42 if quality in ["medium", "auto"] else 0.48)

	if chase_camera != null:
		match quality:
			"turbo", "low":
				chase_camera.far = 900.0
			"ultra":
				chase_camera.far = 1900.0
			"high":
				chase_camera.far = 1650.0
			_:
				chase_camera.far = 1350.0
		var desired_cam := clampi(int(GameState.settings.get("camera_distance_preset", 0)), 0, ChaseCamera3D.PRESETS.size() - 1)
		if chase_camera.preset_index != desired_cam:
			chase_camera.set_preset_index(desired_cam, false)

	if _motion_blur_layer != null:
		_motion_blur_layer.visible = (_motion_blur_enabled or _post_fx_strength > 0.01)
	if _motion_blur_mat != null:
		_motion_blur_mat.set_shader_parameter("post_fx_strength", _post_fx_strength)
		if not _motion_blur_enabled:
			_motion_blur_mat.set_shader_parameter("blur_strength", 0.0)
			_motion_blur_mat.set_shader_parameter("nitro_intensity", 0.0)

	var vp := get_viewport()
	if vp != null:
		_adaptive_scale_cur = vp.scaling_3d_scale


func _process(delta: float) -> void:
	# Update 6-Stage Cinematic Post-Processing (Peripheral Motion Blur + Sun God Rays + Film Grading)
	if _motion_blur_layer != null and _motion_blur_layer.visible and _motion_blur_mat != null and vehicle != null:
		var total_blur := 0.0
		var nit_f := 0.0
		if _motion_blur_enabled:
			var spd_factor := clampf((vehicle.speed_kmh - 68.0) / 135.0, 0.0, 0.85)
			nit_f = 1.0 if vehicle.is_nitro_active else 0.0
			total_blur = clampf(spd_factor + nit_f * 0.55, 0.0, 1.0)

		var show_post := (total_blur > 0.01) or (_post_fx_strength > 0.01)
		_motion_blur_rect.visible = show_post
		if show_post:
			_motion_blur_mat.set_shader_parameter("blur_strength", total_blur)
			_motion_blur_mat.set_shader_parameter("nitro_intensity", nit_f)
			_motion_blur_mat.set_shader_parameter("post_fx_strength", _post_fx_strength)

			# Project live 3D sun direction into screen UV for volumetric sunlight shafts (God Rays)
			var sun_vis := 0.0
			if sun_light != null and chase_camera != null and not bool(level_data.get("is_night", false)):
				var sun_dir := sun_light.global_transform.basis.z.normalized()
				var cam_fwd := -chase_camera.global_transform.basis.z.normalized()
				var align := cam_fwd.dot(sun_dir)
				if align > 0.15 and sun_dir.y > -0.05:
					var vp_size := get_viewport().get_visible_rect().size
					if vp_size.x > 1.0 and vp_size.y > 1.0:
						var sun_world := chase_camera.global_position + sun_dir * 600.0
						var sp := chase_camera.unproject_position(sun_world)
						var suv := Vector2(sp.x / vp_size.x, sp.y / vp_size.y)
						_motion_blur_mat.set_shader_parameter("sun_screen_uv", suv)
						var weather_atten := 0.30 if active_weather in ["rain", "storm"] else 1.0
						sun_vis = clampf((align - 0.15) / 0.55, 0.0, 1.0) * weather_atten
						_motion_blur_mat.set_shader_parameter("sun_tint", sun_light.light_color)
			_motion_blur_mat.set_shader_parameter("sun_visible", sun_vis)

	# Smart Real-Time Auto-60FPS Adaptive Scaler (active only when Graphics Quality == "auto")
	if GameState == null or String(GameState.settings.get("graphics_quality", "high")) != "auto":
		return
	if elapsed_sec < 1.0 or get_tree().paused:
		return
	_fps_frame_counter += 1
	_fps_eval_timer += delta
	if _fps_eval_timer >= 1.0:
		var measured_fps := float(_fps_frame_counter) / _fps_eval_timer
		_fps_frame_counter = 0
		_fps_eval_timer = 0.0
		var vp := get_viewport()
		if vp != null:
			if measured_fps < 44.0:
				if sun_light != null and sun_light.shadow_enabled:
					sun_light.shadow_enabled = false
				if _adaptive_scale_cur > 0.54:
					_adaptive_scale_cur = maxf(0.54, _adaptive_scale_cur - 0.06)
					vp.scaling_3d_scale = _adaptive_scale_cur
			elif measured_fps > 58.0 and _adaptive_scale_cur < 0.82:
				_adaptive_scale_cur = minf(0.82, _adaptive_scale_cur + 0.03)
				vp.scaling_3d_scale = _adaptive_scale_cur


func _physics_process(delta: float) -> void:
	if vehicle == null or terrain_builder == null:
		return

	# Allow automated QA override to bypass start countdown immediately
	if hud != null and hud.qa_override_active and _countdown_remaining > 0.0:
		_countdown_remaining = 0.0
		vehicle.controls_enabled = true
		hud.set_countdown_banner("")

	if _countdown_remaining > 0.0:
		_countdown_remaining -= delta
		vehicle.controls_enabled = false
		vehicle.brake_input = 1.0
		var c_num := int(ceil(_countdown_remaining * (1.5 if not is_multiplayer_race else 1.0)))
		if c_num != _last_countdown_int and c_num >= 1:
			_last_countdown_int = c_num
			hud.set_countdown_banner("%d" % mini(3, c_num))
			if AudioManager != null:
				AudioManager.play_sfx("countdown", 1.0, -3.0)
		if _countdown_remaining <= 0.0:
			vehicle.controls_enabled = true
			hud.set_countdown_banner("GO!!")
			if AudioManager != null:
				AudioManager.play_sfx("go", 1.0, -2.0)
			get_tree().create_timer(0.75).timeout.connect(func() -> void:
				if is_instance_valid(hud):
					hud.set_countdown_banner("")
			)
	elif not level_finished:
		elapsed_sec += delta
		var inputs := hud.get_combined_inputs()
		vehicle.throttle_input = float(inputs["throttle"])
		vehicle.brake_input = float(inputs["brake"])
		vehicle.steer_input = float(inputs["steer"])
		vehicle.handbrake_input = float(inputs["handbrake"])
		vehicle.nitro_input = float(inputs["nitro"])
	else:
		vehicle.controls_enabled = false
		vehicle.throttle_input = 0.0
		vehicle.nitro_input = 0.0
		vehicle.brake_input = 0.85

	if not level_finished:
		terrain_builder.check_coin_pickups(vehicle.global_position)

	var p_info := terrain_builder.get_progress_info(vehicle.global_position, _progress_hint_idx)
	_progress_hint_idx = int(p_info.get("station_idx", _progress_hint_idx))

	# Automatically engage 3D vehicle headlights inside tunnels, at night, or in storms!
	if vehicle_vfx != null:
		var want_hl := bool(level_data.get("is_night", false)) or (weather_system != null and weather_system.is_dark_condition()) or bool(p_info.get("in_tunnel", false))
		vehicle_vfx.set_headlights_active(want_hl)

	var cur_dist := float(p_info.get("distance_m", 0.0))
	if cur_dist > max_distance_reached:
		max_distance_reached = cur_dist

	if vehicle.is_airborne and vehicle.speed_kmh > 25.0 and not level_finished:
		clean_airtime_bonus += int(delta * 60.0)

	if bool(p_info.get("fell_off_cliff", false)) and not level_finished:
		hud.show_toast("RECOVERING TO HIGHWAY...", 1.8)
		recover_vehicle()

	var mp_rank_str := ""
	if is_multiplayer_race and MultiplayerManager != null:
		_net_send_accum += delta
		if _net_send_accum >= 0.05:
			_net_send_accum = 0.0
			MultiplayerManager.send_local_vehicle_state(vehicle, float(p_info.get("progress", 0.0)))
		var standings := MultiplayerManager.get_live_standings()
		var my_pos := 1
		for idx in range(standings.size()):
			if String(standings[idx].get("uid", "")) == MultiplayerManager.local_uid:
				my_pos = idx + 1
				break
		var suffixes: Array[String] = ["ST", "ND", "RD", "TH"]
		var ord_suffix: String = suffixes[mini(3, my_pos - 1)]
		mp_rank_str = "POS %d%s / %d  •  CODE %s" % [my_pos, ord_suffix, maxi(1, standings.size()), MultiplayerManager.room_code]

	live_score = int(max_distance_reached * 5.0) + checkpoints_cleared * 300 + run_coins_collected * 25 + clean_airtime_bonus
	var stage_hdr := (String(level_data.get("name", "STAGE")) + (" • FREE ROAM" if is_free_roam else "")).to_upper()
	hud.update_hud(vehicle, p_info, elapsed_sec, live_score, stage_hdr, mp_rank_str)


func recover_vehicle() -> void:
	if vehicle == null or level_finished:
		return
	recovery_count += 1
	vehicle.recover_to_transform(last_checkpoint_transform)
	_progress_hint_idx = terrain_builder.find_exact_station_index(vehicle.global_position)
	vehicle.station_hint_idx = _progress_hint_idx
	if tire_tracks != null:
		tire_tracks.clear_tracks()
	hud.set_overturn_prompt(false)
	hud.show_toast("RECOVERED TO CHECKPOINT • NITRO FULL!", 1.8)


func _on_vehicle_overturned_changed(is_ov: bool) -> void:
	if not level_finished and hud != null:
		hud.set_overturn_prompt(is_ov)


func _on_checkpoint_reached(cp_idx: int, respawn_xf: Transform3D) -> void:
	if level_finished:
		return
	last_checkpoint_transform = respawn_xf
	if cp_idx == 98 and is_free_roam:
		checkpoints_cleared += 1
		if hud != null:
			hud.show_toast("FREE ROAM CIRCUIT LAP COMPLETE! • +100% NITRO!", 2.4)
		if AudioManager != null:
			AudioManager.play_sfx("victory", 1.05, -3.0)
		return
	if cp_idx == 99 and is_free_roam:
		checkpoints_cleared += 1
		if hud != null:
			hud.show_toast("SUMMIT EXPRESSWAY TURNAROUND • +100% NITRO!", 2.2)
		if AudioManager != null:
			AudioManager.play_sfx("checkpoint", 1.15, -3.0)
		return
	checkpoints_cleared += 1
	if vehicle != null:
		vehicle.add_nitro(50.0)
	if AudioManager != null:
		AudioManager.play_sfx("checkpoint", 1.0 + float(mini(cp_idx, 8)) * 0.04, -3.0)
	if hud != null:
		var cp_title := ("RETURN BOULEVARD CP" if cp_idx >= 50 else ("CHECKPOINT %d" % (cp_idx + 1)))
		hud.show_toast("%s!  +50%% NITRO" % cp_title, 2.0)


func _on_coin_collected(val: int, world_pos: Vector3) -> void:
	run_coins_collected += val
	if vehicle != null:
		vehicle.add_nitro(18.0)
	if GameState != null:
		GameState.add_coins(val)
	if vehicle_vfx != null:
		vehicle_vfx.trigger_coin_burst(world_pos)
	if AudioManager != null:
		AudioManager.play_sfx("coin", randf_range(0.97, 1.08), -5.0)


var _saved_stars: int = 3
var _saved_final_score: int = 0
var _saved_reward_coins: int = 0


func _on_finish_reached() -> void:
	if level_finished:
		return
	level_finished = true
	vehicle.controls_enabled = false

	if is_multiplayer_race and MultiplayerManager != null:
		MultiplayerManager.broadcast_local_finish(elapsed_sec)

	var par_t := float(level_data.get("par_time_sec", 80.0))
	var time_bonus := maxi(0, int((par_t * 1.35 - elapsed_sec) * 18.0))
	var clean_bonus := 500 if recovery_count == 0 else maxi(0, 250 - recovery_count * 80)
	_saved_final_score = live_score + 800 + time_bonus + clean_bonus

	_saved_stars = 1
	if elapsed_sec <= par_t * 1.22:
		_saved_stars = 2
	if elapsed_sec <= par_t and recovery_count <= 1:
		_saved_stars = 3

	_saved_reward_coins = int(level_data.get("completion_reward", 500)) + _saved_stars * 150
	if GameState != null:
		GameState.record_level_completion(level_index, _saved_final_score, elapsed_sec, _saved_stars, _saved_reward_coins)

	if AudioManager != null:
		AudioManager.play_sfx("victory", 1.0, -2.0)

	_refresh_mp_victory_standings()


func _refresh_mp_victory_standings() -> void:
	if hud == null:
		return
	var mp_txt := ""
	if is_multiplayer_race and MultiplayerManager != null:
		var standings := MultiplayerManager.get_live_standings()
		var lines: Array[String] = ["--- LIVE PODIUM STANDINGS ---"]
		for idx in range(standings.size()):
			var p: Dictionary = standings[idx]
			var pname := String(p.get("name", "Racer"))
			var car_name := String(VehicleCatalog.get_vehicle_by_id(String(p.get("vehicle_id", "sakib")))["name"])
			if bool(p.get("finished", false)):
				lines.append("#%d  %s (%s) — %.2f s" % [idx + 1, pname, car_name, float(p.get("finish_time", 0.0))])
			else:
				lines.append("#%d  %s (%s) — %d%% climbed" % [idx + 1, pname, car_name, int(roundf(float(p.get("progress", 0.0)) * 100.0))])
		mp_txt = "\n".join(lines)

	var par_t := float(level_data.get("par_time_sec", 80.0))
	var has_next := false
	var next_lbl := "NEXT LEVEL ▶"
	if level_index >= 100 and level_index < 199:
		has_next = true
		next_lbl = "LEVEL %d ▶" % ((level_index - 99) + 1)
	elif level_index < 9:
		has_next = true
		next_lbl = "NEXT MAP ▶"

	hud.show_victory(_saved_stars, elapsed_sec, par_t, _saved_final_score, run_coins_collected, has_next, next_lbl, mp_txt)
