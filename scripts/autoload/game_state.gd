extends Node

signal coins_changed(new_amount: int)
signal settings_changed()
signal vehicle_unlocked(vehicle_id: String)
signal progression_updated()

const SAVE_PATH := "user://mountain_climb_save_v4.json"
const LEGACY_SAVE_PATH := "user://mountain_climb_save_v3.json"
const INFINITE_CASH := 999999999

var player_name: String = "Sakib"
var coins: int = INFINITE_CASH
var infinite_money: bool = true
var selected_vehicle_id: String = "sakib"
var is_test_drive: bool = false
var free_roam_mode: bool = false

# Play Mode: "campaign" (Levels 1..100), "freerace" (10 Signature World Maps), or "freeroam"
var play_mode: String = "campaign"
var selected_campaign_level: int = 1
var unlocked_campaign_level: int = 100
var selected_level_index: int = 0
var selected_weather_override: String = "default"

var unlocked_vehicles: Array[String] = [
	"nasrullah", "mahir", "sakib",
	"lamborghini", "mclaren", "rolls_royce", "porsche", "bmw",
	"bugatti", "g63", "jeep", "pickup"
]

var vehicle_upgrades: Dictionary = {}
var level_records: Dictionary = {}

# v4.0 Complete 11-Option Genuine Engine-Backed Settings Dictionary:
# 1. graphics_quality: "low" | "medium" | "high" | "ultra" | "auto"
# 2. resolution_scale: 0.55 .. 1.00 (Viewport.scaling_3d_scale)
# 3. shadow_quality: 0 (Off) | 1 (Low 512) | 2 (Med 1024) | 3 (High 2048)
# 4. texture_quality: 0 (Low) | 1 (Medium) | 2 (High) | 3 (Ultra)
# 5. anti_aliasing: 0 (Off) | 1 (FXAA) | 2 (2x MSAA) | 3 (4x MSAA)
# 6. motion_blur: bool (Radial velocity speed & nitro motion blur shader)
# 7. target_fps: 30 | 60 | 90 | 120 (Engine.max_fps)
# 8. sound_volume: 0.0 .. 1.0 (AudioServer "SFX" bus)
# 9. music_volume: 0.0 .. 1.0 (AudioServer "Music" bus)
# 10. camera_distance_preset: 0 (Chase) | 1 (Close) | 2 (Hood) | 3 (Cockpit) | 4 (Cinematic)
# 11. steering_sensitivity: 0.60 .. 1.40
var settings: Dictionary = {
	"graphics_quality": "high",
	"resolution_scale": 0.90,
	"shadow_quality": 3,
	"shadows_enabled": true,
	"texture_quality": 3,
	"anti_aliasing": 1,
	"motion_blur": true,
	"target_fps": 60,
	"sound_volume": 0.86,
	"music_volume": 0.74,
	"master_volume": 0.86,
	"mute_audio": false,
	"camera_distance_preset": 0,
	"camera_zoom_offset": 0.0,
	"steering_sensitivity": 0.95,
	"auto_fps_boost": true,
	"show_fps": true,
}

var boot_direct_to_play: bool = false
var _applying_settings: bool = false


func _ready() -> void:
	load_game()
	_ensure_core_unlocks()
	apply_runtime_settings()


func _ensure_core_unlocks() -> void:
	if infinite_money:
		coins = INFINITE_CASH
	for gid in ["nasrullah", "mahir", "sakib", "lamborghini", "mclaren", "rolls_royce", "porsche", "bmw", "bugatti", "g63", "jeep", "pickup"]:
		if not unlocked_vehicles.has(gid):
			unlocked_vehicles.append(gid)
		if not vehicle_upgrades.has(gid):
			vehicle_upgrades[gid] = {"engine": 2, "suspension": 2, "tires": 2, "nitro": 2}


func get_coins_display_text() -> String:
	if infinite_money or coins >= 90000000:
		return "CASH: INFINITE (∞)"
	return "$ %d" % coins


func apply_runtime_settings() -> void:
	if _applying_settings:
		return
	_applying_settings = true
	var fps: int = int(settings.get("target_fps", 60))
	Engine.max_fps = 0 if fps >= 120 else clampi(fps, 30, 120)
	Engine.physics_ticks_per_second = 60

	var shadow_q: int = clampi(int(settings.get("shadow_quality", 2)), 0, 3)
	settings["shadows_enabled"] = (shadow_q > 0)
	var atlas_sizes: Array[int] = [512, 512, 1024, 2048]
	RenderingServer.directional_shadow_atlas_set_size(atlas_sizes[shadow_q], true)

	var vp := get_viewport()
	if vp != null:
		var res_scale: float = clampf(float(settings.get("resolution_scale", 0.82)), 0.50, 1.00)
		vp.scaling_3d_scale = res_scale

		var aa_mode: int = clampi(int(settings.get("anti_aliasing", 1)), 0, 3)
		match aa_mode:
			0:
				vp.msaa_3d = Viewport.MSAA_DISABLED
				vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
			1:
				vp.msaa_3d = Viewport.MSAA_DISABLED
				vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
			2:
				vp.msaa_3d = Viewport.MSAA_2X
				vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
			3:
				vp.msaa_3d = Viewport.MSAA_4X
				vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA

		vp.use_occlusion_culling = not (String(settings.get("graphics_quality", "high")) in ["low", "turbo"])

	settings_changed.emit()
	_applying_settings = false


func set_player_name(new_name: String) -> void:
	var clean := new_name.strip_edges().substr(0, 16)
	if clean.is_empty():
		clean = "Racer"
	player_name = clean
	save_game()


func add_coins(amount: int) -> void:
	if infinite_money:
		coins = INFINITE_CASH
		coins_changed.emit(coins)
		return
	if amount <= 0:
		return
	coins += amount
	coins_changed.emit(coins)
	save_game()


func spend_coins(amount: int) -> bool:
	if infinite_money:
		coins = INFINITE_CASH
		coins_changed.emit(coins)
		return true
	if amount < 0 or coins < amount:
		return false
	coins -= amount
	coins_changed.emit(coins)
	save_game()
	return true


func is_vehicle_unlocked(vehicle_id: String) -> bool:
	return unlocked_vehicles.has(vehicle_id)


func unlock_vehicle(vehicle_id: String, cost: int = 0) -> bool:
	if is_vehicle_unlocked(vehicle_id):
		return true
	if not spend_coins(cost):
		return false
	unlocked_vehicles.append(vehicle_id)
	vehicle_unlocked.emit(vehicle_id)
	progression_updated.emit()
	save_game()
	return true


func force_unlock_vehicle(vehicle_id: String) -> void:
	if not unlocked_vehicles.has(vehicle_id):
		unlocked_vehicles.append(vehicle_id)
		vehicle_unlocked.emit(vehicle_id)
		progression_updated.emit()
		save_game()


func max_upgrade_vehicle(vehicle_id: String) -> void:
	vehicle_upgrades[vehicle_id] = {"engine": 4, "suspension": 4, "tires": 4, "nitro": 4}
	if not unlocked_vehicles.has(vehicle_id):
		unlocked_vehicles.append(vehicle_id)
	progression_updated.emit()
	save_game()


func max_upgrade_all_vehicles() -> void:
	for vid in ["nasrullah", "mahir", "sakib", "lamborghini", "mclaren", "rolls_royce", "porsche", "bmw", "bugatti", "g63", "jeep", "pickup"]:
		if not unlocked_vehicles.has(vid):
			unlocked_vehicles.append(vid)
		vehicle_upgrades[vid] = {"engine": 4, "suspension": 4, "tires": 4, "nitro": 4}
	progression_updated.emit()
	save_game()


func get_upgrade_level(vehicle_id: String, category: String) -> int:
	if not vehicle_upgrades.has(vehicle_id):
		vehicle_upgrades[vehicle_id] = {"engine": 2, "suspension": 2, "tires": 2, "nitro": 2}
	return clampi(int(vehicle_upgrades[vehicle_id].get(category, 0)), 0, 4)


func get_upgrade_cost(current_tier: int) -> int:
	var costs := [2500, 5000, 10000, 25000]
	if current_tier < 0 or current_tier >= costs.size():
		return -1
	return costs[current_tier]


func purchase_upgrade(vehicle_id: String, category: String) -> bool:
	var tier := get_upgrade_level(vehicle_id, category)
	if tier >= 4:
		return false
	var cost := get_upgrade_cost(tier)
	if cost < 0 or not spend_coins(cost):
		return false
	if not vehicle_upgrades.has(vehicle_id):
		vehicle_upgrades[vehicle_id] = {"engine": 0, "suspension": 0, "tires": 0, "nitro": 0}
	vehicle_upgrades[vehicle_id][category] = tier + 1
	progression_updated.emit()
	save_game()
	return true


func select_campaign_stage(campaign_lvl_1_to_100: int) -> void:
	play_mode = "campaign"
	free_roam_mode = false
	selected_campaign_level = clampi(campaign_lvl_1_to_100, 1, 100)
	selected_level_index = 99 + selected_campaign_level


func select_biome_map(map_idx_0_to_9: int, explore_free_roam: bool = false) -> void:
	play_mode = "freeroam" if explore_free_roam else "freerace"
	free_roam_mode = explore_free_roam
	selected_level_index = clampi(map_idx_0_to_9, 0, 9)


func _make_stage_key(stage_id: int) -> String:
	if stage_id >= 100:
		return "camp_%d" % (stage_id - 99)
	return "map_%d" % stage_id


func record_level_completion(stage_id: int, score: int, elapsed_sec: float, stars: int, bonus_coins: int) -> Dictionary:
	var key := _make_stage_key(stage_id)
	var prev: Dictionary = level_records.get(key, {
		"completed": false,
		"best_score": 0,
		"best_time": 99999.0,
		"stars": 0,
	})
	var first_clear := not bool(prev.get("completed", false))
	prev["completed"] = true
	prev["best_score"] = maxi(int(prev.get("best_score", 0)), score)
	prev["best_time"] = minf(float(prev.get("best_time", 99999.0)), elapsed_sec)
	prev["stars"] = maxi(int(prev.get("stars", 0)), clampi(stars, 1, 3))
	level_records[key] = prev

	var newly_unlocked_level := false
	if stage_id >= 100:
		var camp_num := stage_id - 99
		if camp_num >= unlocked_campaign_level and camp_num < 100:
			unlocked_campaign_level = camp_num + 1
			newly_unlocked_level = true

	add_coins(bonus_coins)
	if is_test_drive:
		is_test_drive = false

	progression_updated.emit()
	save_game()
	return {
		"first_clear": first_clear,
		"newly_unlocked_level": newly_unlocked_level,
		"unlocked_reward_vehicle": "",
		"best_score": prev["best_score"],
		"stars": prev["stars"],
	}


func get_level_record(stage_id: int) -> Dictionary:
	var key := _make_stage_key(stage_id)
	return level_records.get(key, {
		"completed": false,
		"best_score": 0,
		"best_time": 0.0,
		"stars": 0,
	})


func get_campaign_record(campaign_lvl_1_to_100: int) -> Dictionary:
	return get_level_record(99 + clampi(campaign_lvl_1_to_100, 1, 100))


func get_total_campaign_stars() -> int:
	var total := 0
	for lvl in range(1, 101):
		var rec := get_campaign_record(lvl)
		total += int(rec.get("stars", 0))
	return total


func get_completed_campaign_count() -> int:
	var cnt := 0
	for lvl in range(1, 101):
		if bool(get_campaign_record(lvl).get("completed", false)):
			cnt += 1
	return cnt


func update_setting(key: String, value: Variant) -> void:
	settings[key] = value
	if key == "master_volume":
		settings["sound_volume"] = clampf(float(value), 0.0, 1.0)
	elif key == "sound_volume":
		settings["master_volume"] = clampf(float(value), 0.0, 1.0)
	elif key == "shadows_enabled":
		settings["shadow_quality"] = 2 if bool(value) else 0
	elif key == "graphics_quality":
		match String(value):
			"turbo", "low":
				settings["resolution_scale"] = 0.58
				settings["shadow_quality"] = 0
				settings["texture_quality"] = 0
				settings["anti_aliasing"] = 0
				settings["motion_blur"] = false
				settings["auto_fps_boost"] = false
			"medium":
				settings["resolution_scale"] = 0.74
				settings["shadow_quality"] = 1
				settings["texture_quality"] = 1
				settings["anti_aliasing"] = 1
				settings["motion_blur"] = false
				settings["auto_fps_boost"] = false
			"high":
				settings["resolution_scale"] = 0.90
				settings["shadow_quality"] = 3
				settings["texture_quality"] = 3
				settings["anti_aliasing"] = 1
				settings["motion_blur"] = true
				settings["auto_fps_boost"] = false
			"ultra":
				settings["resolution_scale"] = 1.00
				settings["shadow_quality"] = 3
				settings["texture_quality"] = 3
				settings["anti_aliasing"] = 2
				settings["motion_blur"] = true
				settings["auto_fps_boost"] = false
			_: # "auto"
				settings["resolution_scale"] = 0.82
				settings["shadow_quality"] = 2
				settings["texture_quality"] = 2
				settings["anti_aliasing"] = 1
				settings["motion_blur"] = true
				settings["auto_fps_boost"] = true

	apply_runtime_settings()
	save_game()


func save_game() -> void:
	var payload := {
		"version": 5,
		"player_name": player_name,
		"coins": INFINITE_CASH if infinite_money else coins,
		"infinite_money": infinite_money,
		"selected_vehicle_id": selected_vehicle_id,
		"unlocked_vehicles": unlocked_vehicles,
		"play_mode": play_mode,
		"free_roam_mode": free_roam_mode,
		"selected_campaign_level": selected_campaign_level,
		"unlocked_campaign_level": unlocked_campaign_level,
		"selected_level_index": selected_level_index,
		"selected_weather_override": selected_weather_override,
		"vehicle_upgrades": vehicle_upgrades,
		"level_records": level_records,
		"settings": settings,
	}
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(payload, "\t"))
		file.close()


func load_game() -> void:
	var path_to_read := SAVE_PATH if FileAccess.file_exists(SAVE_PATH) else (LEGACY_SAVE_PATH if FileAccess.file_exists(LEGACY_SAVE_PATH) else "")
	if path_to_read.is_empty():
		return
	var file := FileAccess.open(path_to_read, FileAccess.READ)
	if file == null:
		return
	var raw := file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(raw)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var data: Dictionary = parsed
	player_name = String(data.get("player_name", player_name))
	infinite_money = bool(data.get("infinite_money", true))
	coins = INFINITE_CASH if infinite_money else maxi(0, int(data.get("coins", INFINITE_CASH)))
	var uv: Variant = data.get("unlocked_vehicles", unlocked_vehicles)
	if typeof(uv) == TYPE_ARRAY:
		unlocked_vehicles.clear()
		for item in uv:
			unlocked_vehicles.append(String(item))
	selected_vehicle_id = String(data.get("selected_vehicle_id", "sakib"))
	play_mode = String(data.get("play_mode", "campaign"))
	free_roam_mode = bool(data.get("free_roam_mode", false))
	selected_campaign_level = clampi(int(data.get("selected_campaign_level", 1)), 1, 100)
	unlocked_campaign_level = 100
	selected_level_index = int(data.get("selected_level_index", 100))
	selected_weather_override = String(data.get("selected_weather_override", "default"))
	if typeof(data.get("vehicle_upgrades")) == TYPE_DICTIONARY:
		for k in data["vehicle_upgrades"].keys():
			vehicle_upgrades[String(k)] = data["vehicle_upgrades"][k]
	if typeof(data.get("level_records")) == TYPE_DICTIONARY:
		level_records = data["level_records"]
	if typeof(data.get("settings")) == TYPE_DICTIONARY:
		for sk in data["settings"].keys():
			settings[String(sk)] = data["settings"][sk]
	# One-time migration from v4 saves so returning players immediately see v5 crisp 2048 PBR & soft shadows!
	if int(data.get("version", 4)) < 5:
		if String(settings.get("graphics_quality", "high")) in ["high", "ultra", "auto"]:
			settings["resolution_scale"] = maxf(float(settings.get("resolution_scale", 0.90)), 0.90)
			settings["shadow_quality"] = maxi(int(settings.get("shadow_quality", 3)), 3)
			settings["texture_quality"] = maxi(int(settings.get("texture_quality", 3)), 3)
	_ensure_core_unlocks()
