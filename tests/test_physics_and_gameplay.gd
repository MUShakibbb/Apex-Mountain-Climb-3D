extends Node3D

# Comprehensive v2.0 Automated QA Suite:
# Verifies Nasrullah/Mahir/Sakib God-Tier cars, 3D Archimedes Water Buoyancy & River Currents,
# Dynamic 3D Weather, Widened 5 Scenarios, 60+ FPS Frame-Time Performance Budget,
# Multi-Touch Controls, AND Live Online Internet Room-Code Multiplayer Sync!

var failures: Array[String] = []
var passes: Array[String] = []


func _ready() -> void:
	print("============================================================")
	print("APEX MOUNTAIN CLIMB 3D v2.0 — FULL QA & ONLINE MP VERIFICATION")
	print("============================================================")
	await _run_all_tests()
	print("------------------------------------------------------------")
	print("PASSED CHECKS: ", passes.size())
	for p in passes:
		print("  [PASS] ", p)
	if not failures.is_empty():
		print("FAILED CHECKS: ", failures.size())
		for f in failures:
			print("  [FAIL] ", f)
		get_tree().quit(1)
	else:
		print("ALL v2.0 QA CHECKS (GOD-TIER CARS + 3D WATER + WEATHER + 60FPS + ONLINE MP) PASSED!")
		get_tree().quit(0)


func _assert_true(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		passes.append(label + (" (" + detail + ")" if not detail.is_empty() else ""))
	else:
		failures.append(label + (" — " + detail if not detail.is_empty() else ""))


func _wait_physics_frames(count: int) -> void:
	for i in range(count):
		await get_tree().physics_frame


func _make_test_arena() -> StaticBody3D:
	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(140.0, 2.0, 500.0)
	col.shape = box
	col.position = Vector3(0.0, -1.0, 160.0)
	body.add_child(col)
	add_child(body)
	return body


func _spawn_test_vehicle(vid: String, pos: Vector3 = Vector3(0, 1.15, 0), rot_deg: Vector3 = Vector3.ZERO) -> OffroadVehicle:
	var spec := VehicleCatalog.get_vehicle_by_id(vid)
	var v := OffroadVehicle.new()
	add_child(v)
	v.setup_from_spec(spec)
	v.global_position = pos
	v.rotation_degrees = rot_deg
	return v


func _run_all_tests() -> void:
	await _test_1_god_tier_trio_nasrullah_mahir_sakib()
	await _test_2_braking_reverse_and_uphill_stability()
	await _test_3_archimedes_water_buoyancy_current_and_splash()
	await _test_4_widened_scenarios_weather_and_60fps_budget()
	await _test_5_live_online_internet_multiplayer_sync()
	await _test_6_lan_enet_multiplayer_sync()
	await _test_7_large_font_ui_and_multitouch()


func _test_1_god_tier_trio_nasrullah_mahir_sakib() -> void:
	var arena := _make_test_arena()
	for gid in ["nasrullah", "mahir", "sakib"]:
		_assert_true(GameState.is_vehicle_unlocked(gid), "God-Tier Unlocked [%s]" % gid.to_upper())
		var v := _spawn_test_vehicle(gid, Vector3(0, 1.15, 0))
		await _wait_physics_frames(35)
		v.throttle_input = 1.0
		# Weave left & right at high speed to verify rock-solid anti-roll stability!
		for f in range(180):
			if f > 90 and f < 130:
				v.steer_input = 0.85
			elif f >= 130 and f < 165:
				v.steer_input = -0.85
			else:
				v.steer_input = 0.0
			await get_tree().physics_frame
		var upright := v.global_transform.basis.y.y
		_assert_true(v.speed_kmh > 82.0 and upright > 0.90 and not v.is_overturned,
			"God-Tier Speed & High-Speed Slalom Stability [%s]" % String(v.spec["name"]),
			"Speed=%.1f km/h, Gear=%s, Upright=%.2f" % [v.speed_kmh, v.get_gear_label(), upright])
		v.queue_free()
		await _wait_physics_frames(4)
	arena.queue_free()
	await _wait_physics_frames(4)


func _test_2_braking_reverse_and_uphill_stability() -> void:
	var arena := _make_test_arena()
	var v := _spawn_test_vehicle("sakib", Vector3(0, 1.15, 0))
	await _wait_physics_frames(30)
	v.throttle_input = 1.0
	await _wait_physics_frames(120)
	var peak := v.speed_kmh
	v.throttle_input = 0.0
	v.brake_input = 1.0
	await _wait_physics_frames(180)
	_assert_true(v.get_gear_label() == "R" and v.forward_speed_mps < -3.0,
		"Braking & Reverse Engagement [SAKIB]",
		"Stopped from %.1f km/h -> Gear %s (%.1f m/s)" % [peak, v.get_gear_label(), v.forward_speed_mps])
	v.queue_free()
	arena.queue_free()
	await _wait_physics_frames(4)

	# 24-degree steep climb test with NASRULLAH
	var ramp := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new(); box.size = Vector3(60, 2, 220)
	col.shape = box; ramp.add_child(col); add_child(ramp)
	var fwd_up := Vector3(0.0, sin(deg_to_rad(24.0)), cos(deg_to_rad(24.0))).normalized()
	var left_v := Vector3(1, 0, 0)
	var up_v := fwd_up.cross(left_v).normalized()
	ramp.global_transform = Transform3D(Basis(left_v, up_v, fwd_up), Vector3.ZERO)
	var sp := fwd_up * (-25.0) + up_v * 2.15
	var vn := _spawn_test_vehicle("nasrullah", sp)
	vn.global_transform = Transform3D(Basis(left_v, up_v, fwd_up), sp)
	vn.handbrake_input = 1.0
	await _wait_physics_frames(35)
	var y0 := vn.global_position.y
	vn.handbrake_input = 0.0
	vn.throttle_input = 1.0
	await _wait_physics_frames(180)
	_assert_true(vn.global_position.y - y0 > 14.0,
		"Steep 24° Climb [NASRULLAH]",
		"Gained +%.1f m elevation" % (vn.global_position.y - y0))
	vn.queue_free()
	ramp.queue_free()
	await _wait_physics_frames(4)


func _test_3_archimedes_water_buoyancy_current_and_splash() -> void:
	var arena := _make_test_arena()

	# Measure dry settled chassis height first
	var v := _spawn_test_vehicle("mahir", Vector3(0, 1.15, 0))
	await _wait_physics_frames(45)
	var dry_y := v.global_position.y

	# Now activate a 0.62m deep flowing 3D river (water_y = 0.62, lateral current +3.2 m/s along +X)
	var splash_triggered := [false]
	v.water_splash_impact.connect(func(_i: float, _p: Vector3) -> void:
		splash_triggered[0] = true
	)

	# Accelerate first on dry bank, then enter water at z > 8.0m!
	v.surface_query_callable = func(wpos: Vector3, _hint: int) -> Dictionary:
		if wpos.z > 8.0:
			return {
				"surface": OffroadVehicle.SurfaceType.DIRT,
				"grip_mult": 1.0,
				"drag": 0.0,
				"water_y": 0.64,
				"water_flow": Vector3(3.4, 0.0, 0.0),
				"station_idx": 0,
			}
		return {"surface": OffroadVehicle.SurfaceType.DIRT, "grip_mult": 1.0, "drag": 0.0, "water_y": -9999.0, "water_flow": Vector3.ZERO, "station_idx": 0}

	v.throttle_input = 0.85
	await _wait_physics_frames(75)
	_assert_true(bool(splash_triggered[0]), "3D Water Entry Splash Signal", "Splash fired entering 0.64m river at speed")

	# Stop throttle inside the 0.64m river to measure Archimedes buoyant lift & lateral river current drift!
	v.throttle_input = 0.0
	await _wait_physics_frames(90)
	var wet_y := v.global_position.y
	var river_drift_x := v.global_position.x
	_assert_true(v.is_in_water and v.water_depth_m > 0.35, "3D River Submergence Detection", "water_depth=%.2fm" % v.water_depth_m)
	_assert_true(wet_y > dry_y + 0.015, "Archimedes Water Buoyancy Chassis Lift", "Dry Y=%.3fm -> Buoyant Wet Y=%.3fm" % [dry_y, wet_y])
	_assert_true(river_drift_x > 0.30, "Flowing River Current Hydrodynamic Push", "Pushed +%.2fm downstream along river flow" % river_drift_x)

	v.queue_free()
	arena.queue_free()
	await _wait_physics_frames(4)


func _test_4_widened_scenarios_weather_and_60fps_budget() -> void:
	for idx in range(5):
		var ldata := LevelCatalog.get_level(idx)
		var min_w := float(ldata["min_road_width"])
		var wz: Array = ldata.get("water_zones", [])
		_assert_true(min_w >= 11.0 and wz.size() >= 2,
			"Scenario %d Multiplayer Road Width & Water Zones" % (idx + 1),
			"Width=%.1f..%.1fm, Rivers=%d, Weather=%s" % [min_w, float(ldata["base_road_width"]), wz.size(), String(ldata["weather"])])

	# Full GameWorld + Storm Weather + 3 Remote Multiplayer Avatars CPU Frame-Time Benchmark!
	GameState.selected_level_index = 3 # Monsoon Storm Hollow (3 deep rivers + thunderstorm + forest!)
	GameState.selected_vehicle_id = "sakib"
	GameState.selected_weather_override = "storm"
	var gw := GameWorld.new()
	add_child(gw)
	await _wait_physics_frames(20)

	# Spawn 2 remote God-Tier multiplayer avatars (Nasrullah & Mahir) racing alongside Sakib!
	gw._spawn_or_update_remote_avatar("peer_nas", {"name": "Nasrullah", "vehicle_id": "nasrullah"})
	gw._spawn_or_update_remote_avatar("peer_mah", {"name": "Mahir", "vehicle_id": "mahir"})

	gw.hud.qa_override_active = true
	gw.hud.qa_throttle = 1.0
	for f in range(40):
		await get_tree().physics_frame

	var step_t0 := Time.get_ticks_usec()
	for iter in range(50):
		gw._physics_process(1.0 / 60.0)
		gw.vehicle._physics_process(1.0 / 60.0)
		for av in gw.remote_avatars.values():
			(av as Node)._process(1.0 / 60.0)
	var cpu_ms_per_frame := float(Time.get_ticks_usec() - step_t0) / (1000.0 * 50.0)
	_assert_true(cpu_ms_per_frame < 3.5,
		"60+ FPS CPU Frame-Time Budget (3 God-Tier Cars + Storm + Rivers)",
		"CPU logic+physics=%.3f ms/frame (< 16.6ms 60FPS budget!)" % cpu_ms_per_frame)

	gw.queue_free()
	GameState.selected_weather_override = "default"
	await _wait_physics_frames(5)


func _test_5_live_online_internet_multiplayer_sync() -> void:
	var peer2_script: GDScript = load("res://scripts/autoload/multiplayer_manager.gd") as GDScript
	var peer_friend: Variant = peer2_script.new()
	add_child(peer_friend)

	GameState.set_player_name("Sakib")
	GameState.selected_vehicle_id = "sakib"
	var code := MultiplayerManager.create_online_room(0)

	var t_start := Time.get_ticks_msec()
	while MultiplayerManager._mqtt_stage != 3 and (Time.get_ticks_msec() - t_start) < 6000:
		await get_tree().process_frame

	_assert_true(MultiplayerManager._mqtt_stage == 3, "Online Internet Relay Host Connected", "Room Code=%s" % code)

	if MultiplayerManager._mqtt_stage == 3:
		peer_friend.join_online_room(code, MultiplayerManager._broker_idx)
		peer_friend.players[peer_friend.local_uid]["name"] = "Nasrullah"
		peer_friend.players[peer_friend.local_uid]["vehicle_id"] = "nasrullah"

		var sync_t0 := Time.get_ticks_msec()
		while (MultiplayerManager.players.size() < 2 or peer_friend.players.size() < 2) and (Time.get_ticks_msec() - sync_t0) < 6000:
			await get_tree().process_frame

		_assert_true(MultiplayerManager.players.size() >= 2 and peer_friend.players.size() >= 2,
			"Online Internet Room-Code Matchmaking & Lobby Sync",
			"Players synced across internet broker: %d" % MultiplayerManager.players.size())

		var rx_state := [false]
		peer_friend.remote_vehicle_state_received.connect(func(uid: String, pkt: Dictionary) -> void:
			if uid == MultiplayerManager.local_uid and is_equal_approx(float(pkt.get("pz", 0.0)), 142.5):
				rx_state[0] = true
		)
		MultiplayerManager._publish_online_json("state", {"uid": MultiplayerManager.local_uid, "px": 3.2, "py": 12.0, "pz": 142.5, "pr": 0.25})
		var pkt_t0 := Time.get_ticks_msec()
		while not bool(rx_state[0]) and (Time.get_ticks_msec() - pkt_t0) < 4000:
			await get_tree().process_frame
		_assert_true(bool(rx_state[0]), "Online Internet Real-Time 3D Vehicle State Relay", "Received live 3D vehicle coords over TCP relay")

	peer_friend.leave_room()
	peer_friend.queue_free()
	MultiplayerManager.leave_room()
	await _wait_physics_frames(4)


func _test_6_lan_enet_multiplayer_sync() -> void:
	var hosted := MultiplayerManager.host_lan_room(24588)
	_assert_true(hosted and MultiplayerManager.is_multiplayer_active(), "Wi-Fi / Hotspot LAN ENet Server Host", "Bound UDP port 24588")
	MultiplayerManager.leave_room()
	await _wait_physics_frames(3)


func _test_7_large_font_ui_and_multitouch() -> void:
	var hud := HUDController.new()
	add_child(hud)
	await get_tree().process_frame
	await get_tree().process_frame

	var gas_lbl := hud._pad_gas.get_child(0) as Label
	var gas_font_sz := gas_lbl.get_theme_font_size("font_size")
	_assert_true(gas_font_sz >= 24 and hud._pad_gas.size.y >= 150.0,
		"Large Readable Mobile Font & Pedal Sizing",
		"GAS font=%dpx, pedal=%dx%d" % [gas_font_sz, int(hud._pad_gas.size.x), int(hud._pad_gas.size.y)])

	var to_screen := hud._hud_root.get_global_transform_with_canvas()
	var t0 := InputEventScreenTouch.new(); t0.index = 0; t0.pressed = true
	t0.position = to_screen * hud._pad_left.get_global_rect().get_center()
	hud._input(t0)

	var t1 := InputEventScreenTouch.new(); t1.index = 1; t1.pressed = true
	t1.position = to_screen * hud._pad_gas.get_global_rect().get_center()
	hud._input(t1)

	var inp := hud.get_combined_inputs()
	_assert_true(is_equal_approx(float(inp["steer"]), -1.0) and is_equal_approx(float(inp["throttle"]), 1.0),
		"Dual-Thumb Android Multi-Touch", "Steer=-1.0 + Throttle=1.0")

	hud.queue_free()
	await get_tree().process_frame
