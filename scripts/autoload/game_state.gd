extends Node

signal coins_changed(new_amount: int)
signal settings_changed()
signal vehicle_unlocked(vehicle_id: String)
signal progression_updated()

const SAVE_PATH := "user://mountain_climb_save_v2.json"

var player_name: String = "Sakib"
var coins: int = 500
var selected_vehicle_id: String = "sakib"
var is_test_drive: bool = false

# God-Tier signature trio (Nasrullah, Mahir, Sakib) + Trailblazer Jeep unlocked immediately!
var unlocked_vehicles: Array[String] = ["nasrullah", "mahir", "sakib", "jeep"]
var selected_level_index: int = 0
var unlocked_level_index: int = 4 # All 5 scenarios accessible immediately for solo & multiplayer racing!
var selected_weather_override: String = "default" # "default", "clear", "rain", "storm", "snow", "sunset"

# Per-vehicle upgrade levels (0..3) for engine, suspension, tires
var vehicle_upgrades: Dictionary = {
	"nasrullah": {"engine": 0, "suspension": 0, "tires": 0},
	"mahir": {"engine": 0, "suspension": 0, "tires": 0},
	"sakib": {"engine": 0, "suspension": 0, "tires": 0},
	"jeep": {"engine": 0, "suspension": 0, "tires": 0},
	"suv": {"engine": 0, "suspension": 0, "tires": 0},
	"pickup": {"engine": 0, "suspension": 0, "tires": 0},
}

var level_records: Dictionary = {}

# High-FPS Android mobile graphics & control settings (defaults tuned for 55-60+ FPS stability!)
var settings: Dictionary = {
	"graphics_quality": "medium", # "low" (Max FPS 0.65x), "medium" (60 FPS Balanced 0.76x), "high" (Ultra 0.92x)
	"target_fps": 120,            # 60 or 120 (allows 60Hz, 90Hz, 120Hz phones to run at full smooth refresh!)
	"shadows_enabled": true,
	"show_fps": true,
	"camera_distance_preset": 1,
	"camera_zoom_offset": 0.0,
	"steering_sensitivity": 0.95,
	"master_volume": 0.82,
	"mute_audio": false,
}

var boot_direct_to_play: bool = false


func _ready() -> void:
	load_game()
	_ensure_god_tier_unlocked()
	apply_runtime_settings()


func _ensure_god_tier_unlocked() -> void:
	for gid in ["nasrullah", "mahir", "sakib", "jeep"]:
		if not unlocked_vehicles.has(gid):
			unlocked_vehicles.append(gid)


func apply_runtime_settings() -> void:
	var fps: int = int(settings.get("target_fps", 120))
	Engine.max_fps = 0 if fps >= 120 else clampi(fps, 60, 120)
	Engine.physics_ticks_per_second = 60

	var vp := get_viewport()
	if vp != null:
		var q := String(settings.get("graphics_quality", "medium"))
		match q:
			"low":
				vp.scaling_3d_scale = 0.65
				vp.msaa_3d = Viewport.MSAA_DISABLED
			"high":
				vp.scaling_3d_scale = 0.92
				vp.msaa_3d = Viewport.MSAA_2X
			_:
				vp.scaling_3d_scale = 0.76
				vp.msaa_3d = Viewport.MSAA_DISABLED

	settings_changed.emit()


func set_player_name(new_name: String) -> void:
	var clean := new_name.strip_edges().substr(0, 16)
	if clean.is_empty():
		clean = "Racer"
	player_name = clean
	save_game()


func add_coins(amount: int) -> void:
	if amount <= 0:
		return
	coins += amount
	coins_changed.emit(coins)
	save_game()


func spend_coins(amount: int) -> bool:
	if amount < 0 or coins < amount:
		return false
	coins -= amount
	coins_changed.emit(coins)
	save_game()
	return true


func is_vehicle_unlocked(vehicle_id: String) -> bool:
	return unlocked_vehicles.has(vehicle_id)


func unlock_vehicle(vehicle_id: String, cost: int) -> bool:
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


func get_upgrade_level(vehicle_id: String, category: String) -> int:
	if not vehicle_upgrades.has(vehicle_id):
		vehicle_upgrades[vehicle_id] = {"engine": 0, "suspension": 0, "tires": 0}
	return int(vehicle_upgrades[vehicle_id].get(category, 0))


func get_upgrade_cost(current_tier: int) -> int:
	var costs := [150, 280, 420]
	if current_tier < 0 or current_tier >= costs.size():
		return -1
	return costs[current_tier]


func purchase_upgrade(vehicle_id: String, category: String) -> bool:
	var tier := get_upgrade_level(vehicle_id, category)
	if tier >= 3:
		return false
	var cost := get_upgrade_cost(tier)
	if cost < 0 or not spend_coins(cost):
		return false
	vehicle_upgrades[vehicle_id][category] = tier + 1
	progression_updated.emit()
	save_game()
	return true


func record_level_completion(level_index: int, score: int, elapsed_sec: float, stars: int, bonus_coins: int) -> Dictionary:
	var key := "level_%d" % level_index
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
	if level_index >= unlocked_level_index and level_index < 4:
		unlocked_level_index = level_index + 1
		newly_unlocked_level = true

	var unlocked_reward_vehicle := ""
	if level_index == 1 and first_clear and not is_vehicle_unlocked("suv"):
		force_unlock_vehicle("suv")
		unlocked_reward_vehicle = "suv"
	elif level_index == 2 and first_clear and not is_vehicle_unlocked("pickup"):
		force_unlock_vehicle("pickup")
		unlocked_reward_vehicle = "pickup"

	if bonus_coins > 0:
		coins += bonus_coins
		coins_changed.emit(coins)

	if is_test_drive:
		is_test_drive = false
		if not is_vehicle_unlocked(selected_vehicle_id):
			selected_vehicle_id = "sakib"

	progression_updated.emit()
	save_game()
	return {
		"first_clear": first_clear,
		"newly_unlocked_level": newly_unlocked_level,
		"unlocked_reward_vehicle": unlocked_reward_vehicle,
		"best_score": prev["best_score"],
		"stars": prev["stars"],
	}


func get_level_record(level_index: int) -> Dictionary:
	var key := "level_%d" % level_index
	return level_records.get(key, {
		"completed": false,
		"best_score": 0,
		"best_time": 0.0,
		"stars": 0,
	})


func update_setting(key: String, value: Variant) -> void:
	settings[key] = value
	if key == "graphics_quality":
		match String(value):
			"low":
				settings["shadows_enabled"] = false
			"medium":
				settings["shadows_enabled"] = true
			"high":
				settings["shadows_enabled"] = true
	apply_runtime_settings()
	save_game()


func save_game() -> void:
	var payload := {
		"version": 2,
		"player_name": player_name,
		"coins": coins,
		"selected_vehicle_id": selected_vehicle_id if is_vehicle_unlocked(selected_vehicle_id) else "sakib",
		"unlocked_vehicles": unlocked_vehicles,
		"selected_level_index": selected_level_index,
		"unlocked_level_index": unlocked_level_index,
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
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		return
	var raw := file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(raw)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var data: Dictionary = parsed
	player_name = String(data.get("player_name", player_name))
	coins = maxi(0, int(data.get("coins", coins)))
	var uv: Variant = data.get("unlocked_vehicles", unlocked_vehicles)
	if typeof(uv) == TYPE_ARRAY:
		unlocked_vehicles.clear()
		for item in uv:
			unlocked_vehicles.append(String(item))
	_ensure_god_tier_unlocked()
	selected_vehicle_id = String(data.get("selected_vehicle_id", "sakib"))
	if not unlocked_vehicles.has(selected_vehicle_id):
		selected_vehicle_id = "sakib"
	unlocked_level_index = maxi(4, clampi(int(data.get("unlocked_level_index", 4)), 0, 4))
	selected_level_index = clampi(int(data.get("selected_level_index", 0)), 0, 4)
	selected_weather_override = String(data.get("selected_weather_override", "default"))
	if typeof(data.get("vehicle_upgrades")) == TYPE_DICTIONARY:
		for k in data["vehicle_upgrades"].keys():
			vehicle_upgrades[String(k)] = data["vehicle_upgrades"][k]
	if typeof(data.get("level_records")) == TYPE_DICTIONARY:
		level_records = data["level_records"]
	if typeof(data.get("settings")) == TYPE_DICTIONARY:
		for sk in data["settings"].keys():
			settings[String(sk)] = data["settings"][sk]
