extends Node

signal coins_changed(new_amount: int)
signal settings_changed()
signal vehicle_unlocked(vehicle_id: String)
signal progression_updated()

const SAVE_PATH := "user://mountain_climb_save_v3.json"
const INFINITE_CASH := 999999999

var player_name: String = "Sakib"
var coins: int = INFINITE_CASH
var infinite_money: bool = true
var selected_vehicle_id: String = "sakib"
var is_test_drive: bool = false

# Play Mode:
# - "campaign": Levels 1..100 progressive 3-star campaign
# - "freerace": 10 signature open biome maps
var play_mode: String = "campaign"
var selected_campaign_level: int = 1      # 1..100
var unlocked_campaign_level: int = 100    # All 100 levels accessible + star progression tracked!
var selected_level_index: int = 0         # Unified active stage index: 0..9 (Free Maps) or 100..199 (Campaign 1..100)
var selected_weather_override: String = "default" # "default", "clear", "rain", "storm", "snow", "sunset"

# Pre-unlocked signature God-Tier & starter cars (and with Infinite Money, ALL 12 dealership cars unlock/upgrade in 1 tap!)
var unlocked_vehicles: Array[String] = [
	"nasrullah", "mahir", "sakib",
	"lamborghini", "mclaren", "rolls_royce", "porsche", "bmw",
	"bugatti", "g63", "jeep", "pickup"
]

# Per-vehicle upgrade levels (0..4) for engine, suspension, tires, nitro
var vehicle_upgrades: Dictionary = {}

# Records keyed by stage key ("camp_1".."camp_100" and "map_0".."map_9")
var level_records: Dictionary = {}

# High-FPS Android mobile graphics & control settings with Smart Auto-60FPS Adaptive Scaler!
var settings: Dictionary = {
	"graphics_quality": "auto",   # "turbo" (0.55x Max FPS), "auto" (Smart 60 FPS Adaptive), "medium" (0.72x), "high" (0.90x Ultra)
	"auto_fps_boost": true,
	"target_fps": 120,
	"shadows_enabled": false,     # Off by default on mobile (uses ultra-fast 3D car contact shadows!) — toggleable in Settings
	"show_fps": true,
	"camera_distance_preset": 1,
	"camera_zoom_offset": 0.0,
	"steering_sensitivity": 0.95,
	"master_volume": 0.84,
	"mute_audio": false,
}

var boot_direct_to_play: bool = false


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
	var fps: int = int(settings.get("target_fps", 120))
	Engine.max_fps = 0 if fps >= 120 else clampi(fps, 60, 120)
	Engine.physics_ticks_per_second = 60

	var vp := get_viewport()
	if vp != null:
		var q := String(settings.get("graphics_quality", "auto"))
		match q:
			"turbo", "low":
				vp.scaling_3d_scale = 0.56
				vp.msaa_3d = Viewport.MSAA_DISABLED
			"medium":
				vp.scaling_3d_scale = 0.72
				vp.msaa_3d = Viewport.MSAA_DISABLED
			"high":
				vp.scaling_3d_scale = 0.90
				vp.msaa_3d = Viewport.MSAA_2X
			_: # "auto" starts crisp & fast at 0.68x and adapts dynamically to lock 45-60+ FPS on ANY phone!
				vp.scaling_3d_scale = 0.68
				vp.msaa_3d = Viewport.MSAA_DISABLED

	settings_changed.emit()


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


# Stage index encoding so Campaign (1..100) and 10 Free-Play Maps (0..9) work seamlessly across Solo & Online Multiplayer:
# - stage_id 0..9   => Free-Play Biome Map 0..9
# - stage_id 100..199 => Campaign Level 1..100 (stage_id = 99 + campaign_level)
func select_campaign_stage(campaign_lvl_1_to_100: int) -> void:
	play_mode = "campaign"
	selected_campaign_level = clampi(campaign_lvl_1_to_100, 1, 100)
	selected_level_index = 99 + selected_campaign_level


func select_biome_map(map_idx_0_to_9: int) -> void:
	play_mode = "freerace"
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
	if key == "graphics_quality":
		match String(value):
			"turbo", "low":
				settings["shadows_enabled"] = false
				settings["auto_fps_boost"] = false
			"auto":
				settings["shadows_enabled"] = false
				settings["auto_fps_boost"] = true
			"medium":
				settings["shadows_enabled"] = false
				settings["auto_fps_boost"] = false
			"high":
				settings["shadows_enabled"] = true
				settings["auto_fps_boost"] = false
	apply_runtime_settings()
	save_game()


func save_game() -> void:
	var payload := {
		"version": 3,
		"player_name": player_name,
		"coins": INFINITE_CASH if infinite_money else coins,
		"infinite_money": infinite_money,
		"selected_vehicle_id": selected_vehicle_id,
		"unlocked_vehicles": unlocked_vehicles,
		"play_mode": play_mode,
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
	infinite_money = bool(data.get("infinite_money", true))
	coins = INFINITE_CASH if infinite_money else maxi(0, int(data.get("coins", INFINITE_CASH)))
	var uv: Variant = data.get("unlocked_vehicles", unlocked_vehicles)
	if typeof(uv) == TYPE_ARRAY:
		unlocked_vehicles.clear()
		for item in uv:
			unlocked_vehicles.append(String(item))
	selected_vehicle_id = String(data.get("selected_vehicle_id", "sakib"))
	play_mode = String(data.get("play_mode", "campaign"))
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
	_ensure_core_unlocks()
