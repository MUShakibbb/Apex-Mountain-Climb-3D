class_name LevelCatalog
extends RefCounted

# Five upgraded, widened, multiplayer-ready 3D mountain scenarios with real 3D river/lake
# water crossings, cascading waterfalls, mud banks, boulder lines, and live 3D weather presets.

static func get_all_levels() -> Array[Dictionary]:
	return [
		_level_1_emerald_river_valley(),
		_level_2_thunder_granite_gorge(),
		_level_3_sunset_waterfall_ridge(),
		_level_4_monsoon_storm_hollow(),
		_level_5_blizzard_summit_expedition(),
	]


static func get_level(index: int) -> Dictionary:
	var all := get_all_levels()
	var idx := clampi(index, 0, all.size() - 1)
	return all[idx].duplicate(true)


static func _level_1_emerald_river_valley() -> Dictionary:
	return {
		"index": 0,
		"id": "emerald_river",
		"name": "1. Emerald River Valley",
		"subtitle": "Clear Alpine Sun • Crystal River Crossings",
		"description": "Wide 4-lane alpine gravel highway winding through emerald pine valleys with two sparkling mountain river fords.",
		"difficulty": "Beginner",
		"difficulty_stars": 1,
		"weather": "clear",
		"surface_summary": "Wide Gravel Road • 2 Crystal River Crossings",
		"par_time_sec": 75.0,
		"completion_reward": 280,
		"seed": 111,
		"base_road_width": 16.4,
		"min_road_width": 13.6,
		"road_roughness": 0.08,
		"cliff_intensity": 0.28,
		"tree_density": 0.95,
		"coin_clusters": 12,
		"checkpoint_fractions": [0.26, 0.54, 0.80],
		"waypoints": [
			Vector3(0.0, 0.0, 0.0),
			Vector3(0.0, 0.4, 34.0),
			Vector3(16.0, 5.5, 92.0),
			Vector3(34.0, 2.8, 154.0),   # Dip into Crystal River Ford 1
			Vector3(20.0, 14.0, 218.0),
			Vector3(-16.0, 26.0, 282.0),
			Vector3(-32.0, 22.5, 346.0), # Dip into Alpine Stream 2
			Vector3(-12.0, 38.0, 412.0),
			Vector3(18.0, 54.0, 476.0),
			Vector3(24.0, 66.0, 538.0),
			Vector3(12.0, 72.0, 588.0),
		],
		# 3D Carved River / Lake Crossings: [start_t, end_t, max_depth_m, flow_speed_mps, flow_side (-1 or +1), waterfall (bool)]
		"water_zones": [
			{"start": 0.22, "end": 0.31, "depth": 0.48, "flow_speed": 1.6, "flow_side": 1.0, "waterfall": false},
			{"start": 0.54, "end": 0.63, "depth": 0.54, "flow_speed": 2.0, "flow_side": -1.0, "waterfall": true},
		],
		"mud_zones": [
			{"start": 0.63, "end": 0.68, "grip_mult": 0.72, "drag": 1.2},
		],
		"narrow_zones": [
			{"start": 0.72, "end": 0.84, "width_mult": 0.86, "camber_deg": 1.8, "cliff_side": 1},
		],
		"rock_zones": [
			{"start": 0.40, "end": 0.50, "count": 5, "scale": 0.65},
			{"start": 0.76, "end": 0.88, "count": 5, "scale": 0.68},
		],
		"environment": {
			"sky_top": Color(0.14, 0.44, 0.82),
			"sky_horizon": Color(0.66, 0.84, 0.96),
			"ground_horizon": Color(0.30, 0.38, 0.34),
			"sun_color": Color(1.0, 0.96, 0.88),
			"sun_energy": 1.30,
			"sun_pitch_deg": -46.0,
			"sun_yaw_deg": 35.0,
			"fog_color": Color(0.66, 0.80, 0.92),
			"fog_density": 0.0012,
			"snow_height": 125.0,
			"grass_tint": Color(0.20, 0.46, 0.18),
			"rock_tint": Color(0.44, 0.42, 0.39),
			"road_tint": Color(0.50, 0.40, 0.29),
			"water_shallow": Color(0.10, 0.62, 0.72),
			"water_deep": Color(0.04, 0.28, 0.48),
		}
	}


static func _level_2_thunder_granite_gorge() -> Dictionary:
	return {
		"index": 1,
		"id": "granite_gorge",
		"name": "2. Thunder Granite Gorge",
		"subtitle": "Mountain Rainshowers • Canyon Rapids",
		"description": "Rain-slicked granite canyon highway featuring fast-flowing gorge rapids, wet boulder crawls, and wide overtaking lanes.",
		"difficulty": "Moderate",
		"difficulty_stars": 2,
		"weather": "rain",
		"surface_summary": "Live Rain • Rushing Canyon Rapids • Wet Granite",
		"par_time_sec": 88.0,
		"completion_reward": 380,
		"seed": 222,
		"base_road_width": 15.4,
		"min_road_width": 12.6,
		"road_roughness": 0.15,
		"cliff_intensity": 0.48,
		"tree_density": 0.70,
		"coin_clusters": 14,
		"checkpoint_fractions": [0.23, 0.48, 0.72, 0.88],
		"waypoints": [
			Vector3(0.0, 0.0, 0.0),
			Vector3(0.0, 1.0, 34.0),
			Vector3(-22.0, 11.0, 96.0),
			Vector3(-42.0, 8.5, 162.0),  # Gorge Rapids 1
			Vector3(-18.0, 26.0, 228.0),
			Vector3(20.0, 42.0, 294.0),
			Vector3(42.0, 39.0, 360.0),  # Gorge Rapids 2
			Vector3(20.0, 62.0, 428.0),
			Vector3(-16.0, 84.0, 496.0),
			Vector3(-26.0, 102.0, 562.0),
			Vector3(-8.0, 114.0, 622.0),
		],
		"water_zones": [
			{"start": 0.21, "end": 0.30, "depth": 0.58, "flow_speed": 2.4, "flow_side": -1.0, "waterfall": true},
			{"start": 0.53, "end": 0.62, "depth": 0.64, "flow_speed": 2.7, "flow_side": 1.0, "waterfall": false},
		],
		"mud_zones": [
			{"start": 0.30, "end": 0.36, "grip_mult": 0.68, "drag": 1.4},
		],
		"narrow_zones": [
			{"start": 0.66, "end": 0.80, "width_mult": 0.85, "camber_deg": -2.2, "cliff_side": -1},
		],
		"rock_zones": [
			{"start": 0.12, "end": 0.20, "count": 6, "scale": 0.76},
			{"start": 0.40, "end": 0.51, "count": 8, "scale": 0.82},
			{"start": 0.72, "end": 0.88, "count": 8, "scale": 0.85},
		],
		"environment": {
			"sky_top": Color(0.18, 0.26, 0.38),
			"sky_horizon": Color(0.48, 0.56, 0.64),
			"ground_horizon": Color(0.26, 0.30, 0.32),
			"sun_color": Color(0.86, 0.90, 0.96),
			"sun_energy": 1.05,
			"sun_pitch_deg": -50.0,
			"sun_yaw_deg": -28.0,
			"fog_color": Color(0.48, 0.55, 0.62),
			"fog_density": 0.0024,
			"snow_height": 150.0,
			"grass_tint": Color(0.26, 0.38, 0.20),
			"rock_tint": Color(0.45, 0.44, 0.42),
			"road_tint": Color(0.46, 0.40, 0.34),
			"water_shallow": Color(0.14, 0.50, 0.58),
			"water_deep": Color(0.06, 0.22, 0.34),
		}
	}


static func _level_3_sunset_waterfall_ridge() -> Dictionary:
	return {
		"index": 2,
		"id": "waterfall_ridge",
		"name": "3. Sunset Waterfall Ridge",
		"subtitle": "Golden Sunset • Cliffside Waterfall Pools",
		"description": "Dramatic golden-hour ridge highway with cascading mountain waterfalls plunging into turquoise cliffside pools.",
		"difficulty": "Hard",
		"difficulty_stars": 3,
		"weather": "sunset",
		"surface_summary": "Golden Sunset • Cascading Waterfalls • Switchbacks",
		"par_time_sec": 98.0,
		"completion_reward": 480,
		"seed": 333,
		"base_road_width": 14.4,
		"min_road_width": 11.4,
		"road_roughness": 0.14,
		"cliff_intensity": 0.85,
		"tree_density": 0.55,
		"coin_clusters": 16,
		"checkpoint_fractions": [0.20, 0.44, 0.66, 0.86],
		"waypoints": [
			Vector3(0.0, 0.0, 0.0),
			Vector3(0.0, 1.5, 34.0),
			Vector3(28.0, 16.0, 96.0),
			Vector3(58.0, 32.0, 160.0),
			Vector3(30.0, 30.0, 224.0),  # Waterfall Laguna 1
			Vector3(-20.0, 52.0, 288.0),
			Vector3(-54.0, 76.0, 352.0),
			Vector3(-22.0, 74.0, 418.0), # Waterfall Laguna 2
			Vector3(26.0, 102.0, 484.0),
			Vector3(48.0, 128.0, 550.0),
			Vector3(18.0, 148.0, 614.0),
			Vector3(4.0, 156.0, 662.0),
		],
		"water_zones": [
			{"start": 0.28, "end": 0.37, "depth": 0.56, "flow_speed": 2.2, "flow_side": 1.0, "waterfall": true},
			{"start": 0.57, "end": 0.66, "depth": 0.62, "flow_speed": 2.5, "flow_side": -1.0, "waterfall": true},
		],
		"mud_zones": [
			{"start": 0.66, "end": 0.71, "grip_mult": 0.66, "drag": 1.5},
		],
		"narrow_zones": [
			{"start": 0.16, "end": 0.27, "width_mult": 0.82, "camber_deg": 2.4, "cliff_side": 1},
			{"start": 0.42, "end": 0.55, "width_mult": 0.82, "camber_deg": -2.4, "cliff_side": -1},
			{"start": 0.74, "end": 0.90, "width_mult": 0.80, "camber_deg": 2.0, "cliff_side": 0},
		],
		"rock_zones": [
			{"start": 0.20, "end": 0.27, "count": 5, "scale": 0.75},
			{"start": 0.72, "end": 0.86, "count": 7, "scale": 0.80},
		],
		"log_bridges": [0.48],
		"environment": {
			"sky_top": Color(0.16, 0.18, 0.44),
			"sky_horizon": Color(0.98, 0.52, 0.24),
			"ground_horizon": Color(0.34, 0.22, 0.18),
			"sun_color": Color(1.0, 0.74, 0.44),
			"sun_energy": 1.38,
			"sun_pitch_deg": -22.0,
			"sun_yaw_deg": 56.0,
			"fog_color": Color(0.86, 0.54, 0.34),
			"fog_density": 0.0018,
			"snow_height": 195.0,
			"grass_tint": Color(0.34, 0.38, 0.18),
			"rock_tint": Color(0.56, 0.40, 0.30),
			"road_tint": Color(0.52, 0.38, 0.28),
			"water_shallow": Color(0.16, 0.66, 0.70),
			"water_deep": Color(0.06, 0.30, 0.46),
		}
	}


static func _level_4_monsoon_storm_hollow() -> Dictionary:
	return {
		"index": 3,
		"id": "monsoon_storm",
		"name": "4. Monsoon Storm Hollow",
		"subtitle": "Thunder & Lightning • Flooded River Basins",
		"description": "Fierce monsoon thunderstorm with lightning flashes, three deep flooded river basins, strong cross-currents, and slick mud banks.",
		"difficulty": "Very Hard",
		"difficulty_stars": 4,
		"weather": "storm",
		"surface_summary": "Thunderstorm & Lightning • Deep Flooded Rivers • Mud",
		"par_time_sec": 110.0,
		"completion_reward": 620,
		"seed": 444,
		"base_road_width": 15.6,
		"min_road_width": 12.2,
		"road_roughness": 0.16,
		"cliff_intensity": 0.58,
		"tree_density": 1.05,
		"coin_clusters": 18,
		"checkpoint_fractions": [0.18, 0.38, 0.58, 0.78, 0.90],
		"waypoints": [
			Vector3(0.0, 0.0, 0.0),
			Vector3(0.0, 1.0, 34.0),
			Vector3(-20.0, 9.0, 96.0),
			Vector3(-38.0, 5.0, 162.0),  # Flooded Basin 1
			Vector3(-12.0, 24.0, 228.0),
			Vector3(28.0, 40.0, 294.0),
			Vector3(46.0, 36.5, 360.0),  # Flooded Basin 2
			Vector3(18.0, 62.0, 428.0),
			Vector3(-22.0, 84.0, 496.0),
			Vector3(-36.0, 81.0, 562.0), # Flooded Basin 3
			Vector3(-10.0, 108.0, 628.0),
			Vector3(10.0, 124.0, 686.0),
		],
		"water_zones": [
			{"start": 0.19, "end": 0.29, "depth": 0.70, "flow_speed": 2.9, "flow_side": 1.0, "waterfall": true},
			{"start": 0.48, "end": 0.57, "depth": 0.78, "flow_speed": 3.2, "flow_side": -1.0, "waterfall": true},
			{"start": 0.76, "end": 0.85, "depth": 0.74, "flow_speed": 3.0, "flow_side": 1.0, "waterfall": false},
		],
		"mud_zones": [
			{"start": 0.29, "end": 0.37, "grip_mult": 0.56, "drag": 1.8},
			{"start": 0.57, "end": 0.65, "grip_mult": 0.55, "drag": 1.9},
			{"start": 0.85, "end": 0.91, "grip_mult": 0.58, "drag": 1.7},
		],
		"narrow_zones": [
			{"start": 0.38, "end": 0.47, "width_mult": 0.84, "camber_deg": 2.2, "cliff_side": 1},
			{"start": 0.66, "end": 0.75, "width_mult": 0.82, "camber_deg": -2.2, "cliff_side": -1},
		],
		"rock_zones": [
			{"start": 0.36, "end": 0.46, "count": 6, "scale": 0.80},
			{"start": 0.65, "end": 0.75, "count": 7, "scale": 0.84},
		],
		"environment": {
			"sky_top": Color(0.08, 0.11, 0.18),
			"sky_horizon": Color(0.26, 0.32, 0.40),
			"ground_horizon": Color(0.14, 0.18, 0.20),
			"sun_color": Color(0.76, 0.84, 0.96),
			"sun_energy": 0.82,
			"sun_pitch_deg": -48.0,
			"sun_yaw_deg": 18.0,
			"fog_color": Color(0.25, 0.30, 0.37),
			"fog_density": 0.0034,
			"snow_height": 220.0,
			"grass_tint": Color(0.16, 0.34, 0.16),
			"rock_tint": Color(0.30, 0.32, 0.33),
			"road_tint": Color(0.30, 0.23, 0.17),
			"water_shallow": Color(0.16, 0.38, 0.40),
			"water_deep": Color(0.07, 0.18, 0.24),
		}
	}


static func _level_5_blizzard_summit_expedition() -> Dictionary:
	return {
		"index": 4,
		"id": "blizzard_summit",
		"name": "5. Blizzard Summit Expedition",
		"subtitle": "Alpine Snowstorm • Glacial Meltwater Rivers",
		"description": "Ultimate high-altitude blizzard race across glacial meltwater rivers, snow-packed boulder ridges, and steep 28° summit climbs.",
		"difficulty": "Extreme God-Tier",
		"difficulty_stars": 5,
		"weather": "snow",
		"surface_summary": "3D Blizzard Snowstorm • Glacial Rivers • Summit Climb",
		"par_time_sec": 128.0,
		"completion_reward": 900,
		"seed": 555,
		"base_road_width": 14.2,
		"min_road_width": 11.0,
		"road_roughness": 0.18,
		"cliff_intensity": 0.95,
		"tree_density": 0.40,
		"coin_clusters": 20,
		"checkpoint_fractions": [0.16, 0.34, 0.52, 0.68, 0.84],
		"waypoints": [
			Vector3(0.0, 0.0, 0.0),
			Vector3(0.0, 2.0, 34.0),
			Vector3(28.0, 20.0, 98.0),
			Vector3(56.0, 17.5, 164.0),  # Glacial Meltwater River 1
			Vector3(24.0, 46.0, 232.0),
			Vector3(-24.0, 74.0, 298.0),
			Vector3(-56.0, 98.0, 366.0),
			Vector3(-24.0, 95.5, 434.0), # Glacial Meltwater River 2
			Vector3(24.0, 128.0, 502.0),
			Vector3(54.0, 160.0, 570.0),
			Vector3(20.0, 192.0, 638.0),
			Vector3(-8.0, 218.0, 704.0),
			Vector3(0.0, 226.0, 754.0),
		],
		"water_zones": [
			{"start": 0.18, "end": 0.27, "depth": 0.62, "flow_speed": 2.8, "flow_side": -1.0, "waterfall": true},
			{"start": 0.53, "end": 0.62, "depth": 0.68, "flow_speed": 3.1, "flow_side": 1.0, "waterfall": true},
		],
		"mud_zones": [
			{"start": 0.62, "end": 0.68, "grip_mult": 0.60, "drag": 1.6},
		],
		"narrow_zones": [
			{"start": 0.32, "end": 0.48, "width_mult": 0.80, "camber_deg": -2.5, "cliff_side": -1},
			{"start": 0.72, "end": 0.92, "width_mult": 0.78, "camber_deg": 2.2, "cliff_side": 0},
		],
		"rock_zones": [
			{"start": 0.10, "end": 0.17, "count": 6, "scale": 0.82},
			{"start": 0.36, "end": 0.48, "count": 8, "scale": 0.88},
			{"start": 0.72, "end": 0.90, "count": 9, "scale": 0.90},
		],
		"log_bridges": [0.31, 0.70],
		"environment": {
			"sky_top": Color(0.18, 0.34, 0.58),
			"sky_horizon": Color(0.78, 0.86, 0.95),
			"ground_horizon": Color(0.56, 0.62, 0.70),
			"sun_color": Color(0.96, 0.97, 1.0),
			"sun_energy": 1.28,
			"sun_pitch_deg": -36.0,
			"sun_yaw_deg": -44.0,
			"fog_color": Color(0.78, 0.85, 0.94),
			"fog_density": 0.0024,
			"snow_height": 75.0,
			"grass_tint": Color(0.28, 0.38, 0.26),
			"rock_tint": Color(0.38, 0.41, 0.46),
			"road_tint": Color(0.44, 0.43, 0.42),
			"water_shallow": Color(0.22, 0.74, 0.92),
			"water_deep": Color(0.06, 0.36, 0.62),
		}
	}
