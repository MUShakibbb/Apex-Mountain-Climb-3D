class_name GameWorld
extends Node3D

# Main 60+ FPS Solo & Online Multiplayer 3D Mountain Climb Gameplay Orchestrator.

var level_index: int = 0
var level_data: Dictionary = {}
var active_weather: String = "clear"

var world_env: WorldEnvironment
var sun_light: DirectionalLight3D
var terrain_builder: MountainTerrainBuilder
var weather_system: WeatherSystem
var vehicle: OffroadVehicle
var chase_camera: ChaseCamera3D
var tire_tracks: TireTrackSystem
var vehicle_vfx: VehicleVFX
var hud: HUDController

# Multiplayer state
var is_multiplayer_race: bool = false
var remote_avatars: Dictionary = {} # peer_uid -> RemoteRacerAvatar
var _net_send_accum: float = 0.0
var _countdown_remaining: float = 0.0
var _last_countdown_int: int = -1
var _progress_hint_idx: int = 0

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
	if GameState != null:
		level_index = GameState.selected_level_index
	level_data = LevelCatalog.get_level(level_index)

	active_weather = String(level_data.get("weather", "clear"))
	if GameState != null and GameState.selected_weather_override != "default":
		active_weather = GameState.selected_weather_override

	is_multiplayer_race = (MultiplayerManager != null and MultiplayerManager.is_multiplayer_active())

	_setup_environment_and_lighting()
	_setup_terrain_weather_and_vehicles()
	_setup_hud()
	_apply_graphics_settings()

	if GameState != null and not GameState.settings_changed.is_connected(_apply_graphics_settings):
		GameState.settings_changed.connect(_apply_graphics_settings)

	if is_multiplayer_race:
		_setup_multiplayer_hooks()
		_countdown_remaining = 3.2
		vehicle.controls_enabled = false

	if AudioManager != null:
		AudioManager.set_engine_running(true)


func _exit_tree() -> void:
	if AudioManager != null:
		AudioManager.set_engine_running(false)


func _setup_environment_and_lighting() -> void:
	var env_cfg: Dictionary = level_data.get("environment", {})

	world_env = WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = env_cfg.get("sky_top", Color(0.14, 0.44, 0.82))
	sky_mat.sky_horizon_color = env_cfg.get("sky_horizon", Color(0.66, 0.84, 0.96))
	sky_mat.ground_horizon_color = env_cfg.get("ground_horizon", Color(0.30, 0.38, 0.34))
	sky_mat.ground_bottom_color = Color(0.12, 0.13, 0.14)
	sky.sky_material = sky_mat
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.92
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = env_cfg.get("fog_color", Color(0.66, 0.80, 0.92))
	env.fog_density = float(env_cfg.get("fog_density", 0.0014))
	env.fog_sky_affect = 0.35
	world_env.environment = env
	add_child(world_env)

	sun_light = DirectionalLight3D.new()
	sun_light.light_color = env_cfg.get("sun_color", Color(1.0, 0.96, 0.88))
	sun_light.light_energy = float(env_cfg.get("sun_energy", 1.3))
	sun_light.rotation_degrees = Vector3(
		float(env_cfg.get("sun_pitch_deg", -45.0)),
		float(env_cfg.get("sun_yaw_deg", 35.0)),
		0.0
	)
	# Single-cascade orthogonal shadow mode runs up to 3.5x faster on mobile GPUs than 4-split PSSM!
	sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun_light.directional_shadow_max_distance = 72.0
	add_child(sun_light)


func _setup_terrain_weather_and_vehicles() -> void:
	terrain_builder = MountainTerrainBuilder.new()
	terrain_builder.name = "MountainWorld"
	add_child(terrain_builder)
	terrain_builder.build_level(level_data)

	terrain_builder.checkpoint_reached.connect(_on_checkpoint_reached)
	terrain_builder.coin_collected.connect(_on_coin_collected)
	terrain_builder.finish_reached.connect(_on_finish_reached)

	var total_racers := MultiplayerManager.players.size() if is_multiplayer_race else 1
	var my_slot := MultiplayerManager.get_slot_for_uid(MultiplayerManager.local_uid) if is_multiplayer_race else 0
	last_checkpoint_transform = terrain_builder.get_spawn_transform_for_slot(my_slot, total_racers)

	var vid := "sakib"
	var upgs := {"engine": 0, "suspension": 0, "tires": 0}
	if GameState != null:
		vid = GameState.selected_vehicle_id
		upgs = {
			"engine": GameState.get_upgrade_level(vid, "engine"),
			"suspension": GameState.get_upgrade_level(vid, "suspension"),
			"tires": GameState.get_upgrade_level(vid, "tires"),
		}
	var v_spec := VehicleCatalog.get_configured_vehicle(vid, upgs)

	vehicle = OffroadVehicle.new()
	vehicle.name = "PlayerOffroadVehicle"
	vehicle.surface_query_callable = terrain_builder.query_surface_at
	add_child(vehicle)
	vehicle.setup_from_spec(v_spec)
	vehicle.global_transform = last_checkpoint_transform
	vehicle.overturned_changed.connect(_on_vehicle_overturned_changed)

	tire_tracks = TireTrackSystem.new()
	tire_tracks.vehicle = vehicle
	add_child(tire_tracks)

	vehicle_vfx = VehicleVFX.new()
	add_child(vehicle_vfx)
	vehicle_vfx.setup(vehicle)

	chase_camera = ChaseCamera3D.new()
	chase_camera.current = true
	add_child(chase_camera)
	chase_camera.attach_to_vehicle(vehicle)

	# Dynamic 3D Weather System (Rain, Monsoon Storm & Lightning, Snow Blizzard, Sunset, Clear)
	weather_system = WeatherSystem.new()
	add_child(weather_system)
	weather_system.setup(active_weather, chase_camera, sun_light, world_env, level_data.get("environment", {}))
	terrain_builder.set_wetness(weather_system.get_wetness_amount())

	# Spawn 3D avatars for all friends in the multiplayer match!
	if is_multiplayer_race:
		for uid in MultiplayerManager.players.keys():
			if uid == MultiplayerManager.local_uid:
				continue
			_spawn_or_update_remote_avatar(uid, MultiplayerManager.players[uid])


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
		hud.show_toast("🏁 %s FINISHED IN %.1fs!" % [pname.to_upper(), ftime], 3.0)
		if level_finished:
			_refresh_mp_victory_standings()


func _setup_hud() -> void:
	hud = HUDController.new()
	add_child(hud)
	hud.show_toast("%s — %s" % [String(level_data["name"]), String(level_data["subtitle"])], 3.0)

	hud.recover_requested.connect(recover_vehicle)
	hud.camera_cycle_requested.connect(func() -> void:
		var mode_name := chase_camera.cycle_preset()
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
		if GameState != null and level_index < 4:
			GameState.selected_level_index = level_index + 1
		get_tree().reload_current_scene()
	)


func _apply_graphics_settings() -> void:
	if GameState == null:
		return
	GameState.apply_runtime_settings()
	var quality := String(GameState.settings.get("graphics_quality", "medium"))
	var shadows := bool(GameState.settings.get("shadows_enabled", true))

	if sun_light != null:
		sun_light.shadow_enabled = shadows and (quality != "low")
		sun_light.directional_shadow_max_distance = 95.0 if quality == "high" else 68.0

	if chase_camera != null:
		match quality:
			"low":
				chase_camera.far = 420.0
			"high":
				chase_camera.far = 850.0
			_:
				chase_camera.far = 620.0


func _physics_process(delta: float) -> void:
	if vehicle == null or terrain_builder == null:
		return

	# Synchronized 3.. 2.. 1.. GO! Multiplayer Start Countdown
	if _countdown_remaining > 0.0:
		_countdown_remaining -= delta
		vehicle.controls_enabled = false
		vehicle.brake_input = 1.0
		var c_num := int(ceil(_countdown_remaining))
		if c_num != _last_countdown_int and c_num >= 1:
			_last_countdown_int = c_num
			hud.set_countdown_banner("RACE IN %d..." % c_num)
			if AudioManager != null:
				AudioManager.play_sfx("countdown", 1.0, -3.0)
		if _countdown_remaining <= 0.0:
			vehicle.controls_enabled = true
			hud.set_countdown_banner("GO!!")
			if AudioManager != null:
				AudioManager.play_sfx("go", 1.0, -2.0)
			get_tree().create_timer(0.8).timeout.connect(func() -> void:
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
	else:
		vehicle.controls_enabled = false
		vehicle.throttle_input = 0.0
		vehicle.brake_input = 0.85

	var p_info := terrain_builder.get_progress_info(vehicle.global_position, _progress_hint_idx)
	_progress_hint_idx = int(p_info.get("station_idx", _progress_hint_idx))

	var cur_dist := float(p_info.get("distance_m", 0.0))
	if cur_dist > max_distance_reached:
		max_distance_reached = cur_dist

	if vehicle.is_airborne and vehicle.speed_kmh > 25.0 and not level_finished:
		clean_airtime_bonus += int(delta * 60.0)

	if bool(p_info.get("fell_off_cliff", false)) and not level_finished:
		hud.show_toast("FELL OFF CLIFF! RECOVERING...", 2.2)
		recover_vehicle()

	# Transmit 20 Hz multiplayer state packet & compute live race rank!
	var mp_rank_str := ""
	if is_multiplayer_race and MultiplayerManager != null:
		_net_send_accum += delta
		if _net_send_accum >= 0.05: # 20 Hz smooth state stream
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
		mp_rank_str = "🏆 POS %d%s / %d  •  ROOM %s" % [my_pos, ord_suffix, maxi(1, standings.size()), MultiplayerManager.room_code]

	live_score = int(max_distance_reached * 4.5) + checkpoints_cleared * 250 + run_coins_collected * 15 + clean_airtime_bonus
	var wallet_coins := GameState.coins if GameState != null else run_coins_collected
	hud.update_hud(vehicle, p_info, elapsed_sec, live_score, wallet_coins, mp_rank_str)


func recover_vehicle() -> void:
	if vehicle == null or level_finished:
		return
	recovery_count += 1
	vehicle.recover_to_transform(last_checkpoint_transform)
	if tire_tracks != null:
		tire_tracks.clear_tracks()
	hud.set_overturn_prompt(false)
	hud.show_toast("RECOVERED TO CHECKPOINT", 1.8)


func _on_vehicle_overturned_changed(is_ov: bool) -> void:
	if not level_finished and hud != null:
		hud.set_overturn_prompt(is_ov)


func _on_checkpoint_reached(cp_idx: int, respawn_xf: Transform3D) -> void:
	if level_finished:
		return
	checkpoints_cleared += 1
	last_checkpoint_transform = respawn_xf
	if AudioManager != null:
		AudioManager.play_sfx("checkpoint", 1.0 + float(cp_idx) * 0.04, -3.0)
	if hud != null:
		hud.show_toast("✓ CHECKPOINT %d!  +250 PTS" % (cp_idx + 1), 2.0)


func _on_coin_collected(val: int, world_pos: Vector3) -> void:
	run_coins_collected += val
	if GameState != null:
		GameState.add_coins(val)
	if vehicle_vfx != null:
		vehicle_vfx.trigger_coin_burst(world_pos)
	if AudioManager != null:
		AudioManager.play_sfx("coin", randf_range(0.97, 1.08), -5.0)


var _saved_stars: int = 3
var _saved_final_score: int = 0
var _saved_reward_coins: int = 0
var _saved_unlock_note: String = ""


func _on_finish_reached() -> void:
	if level_finished:
		return
	level_finished = true
	vehicle.controls_enabled = false

	if is_multiplayer_race and MultiplayerManager != null:
		MultiplayerManager.broadcast_local_finish(elapsed_sec)

	var par_t := float(level_data.get("par_time_sec", 90.0))
	var time_bonus := maxi(0, int((par_t * 1.35 - elapsed_sec) * 16.0))
	var clean_bonus := 400 if recovery_count == 0 else maxi(0, 200 - recovery_count * 75)
	_saved_final_score = live_score + 600 + time_bonus + clean_bonus

	_saved_stars = 1
	if elapsed_sec <= par_t * 1.20:
		_saved_stars = 2
	if elapsed_sec <= par_t and recovery_count <= 1:
		_saved_stars = 3

	_saved_reward_coins = int(level_data.get("completion_reward", 300)) + _saved_stars * 50
	_saved_unlock_note = ""
	if GameState != null:
		var res := GameState.record_level_completion(level_index, _saved_final_score, elapsed_sec, _saved_stars, _saved_reward_coins)
		var rew_v := String(res.get("unlocked_reward_vehicle", ""))
		if not rew_v.is_empty():
			var vs := VehicleCatalog.get_vehicle_by_id(rew_v)
			_saved_unlock_note = "🚙 BONUS VEHICLE UNLOCKED: %s!" % String(vs["name"]).to_upper()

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
				lines.append("#%d  %s (%s) — %d%% climbed" % [idx + 1, pname, car_name, int(round(float(p.get("progress", 0.0)) * 100.0))])
		mp_txt = "\n".join(lines)

	hud.show_victory(_saved_stars, elapsed_sec, _saved_final_score, run_coins_collected, _saved_reward_coins, level_index < 4, _saved_unlock_note, mp_txt)
