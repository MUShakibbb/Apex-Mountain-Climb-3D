class_name LevelCatalog
extends RefCounted

# v4.0 AAA 10-World Racing Map & 100-Level Progressive Campaign Generator:
# 10 Genuinely Distinct Flagship Racing Environments (stage_id 0..9) + 100 Campaign Stages (stage_id 100..199):
#  1. Alpine Mountain Pass   — Snow peaks, rock tunnels with ceiling lights, steep switchbacks & suspension bridges
#  2. Tropical Island        — Turquoise 3D ocean coastline, sandy beaches, coconut palms & lagoon causeways
#  3. Tokyo Night City       — Night neon skyscrapers, illuminated expressway gantries, streetlights & tunnels
#  4. Dubai Highway          — Wide 6-lane luxury super-highway, supertall glass towers, desert dunes & gold arches
#  5. Amazon Jungle          — Dense multi-canopy rainforest, muddy off-road tracks, rivers, bridges & waterfalls
#  6. European Countryside   — Charming timber cottages, rolling green meadows, oak forests & stone viaducts
#  7. Desert Canyon          — Towering red-rock mesas, drivable natural canyon arches, cacti & chasm bridges
#  8. Snow Valley            — Snow roads, drivable frozen glacial lake, snow pines, ski chalets & winter snow
#  9. Coastal Highway        — Dramatic ocean horizon, sheer coastal cliffs, cliff tunnels & cable-stayed bridges
# 10. Industrial City        — Factories, smoking chimneys, warehouses, shipping container yards & steel truss bridges

const BIOMES := [
	{
		"biome_id": "alpine_pass",
		"title": "Alpine Mountain Pass",
		"chapter_name": "Chapter 1 • Alpine Pass",
		"subtitle": "Snow-Capped Peaks • Lighted Mountain Tunnels & Switchbacks",
		"weather": "clear",
		"tree_style": "pine",
		"arch_style": "alpine",
		"ambience": "wind",
		"music": "rush",
		"is_night": false,
		"is_paved": true,
		"multi_lanes": false,
		"road_tex": "asphalt",
		"rock_tex": "cliff",
		"ocean_side": 0,
		"base_width": 17.5,
		"route_len": 1240.0,
		"climb_m": 165.0,
		"curve_profile": "switchback",
		"traffic_density": 0.65,
		"has_tunnels": true,
		"bridge_color": Color(0.84, 0.24, 0.18),
		"center_line": Color(0.98, 0.78, 0.14),
		"env": {
			"sky_top": Color(0.10, 0.38, 0.82),
			"sky_horizon": Color(0.68, 0.85, 0.98),
			"ground_horizon": Color(0.32, 0.40, 0.46),
			"sun_color": Color(1.0, 0.94, 0.84),
			"sun_energy": 1.42,
			"sun_pitch_deg": -24.0,
			"sun_yaw_deg": 36.0,
			"fog_color": Color(0.68, 0.82, 0.95),
			"fog_density": 0.00085,
			"snow_height": 92.0,
			"grass_tint": Color(0.58, 0.82, 0.56),
			"rock_tint": Color(0.76, 0.78, 0.82),
			"road_tint": Color(0.78, 0.80, 0.84),
			"water_shallow": Color(0.12, 0.70, 0.84),
			"water_deep": Color(0.03, 0.28, 0.54),
		}
	},
	{
		"biome_id": "tropical_island",
		"title": "Tropical Island",
		"chapter_name": "Chapter 2 • Tropical Island",
		"subtitle": "Turquoise Ocean Coast • Palm Beaches & Lagoon Causeways",
		"weather": "clear",
		"tree_style": "palm",
		"arch_style": "tropical",
		"ambience": "ocean",
		"music": "rush",
		"is_night": false,
		"is_paved": true,
		"multi_lanes": false,
		"road_tex": "asphalt",
		"rock_tex": "cliff",
		"ocean_side": -1,
		"base_width": 18.4,
		"route_len": 1320.0,
		"climb_m": 62.0,
		"curve_profile": "coastal_sweep",
		"traffic_density": 0.60,
		"has_tunnels": false,
		"bridge_color": Color(0.14, 0.76, 0.84),
		"center_line": Color(0.98, 0.84, 0.20),
		"env": {
			"sky_top": Color(0.06, 0.48, 0.92),
			"sky_horizon": Color(0.56, 0.90, 0.98),
			"ground_horizon": Color(0.18, 0.62, 0.72),
			"sun_color": Color(1.0, 0.94, 0.82),
			"sun_energy": 1.46,
			"sun_pitch_deg": -26.0,
			"sun_yaw_deg": -28.0,
			"fog_color": Color(0.62, 0.89, 0.96),
			"fog_density": 0.00070,
			"snow_height": 650.0,
			"grass_tint": Color(0.88, 0.84, 0.62),
			"rock_tint": Color(0.74, 0.70, 0.62),
			"road_tint": Color(0.82, 0.82, 0.84),
			"water_shallow": Color(0.06, 0.86, 0.84),
			"water_deep": Color(0.01, 0.36, 0.64),
		}
	},
	{
		"biome_id": "tokyo_night",
		"title": "Tokyo Night City",
		"chapter_name": "Chapter 3 • Tokyo Night",
		"subtitle": "Neon Skyscrapers • Illuminated Shuto Expressway & Tunnels",
		"weather": "night_clear",
		"tree_style": "sakura",
		"arch_style": "tokyo",
		"ambience": "city_night",
		"music": "tokyo",
		"is_night": true,
		"is_paved": true,
		"multi_lanes": true,
		"road_tex": "asphalt",
		"rock_tex": "cliff",
		"ocean_side": 0,
		"base_width": 20.6,
		"route_len": 1460.0,
		"climb_m": 78.0,
		"curve_profile": "urban_expressway",
		"traffic_density": 0.90,
		"has_tunnels": true,
		"bridge_color": Color(0.96, 0.14, 0.58),
		"center_line": Color(0.08, 0.90, 1.0),
		"env": {
			"sky_top": Color(0.02, 0.03, 0.09),
			"sky_horizon": Color(0.10, 0.07, 0.22),
			"ground_horizon": Color(0.05, 0.05, 0.10),
			"sun_color": Color(0.54, 0.68, 0.98),
			"sun_energy": 0.42,
			"sun_pitch_deg": -55.0,
			"sun_yaw_deg": 24.0,
			"fog_color": Color(0.09, 0.07, 0.18),
			"fog_density": 0.0011,
			"snow_height": 700.0,
			"grass_tint": Color(0.22, 0.26, 0.34),
			"rock_tint": Color(0.26, 0.28, 0.36),
			"road_tint": Color(0.54, 0.56, 0.64),
			"water_shallow": Color(0.10, 0.56, 0.86),
			"water_deep": Color(0.02, 0.10, 0.26),
		}
	},
	{
		"biome_id": "dubai_highway",
		"title": "Dubai Highway",
		"chapter_name": "Chapter 4 • Dubai Highway",
		"subtitle": "Supertall Luxury Skyscrapers • 6-Lane Desert Super-Highway",
		"weather": "sunset",
		"tree_style": "palm",
		"arch_style": "dubai",
		"ambience": "city_night",
		"music": "tokyo",
		"is_night": false,
		"is_paved": true,
		"multi_lanes": true,
		"road_tex": "asphalt",
		"rock_tex": "sandstone",
		"ocean_side": 1,
		"base_width": 23.2,
		"route_len": 1580.0,
		"climb_m": 58.0,
		"curve_profile": "fast_boulevard",
		"traffic_density": 0.95,
		"has_tunnels": false,
		"bridge_color": Color(0.96, 0.76, 0.22),
		"center_line": Color(1.0, 0.82, 0.18),
		"env": {
			"sky_top": Color(0.14, 0.32, 0.72),
			"sky_horizon": Color(0.98, 0.74, 0.44),
			"ground_horizon": Color(0.66, 0.48, 0.30),
			"sun_color": Color(1.0, 0.88, 0.66),
			"sun_energy": 1.44,
			"sun_pitch_deg": -28.0,
			"sun_yaw_deg": 48.0,
			"fog_color": Color(0.92, 0.72, 0.48),
			"fog_density": 0.00085,
			"snow_height": 800.0,
			"grass_tint": Color(0.90, 0.74, 0.48),
			"rock_tint": Color(0.88, 0.70, 0.46),
			"road_tint": Color(0.80, 0.80, 0.83),
			"water_shallow": Color(0.08, 0.78, 0.80),
			"water_deep": Color(0.02, 0.34, 0.56),
		}
	},
	{
		"biome_id": "amazon_jungle",
		"title": "Amazon Jungle",
		"chapter_name": "Chapter 5 • Amazon Jungle",
		"subtitle": "Dense Rainforest • Muddy Tracks, Rivers & Twin Waterfalls",
		"weather": "rain",
		"tree_style": "jungle",
		"arch_style": "amazon",
		"ambience": "waterfall",
		"music": "rush",
		"is_night": false,
		"is_paved": false,
		"multi_lanes": false,
		"road_tex": "offroad",
		"rock_tex": "cliff",
		"ocean_side": 0,
		"base_width": 16.8,
		"route_len": 1220.0,
		"climb_m": 108.0,
		"curve_profile": "jungle_winding",
		"traffic_density": 0.25,
		"has_tunnels": false,
		"bridge_color": Color(0.62, 0.38, 0.16),
		"center_line": Color(0.90, 0.74, 0.22),
		"env": {
			"sky_top": Color(0.14, 0.34, 0.44),
			"sky_horizon": Color(0.56, 0.72, 0.68),
			"ground_horizon": Color(0.16, 0.30, 0.20),
			"sun_color": Color(0.92, 0.98, 0.88),
			"sun_energy": 1.18,
			"sun_pitch_deg": -26.0,
			"sun_yaw_deg": -24.0,
			"fog_color": Color(0.52, 0.68, 0.62),
			"fog_density": 0.00145,
			"snow_height": 700.0,
			"grass_tint": Color(0.42, 0.84, 0.38),
			"rock_tint": Color(0.52, 0.56, 0.48),
			"road_tint": Color(0.74, 0.54, 0.38),
			"water_shallow": Color(0.14, 0.62, 0.54),
			"water_deep": Color(0.04, 0.28, 0.26),
		}
	},
	{
		"biome_id": "euro_countryside",
		"title": "European Countryside",
		"chapter_name": "Chapter 6 • Countryside",
		"subtitle": "Alpine Villages & Cottages • Rolling Meadows & Stone Viaducts",
		"weather": "clear",
		"tree_style": "oak",
		"arch_style": "europe",
		"ambience": "wind",
		"music": "rush",
		"is_night": false,
		"is_paved": true,
		"multi_lanes": false,
		"road_tex": "asphalt",
		"rock_tex": "cliff",
		"ocean_side": 0,
		"base_width": 18.0,
		"route_len": 1380.0,
		"climb_m": 96.0,
		"curve_profile": "gt_country",
		"traffic_density": 0.75,
		"has_tunnels": false,
		"bridge_color": Color(0.72, 0.68, 0.62),
		"center_line": Color(0.96, 0.96, 0.98),
		"env": {
			"sky_top": Color(0.14, 0.46, 0.88),
			"sky_horizon": Color(0.72, 0.88, 0.98),
			"ground_horizon": Color(0.28, 0.44, 0.26),
			"sun_color": Color(1.0, 0.94, 0.84),
			"sun_energy": 1.38,
			"sun_pitch_deg": -25.0,
			"sun_yaw_deg": 42.0,
			"fog_color": Color(0.72, 0.85, 0.94),
			"fog_density": 0.00075,
			"snow_height": 340.0,
			"grass_tint": Color(0.58, 0.92, 0.48),
			"rock_tint": Color(0.76, 0.75, 0.72),
			"road_tint": Color(0.78, 0.79, 0.82),
			"water_shallow": Color(0.12, 0.68, 0.82),
			"water_deep": Color(0.04, 0.30, 0.56),
		}
	},
	{
		"biome_id": "desert_canyon",
		"title": "Desert Canyon",
		"chapter_name": "Chapter 7 • Desert Canyon",
		"subtitle": "Colossal Red-Rock Mesas • Natural Rock Arches & Canyon Tunnels",
		"weather": "clear",
		"tree_style": "cactus",
		"arch_style": "canyon",
		"ambience": "wind",
		"music": "rush",
		"is_night": false,
		"is_paved": false,
		"multi_lanes": false,
		"road_tex": "offroad",
		"rock_tex": "sandstone",
		"ocean_side": 0,
		"base_width": 17.6,
		"route_len": 1360.0,
		"climb_m": 152.0,
		"curve_profile": "canyon_chicane",
		"traffic_density": 0.40,
		"has_tunnels": true,
		"bridge_color": Color(0.86, 0.36, 0.16),
		"center_line": Color(0.98, 0.78, 0.18),
		"env": {
			"sky_top": Color(0.08, 0.36, 0.82),
			"sky_horizon": Color(0.96, 0.74, 0.48),
			"ground_horizon": Color(0.62, 0.32, 0.18),
			"sun_color": Color(1.0, 0.88, 0.68),
			"sun_energy": 1.44,
			"sun_pitch_deg": -22.0,
			"sun_yaw_deg": -36.0,
			"fog_color": Color(0.92, 0.70, 0.48),
			"fog_density": 0.00090,
			"snow_height": 800.0,
			"grass_tint": Color(0.86, 0.66, 0.42),
			"rock_tint": Color(0.94, 0.62, 0.44),
			"road_tint": Color(0.88, 0.68, 0.50),
			"water_shallow": Color(0.10, 0.74, 0.76),
			"water_deep": Color(0.03, 0.34, 0.48),
		}
	},
	{
		"biome_id": "snow_valley",
		"title": "Snow Valley",
		"chapter_name": "Chapter 8 • Snow Valley",
		"subtitle": "Drivable Frozen Lake • Snow Pine Forests & Winter Chalets",
		"weather": "snow",
		"tree_style": "snow_pine",
		"arch_style": "snow_valley",
		"ambience": "wind",
		"music": "rush",
		"is_night": false,
		"is_paved": false,
		"multi_lanes": false,
		"road_tex": "offroad",
		"rock_tex": "cliff",
		"ocean_side": 0,
		"base_width": 18.2,
		"route_len": 1280.0,
		"climb_m": 136.0,
		"curve_profile": "switchback",
		"traffic_density": 0.45,
		"has_tunnels": false,
		"has_frozen_lake": true,
		"bridge_color": Color(0.18, 0.68, 0.96),
		"center_line": Color(0.98, 0.72, 0.14),
		"env": {
			"sky_top": Color(0.16, 0.36, 0.66),
			"sky_horizon": Color(0.80, 0.89, 0.97),
			"ground_horizon": Color(0.64, 0.72, 0.82),
			"sun_color": Color(0.96, 0.98, 1.0),
			"sun_energy": 1.32,
			"sun_pitch_deg": -24.0,
			"sun_yaw_deg": -42.0,
			"fog_color": Color(0.80, 0.88, 0.96),
			"fog_density": 0.00135,
			"snow_height": 18.0,
			"grass_tint": Color(0.86, 0.92, 0.98),
			"rock_tint": Color(0.70, 0.76, 0.86),
			"road_tint": Color(0.78, 0.82, 0.88),
			"water_shallow": Color(0.32, 0.84, 0.98),
			"water_deep": Color(0.10, 0.48, 0.78),
		}
	},
	{
		"biome_id": "coastal_highway",
		"title": "Coastal Highway",
		"chapter_name": "Chapter 9 • Coastal Highway",
		"subtitle": "Dramatic Ocean Cliffs • Sea-View Tunnels & Cable-Stayed Bridges",
		"weather": "sunset",
		"tree_style": "pine",
		"arch_style": "coastal",
		"ambience": "ocean",
		"music": "tokyo",
		"is_night": false,
		"is_paved": true,
		"multi_lanes": true,
		"road_tex": "asphalt",
		"rock_tex": "cliff",
		"ocean_side": 1,
		"base_width": 19.6,
		"route_len": 1520.0,
		"climb_m": 115.0,
		"curve_profile": "coastal_sweep",
		"traffic_density": 0.80,
		"has_tunnels": true,
		"bridge_color": Color(0.94, 0.36, 0.14),
		"center_line": Color(0.98, 0.80, 0.16),
		"env": {
			"sky_top": Color(0.14, 0.24, 0.58),
			"sky_horizon": Color(0.98, 0.56, 0.28),
			"ground_horizon": Color(0.22, 0.34, 0.48),
			"sun_color": Color(1.0, 0.78, 0.48),
			"sun_energy": 1.42,
			"sun_pitch_deg": -24.0,
			"sun_yaw_deg": 56.0,
			"fog_color": Color(0.90, 0.60, 0.40),
			"fog_density": 0.00095,
			"snow_height": 500.0,
			"grass_tint": Color(0.54, 0.76, 0.48),
			"rock_tint": Color(0.76, 0.68, 0.62),
			"road_tint": Color(0.78, 0.78, 0.82),
			"water_shallow": Color(0.12, 0.68, 0.78),
			"water_deep": Color(0.02, 0.24, 0.48),
		}
	},
	{
		"biome_id": "industrial_city",
		"title": "Industrial City",
		"chapter_name": "Chapter 10 • Industrial City",
		"subtitle": "Factories & Smokestacks • Container Docks & Steel Truss Bridges",
		"weather": "night_clear",
		"tree_style": "oak",
		"arch_style": "industrial",
		"ambience": "city_night",
		"music": "tokyo",
		"is_night": true,
		"is_paved": true,
		"multi_lanes": true,
		"road_tex": "asphalt",
		"rock_tex": "cliff",
		"ocean_side": 0,
		"base_width": 20.2,
		"route_len": 1480.0,
		"climb_m": 82.0,
		"curve_profile": "industrial_grid",
		"traffic_density": 0.85,
		"has_tunnels": true,
		"bridge_color": Color(0.92, 0.56, 0.12),
		"center_line": Color(0.98, 0.74, 0.14),
		"env": {
			"sky_top": Color(0.05, 0.07, 0.12),
			"sky_horizon": Color(0.22, 0.18, 0.16),
			"ground_horizon": Color(0.10, 0.10, 0.12),
			"sun_color": Color(0.92, 0.74, 0.56),
			"sun_energy": 0.55,
			"sun_pitch_deg": -32.0,
			"sun_yaw_deg": -40.0,
			"fog_color": Color(0.18, 0.16, 0.16),
			"fog_density": 0.00125,
			"snow_height": 700.0,
			"grass_tint": Color(0.38, 0.42, 0.34),
			"rock_tint": Color(0.48, 0.50, 0.52),
			"road_tint": Color(0.62, 0.63, 0.66),
			"water_shallow": Color(0.12, 0.48, 0.56),
			"water_deep": Color(0.04, 0.16, 0.24),
		}
	}
]


static func get_all_levels() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for b_idx in range(BIOMES.size()):
		out.append(_generate_stage_spec(b_idx, b_idx, 0, float(b_idx) / 9.0, false))
	return out


static func get_level(stage_id: int) -> Dictionary:
	if stage_id >= 100:
		var camp_lvl := clampi(stage_id - 99, 1, 100)
		return get_campaign_level(camp_lvl)
	var m_idx := clampi(stage_id, 0, BIOMES.size() - 1)
	return _generate_stage_spec(m_idx, m_idx, 0, float(m_idx) / 9.0, false)


static func get_campaign_level(campaign_lvl_1_to_100: int) -> Dictionary:
	var lvl := clampi(campaign_lvl_1_to_100, 1, 100)
	@warning_ignore("integer_division")
	var chapter_idx := clampi((lvl - 1) / 10, 0, 9)
	var stage_in_chapter := ((lvl - 1) % 10) + 1
	var difficulty_0_1 := float(lvl - 1) / 99.0
	return _generate_stage_spec(99 + lvl, chapter_idx, lvl, difficulty_0_1, true, stage_in_chapter)


static func get_chapter_title(chapter_idx_0_to_9: int) -> String:
	var b: Dictionary = BIOMES[clampi(chapter_idx_0_to_9, 0, BIOMES.size() - 1)]
	return String(b["chapter_name"])


static func _generate_stage_spec(stage_id: int, biome_idx: int, camp_lvl: int, diff: float, is_campaign: bool, stage_in_chap: int = 1) -> Dictionary:
	var b: Dictionary = BIOMES[clampi(biome_idx, 0, BIOMES.size() - 1)]
	var rng := RandomNumberGenerator.new()
	rng.seed = 10007 + (camp_lvl * 7919 if is_campaign else (biome_idx + 1) * 3571)

	var map_base_len := float(b.get("route_len", 1300.0))
	var map_base_climb := float(b.get("climb_m", 110.0))
	var total_z: float = lerpf(780.0, 1780.0, diff) if is_campaign else map_base_len
	var total_climb: float = lerpf(42.0, 245.0, pow(diff, 1.05)) if is_campaign else map_base_climb

	var base_width: float = float(b.get("base_width", 18.0)) * (lerpf(1.04, 0.88, diff) if is_campaign else 1.0)
	var min_width: float = maxf(12.6, base_width * 0.82)
	var seg_count := clampi(int(roundf(total_z / 68.0)), 11, 26)
	var seg_dz: float = total_z / float(seg_count)

	var bridge_zones: Array[Dictionary] = []
	var water_zones: Array[Dictionary] = []
	var mud_zones: Array[Dictionary] = []
	var narrow_zones: Array[Dictionary] = []
	var rock_zones: Array[Dictionary] = []
	var tunnel_zones: Array[Dictionary] = []
	var shortcut_zones: Array[Dictionary] = []
	var obstacle_zones: Array[Dictionary] = []

	var profile := String(b.get("curve_profile", "switchback"))
	var is_paved := bool(b.get("is_paved", true))
	var has_tunnels := bool(b.get("has_tunnels", false))
	var has_frozen_lake := bool(b.get("has_frozen_lake", false))

	var bridge_1_seg := maxi(2, int(roundf(float(seg_count) * 0.30)))
	var bridge_2_seg := maxi(bridge_1_seg + 4, int(roundf(float(seg_count) * 0.74))) if seg_count >= 12 else -99
	var tunnel_1_seg := clampi(int(roundf(float(seg_count) * 0.52)), 4, seg_count - 3) if has_tunnels else -99
	if tunnel_1_seg >= 0 and (abs(tunnel_1_seg - bridge_1_seg) <= 1 or abs(tunnel_1_seg - bridge_2_seg) <= 1):
		tunnel_1_seg = clampi(bridge_1_seg + 3, 4, seg_count - 3)

	var ford_1_seg := -99
	if not is_paved or biome_idx in [1, 4, 5, 6, 7]:
		ford_1_seg = clampi(int(roundf(float(seg_count) * 0.52)), 4, seg_count - 3)
		if tunnel_1_seg >= 0 and abs(ford_1_seg - tunnel_1_seg) <= 1:
			ford_1_seg = clampi(tunnel_1_seg + 3, 4, seg_count - 2)
		if abs(ford_1_seg - bridge_1_seg) <= 1:
			ford_1_seg = mini(seg_count - 2, bridge_1_seg + 2)
		if abs(ford_1_seg - bridge_2_seg) <= 1:
			ford_1_seg = maxi(3, bridge_2_seg - 2)

	# Build genuinely distinct 3D road layouts per biome profile!
	var waypoints: Array[Vector3] = [
		Vector3(0.0, 0.0, 0.0),
		Vector3(0.0, 0.0, 36.0), # Flat 36m launch grid!
	]

	var cur_x: float = 0.0
	var cur_y: float = 0.0
	var phase_shift: float = float(camp_lvl if is_campaign else biome_idx) * 0.65

	for s in range(1, seg_count + 1):
		var z: float = 36.0 + float(s) * seg_dz
		var frac: float = float(s) / float(seg_count)
		var target_x: float = 0.0

		match profile:
			"switchback":
				target_x = sin(float(s) * 0.82 + phase_shift) * lerpf(32.0, 56.0, diff * 0.6 + 0.4)
			"coastal_sweep":
				target_x = sin(frac * TAU * 1.35 + phase_shift) * 52.0 + cos(frac * PI * 3.0) * 18.0
			"urban_expressway":
				target_x = sin(float(s) * 0.54 + phase_shift) * 38.0 + sin(float(s) * 1.15) * 12.0
			"fast_boulevard":
				target_x = sin(frac * PI * 2.0 + phase_shift) * 28.0
			"jungle_winding":
				target_x = sin(float(s) * 0.95 + phase_shift) * 36.0 + cos(float(s) * 0.48) * 16.0
			"gt_country":
				target_x = sin(float(s) * 0.62 + phase_shift) * 42.0
			"canyon_chicane":
				target_x = sin(float(s) * 0.88 + phase_shift) * 44.0 + sin(float(s) * 1.75) * 11.0
			"industrial_grid":
				target_x = roundf(sin(float(s) * 0.58 + phase_shift) * 2.2) * 18.0
			_:
				target_x = sin(float(s) * 0.70 + phase_shift) * 34.0

		if s in [bridge_1_seg, bridge_2_seg, ford_1_seg, tunnel_1_seg]:
			target_x = lerpf(cur_x, target_x, 0.28)
		cur_x = target_x

		var dy: float = (total_climb / float(seg_count)) * lerpf(0.70, 1.28, sin(frac * PI))
		if profile == "fast_boulevard":
			# Dubai elevated highway overpasses & sweeping dips
			dy = sin(frac * TAU * 2.0) * 4.2 + (total_climb / float(seg_count)) * 0.65
		elif profile == "coastal_sweep":
			dy = (total_climb / float(seg_count)) * (0.6 + 0.7 * cos(frac * PI * 1.5))

		if s == ford_1_seg:
			dy = -1.8
		elif s in [bridge_1_seg, bridge_2_seg, tunnel_1_seg, seg_count]:
			dy = maxf(0.2, dy * 0.22)

		dy = clampf(dy, -4.5, seg_dz * 0.32)
		cur_y = maxf(0.0, cur_y + dy)
		waypoints.append(Vector3(cur_x, cur_y, z))

	var approx_total: float = 36.0 + total_z

	# 1. Bridges
	for b_seg in [bridge_1_seg, bridge_2_seg]:
		if b_seg < 0:
			continue
		var center_t: float = clampf((36.0 + (float(b_seg) - 0.12) * seg_dz) / approx_total, 0.15, 0.86)
		var half_span_t: float = clampf(24.0 / approx_total, 0.020, 0.042)
		bridge_zones.append({
			"start": center_t - half_span_t,
			"end": center_t + half_span_t,
			"gorge_depth": lerpf(2.8, 4.4, diff),
			"bridge_color": b["bridge_color"],
			"bridge_style": String(b.get("arch_style", "alpine")),
			"waterfall": (biome_idx in [0, 4, 5, 8]),
			"flow_side": 1.0 if (b_seg % 2 == 0) else -1.0,
		})

	# 2. 3D Lighted Tunnels / Natural Canyon Rock Tunnels
	if tunnel_1_seg >= 0:
		var t_center: float = clampf((36.0 + float(tunnel_1_seg) * seg_dz) / approx_total, 0.36, 0.66)
		var t_half: float = clampf(38.0 / approx_total, 0.026, 0.046)
		tunnel_zones.append({
			"start": t_center - t_half,
			"end": t_center + t_half,
			"style": "natural_rock" if biome_idx == 6 else ("neon_urban" if bool(b.get("is_night", false)) else "alpine_concrete"),
		})

	# 3. River Crossings OR Snow Valley Drivable Frozen Lake
	if has_frozen_lake and ford_1_seg >= 0:
		var l_center: float = clampf((36.0 + float(ford_1_seg) * seg_dz) / approx_total, 0.44, 0.62)
		var l_half: float = clampf(48.0 / approx_total, 0.036, 0.055)
		mud_zones.append({
			"start": l_center - l_half,
			"end": l_center + l_half,
			"grip_mult": 0.72,
			"drag": 0.15,
			"is_frozen_ice": true,
		})
	elif ford_1_seg >= 0:
		var center_t: float = clampf((36.0 + float(ford_1_seg) * seg_dz) / approx_total, 0.18, 0.85)
		var half_w_t: float = clampf(26.0 / approx_total, 0.022, 0.045)
		water_zones.append({
			"start": center_t - half_w_t,
			"end": center_t + half_w_t,
			"depth": 0.42 if biome_idx != 4 else 0.56,
			"flow_speed": 1.8 if biome_idx != 4 else 2.8,
			"flow_side": -1.0 if (ford_1_seg % 2 == 0) else 1.0,
			"waterfall": (biome_idx in [0, 4, 5]),
		})
		if not is_paved:
			mud_zones.append({
				"start": center_t + half_w_t,
				"end": minf(0.92, center_t + half_w_t + 0.045),
				"grip_mult": 0.74,
				"drag": 1.05,
			})

	# 4. Split-Road Shortcut / Wide Overtaking Zone (around 38%-46% or 62%-70%)
	shortcut_zones.append({
		"start": 0.60,
		"end": 0.69,
		"width_boost": 1.38,
		"has_island_divider": true,
	})

	# 5. Interactive Obstacle / Construction / Hazard Zones (map-authentic!)
	obstacle_zones.append({
		"t": 0.22,
		"type": "construction" if is_paved else ("fallen_tree" if biome_idx == 4 else "rockfall"),
		"side": 1.0,
	})
	obstacle_zones.append({
		"t": 0.43,
		"type": "roadblock_chicane" if bool(b.get("is_night", false)) else ("construction" if is_paved else "rockfall"),
		"side": -1.0,
	})
	obstacle_zones.append({
		"t": 0.81,
		"type": "barrels_cones" if is_paved else "fallen_tree",
		"side": 1.0 if (stage_id % 2 == 0) else -1.0,
	})

	# 6. Cliff guardrails & banked curves
	var ocean_s := int(b.get("ocean_side", 0))
	narrow_zones.append({
		"start": 0.62,
		"end": 0.78,
		"width_mult": 0.92,
		"camber_deg": lerpf(1.4, 2.8, diff) * (1.0 if (stage_id % 2 == 0) else -1.0),
		"cliff_side": ocean_s if ocean_s != 0 else (1 if (camp_lvl % 2 == 0) else -1),
	})
	if diff > 0.30 or ocean_s != 0:
		narrow_zones.append({
			"start": 0.80,
			"end": 0.92,
			"width_mult": 0.90,
			"camber_deg": -lerpf(1.4, 2.5, diff),
			"cliff_side": ocean_s if ocean_s != 0 else 0,
		})

	rock_zones.append({
		"start": 0.16,
		"end": 0.90,
		"count": 16 if biome_idx in [0, 6, 8] else 9,
		"scale": 1.05 if biome_idx == 6 else 0.78,
	})

	var cp_fracs: Array = [0.24, 0.48, 0.72, 0.86]
	var avg_target_mps: float = lerpf(16.0, 22.5, diff)
	var par_time: float = roundf((approx_total / avg_target_mps) + total_climb * 0.08 + 16.0)

	var diff_stars := clampi(1 + int(floor(diff * 4.99)), 1, 5)
	var diff_labels := ["Rookie", "Skilled", "Pro", "Expert", "Apex Legend"]
	var stage_name := ""
	var stage_sub := ""
	var stage_desc := ""

	if is_campaign:
		stage_name = "LEVEL %d • %s" % [camp_lvl, String(b["title"])]
		stage_sub = "Ch.%d Stage %d/10  •  %s" % [biome_idx + 1, stage_in_chap, String(b["subtitle"])]
		stage_desc = "%dm Route • +%dm Alt • Traffic & Hazards • 3★ Target %.0fs" % [
			int(roundf(approx_total)), int(roundf(cur_y)), par_time
		]
	else:
		stage_name = "MAP %d • %s" % [biome_idx + 1, String(b["title"])]
		stage_sub = String(b["subtitle"])
		stage_desc = "%dm Signature Circuit • +%dm Elevation • Live Traffic, Shortcuts & Free-Roam Ready" % [
			int(roundf(approx_total)), int(roundf(cur_y))
		]

	var weather_str := String(b["weather"])
	if is_campaign and stage_in_chap == 10 and weather_str == "clear":
		weather_str = "sunset" if biome_idx < 5 else "rain"

	return {
		"index": stage_id,
		"biome_index": biome_idx,
		"is_campaign": is_campaign,
		"campaign_level": camp_lvl,
		"chapter_index": biome_idx,
		"id": ("camp_%d" % camp_lvl) if is_campaign else String(b["biome_id"]),
		"biome_id": String(b["biome_id"]),
		"name": stage_name,
		"short_biome": String(b["title"]),
		"subtitle": stage_sub,
		"description": stage_desc,
		"difficulty": diff_labels[diff_stars - 1],
		"difficulty_stars": diff_stars,
		"weather": weather_str,
		"tree_style": String(b["tree_style"]),
		"arch_style": String(b.get("arch_style", "alpine")),
		"ambience": String(b.get("ambience", "wind")),
		"music": String(b.get("music", "rush")),
		"is_night": bool(b.get("is_night", false)),
		"is_paved": is_paved,
		"multi_lanes": bool(b.get("multi_lanes", false)),
		"road_tex": String(b.get("road_tex", "asphalt")),
		"rock_tex": String(b.get("rock_tex", "cliff")),
		"ocean_side": ocean_s,
		"has_frozen_lake": has_frozen_lake,
		"center_line_color": b.get("center_line", Color(0.98, 0.78, 0.14)),
		"traffic_density": float(b.get("traffic_density", 0.6)) * (lerpf(0.65, 1.15, diff) if is_campaign else 1.0),
		"surface_summary": "%dm • %s • +%dm" % [
			int(roundf(approx_total)), "Asphalt Highway" if is_paved else "Off-Road Rally", int(roundf(cur_y))
		],
		"par_time_sec": par_time,
		"completion_reward": 800 + camp_lvl * 150,
		"seed": int(rng.seed),
		"base_road_width": base_width,
		"min_road_width": min_width,
		"road_roughness": (0.022 if is_paved else 0.085) * lerpf(0.85, 1.20, diff),
		"cliff_intensity": 0.65 if biome_idx in [0, 6, 8] else 0.36,
		"tree_density": 1.18 if biome_idx == 4 else (0.35 if biome_idx in [3, 6, 9] else 0.92),
		"coin_clusters": clampi(12 + int(diff * 10.0), 12, 22),
		"checkpoint_fractions": cp_fracs,
		"waypoints": waypoints,
		"bridge_zones": bridge_zones,
		"tunnel_zones": tunnel_zones,
		"shortcut_zones": shortcut_zones,
		"obstacle_zones": obstacle_zones,
		"water_zones": water_zones,
		"mud_zones": mud_zones,
		"narrow_zones": narrow_zones,
		"rock_zones": rock_zones,
		"environment": (b["env"] as Dictionary).duplicate(true),
	}
