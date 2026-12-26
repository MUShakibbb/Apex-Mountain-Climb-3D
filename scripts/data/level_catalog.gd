class_name LevelCatalog
extends RefCounted

# v3.0 Master World & 100-Level Progressive Campaign Generator:
# - 10 Distinct Open-Biome Map Types (stage_id 0..9)
# - 100 Progressive 3-Star Campaign Levels (Levels 1..100 => stage_id 100..199), organized across
#   10 World Chapters × 10 Stages, each smoothly & deterministically harder than the one before!
# - Every single stage features a flat launch paddock, clear obstacle-free racing lanes,
#   real 3D Suspension/Arch Bridges over river gorges, crystal 3D river fords, and dynamic weather.

const BIOMES := [
	{
		"biome_id": "emerald_valley",
		"title": "Emerald River Valley",
		"chapter_name": "Chapter 1 • Emerald Valley",
		"subtitle": "Alpine Sun • Suspension Bridges & Crystal Rivers",
		"weather": "clear",
		"tree_style": "pine",
		"bridge_color": Color(0.76, 0.46, 0.18),
		"env": {
			"sky_top": Color(0.12, 0.44, 0.84),
			"sky_horizon": Color(0.66, 0.85, 0.97),
			"ground_horizon": Color(0.28, 0.38, 0.32),
			"sun_color": Color(1.0, 0.97, 0.90),
			"sun_energy": 1.32,
			"sun_pitch_deg": -46.0,
			"sun_yaw_deg": 35.0,
			"fog_color": Color(0.66, 0.82, 0.94),
			"fog_density": 0.0010,
			"snow_height": 195.0,
			"grass_tint": Color(0.18, 0.48, 0.18),
			"rock_tint": Color(0.44, 0.43, 0.40),
			"road_tint": Color(0.44, 0.38, 0.31),
			"water_shallow": Color(0.10, 0.68, 0.78),
			"water_deep": Color(0.03, 0.28, 0.50),
		}
	},
	{
		"biome_id": "desert_oasis",
		"title": "Red-Rock Desert Oasis",
		"chapter_name": "Chapter 2 • Red-Rock Oasis",
		"subtitle": "Sandstone Mesas • Canyon Bridges & Oasis Lakes",
		"weather": "clear",
		"tree_style": "palm",
		"bridge_color": Color(0.84, 0.34, 0.16),
		"env": {
			"sky_top": Color(0.10, 0.38, 0.82),
			"sky_horizon": Color(0.92, 0.76, 0.54),
			"ground_horizon": Color(0.54, 0.34, 0.22),
			"sun_color": Color(1.0, 0.92, 0.76),
			"sun_energy": 1.40,
			"sun_pitch_deg": -50.0,
			"sun_yaw_deg": -32.0,
			"fog_color": Color(0.88, 0.72, 0.52),
			"fog_density": 0.0011,
			"snow_height": 420.0,
			"grass_tint": Color(0.56, 0.48, 0.22),
			"rock_tint": Color(0.72, 0.36, 0.20),
			"road_tint": Color(0.62, 0.42, 0.26),
			"water_shallow": Color(0.08, 0.74, 0.74),
			"water_deep": Color(0.02, 0.36, 0.48),
		}
	},
	{
		"biome_id": "sakura_pass",
		"title": "Sakura Highland Pass",
		"chapter_name": "Chapter 3 • Sakura Highlands",
		"subtitle": "Cherry Blossom Ridges • Crimson Torii Bridges",
		"weather": "clear",
		"tree_style": "sakura",
		"bridge_color": Color(0.86, 0.16, 0.20),
		"env": {
			"sky_top": Color(0.22, 0.46, 0.84),
			"sky_horizon": Color(0.94, 0.82, 0.90),
			"ground_horizon": Color(0.42, 0.38, 0.44),
			"sun_color": Color(1.0, 0.94, 0.92),
			"sun_energy": 1.30,
			"sun_pitch_deg": -42.0,
			"sun_yaw_deg": 44.0,
			"fog_color": Color(0.90, 0.80, 0.88),
			"fog_density": 0.0011,
			"snow_height": 230.0,
			"grass_tint": Color(0.26, 0.52, 0.26),
			"rock_tint": Color(0.48, 0.46, 0.50),
			"road_tint": Color(0.38, 0.36, 0.38),
			"water_shallow": Color(0.18, 0.72, 0.86),
			"water_deep": Color(0.06, 0.34, 0.58),
		}
	},
	{
		"biome_id": "autumn_ridge",
		"title": "Autumn Maple Highlands",
		"chapter_name": "Chapter 4 • Autumn Maple Ridge",
		"subtitle": "Golden Maple Forests • Timber Canyon Bridges",
		"weather": "sunset",
		"tree_style": "autumn",
		"bridge_color": Color(0.68, 0.36, 0.14),
		"env": {
			"sky_top": Color(0.16, 0.34, 0.68),
			"sky_horizon": Color(0.96, 0.70, 0.42),
			"ground_horizon": Color(0.44, 0.28, 0.18),
			"sun_color": Color(1.0, 0.84, 0.58),
			"sun_energy": 1.34,
			"sun_pitch_deg": -32.0,
			"sun_yaw_deg": 48.0,
			"fog_color": Color(0.88, 0.66, 0.44),
			"fog_density": 0.0012,
			"snow_height": 260.0,
			"grass_tint": Color(0.64, 0.42, 0.14),
			"rock_tint": Color(0.48, 0.40, 0.34),
			"road_tint": Color(0.42, 0.34, 0.26),
			"water_shallow": Color(0.14, 0.62, 0.70),
			"water_deep": Color(0.05, 0.26, 0.42),
		}
	},
	{
		"biome_id": "granite_gorge",
		"title": "Thunder Granite Gorge",
		"chapter_name": "Chapter 5 • Granite Gorge",
		"subtitle": "Mountain Rainshowers • Steel Arch Bridges & Rapids",
		"weather": "rain",
		"tree_style": "pine",
		"bridge_color": Color(0.24, 0.54, 0.82),
		"env": {
			"sky_top": Color(0.18, 0.26, 0.38),
			"sky_horizon": Color(0.50, 0.58, 0.66),
			"ground_horizon": Color(0.26, 0.30, 0.34),
			"sun_color": Color(0.86, 0.90, 0.96),
			"sun_energy": 1.08,
			"sun_pitch_deg": -48.0,
			"sun_yaw_deg": -28.0,
			"fog_color": Color(0.48, 0.56, 0.64),
			"fog_density": 0.0018,
			"snow_height": 220.0,
			"grass_tint": Color(0.22, 0.40, 0.22),
			"rock_tint": Color(0.44, 0.45, 0.48),
			"road_tint": Color(0.36, 0.36, 0.38),
			"water_shallow": Color(0.14, 0.56, 0.66),
			"water_deep": Color(0.05, 0.24, 0.38),
		}
	},
	{
		"biome_id": "sunset_waterfall",
		"title": "Sunset Waterfall Ridge",
		"chapter_name": "Chapter 6 • Waterfall Ridge",
		"subtitle": "Golden Sunset • Twin Waterfalls & High Sky-Bridges",
		"weather": "sunset",
		"tree_style": "pine",
		"bridge_color": Color(0.92, 0.58, 0.14),
		"env": {
			"sky_top": Color(0.16, 0.18, 0.46),
			"sky_horizon": Color(0.98, 0.52, 0.24),
			"ground_horizon": Color(0.36, 0.22, 0.18),
			"sun_color": Color(1.0, 0.74, 0.44),
			"sun_energy": 1.38,
			"sun_pitch_deg": -23.0,
			"sun_yaw_deg": 56.0,
			"fog_color": Color(0.86, 0.54, 0.34),
			"fog_density": 0.0014,
			"snow_height": 260.0,
			"grass_tint": Color(0.32, 0.40, 0.18),
			"rock_tint": Color(0.56, 0.40, 0.30),
			"road_tint": Color(0.48, 0.36, 0.28),
			"water_shallow": Color(0.16, 0.68, 0.72),
			"water_deep": Color(0.06, 0.30, 0.46),
		}
	},
	{
		"biome_id": "sundarbans_monsoon",
		"title": "Sundarbans Monsoon Delta",
		"chapter_name": "Chapter 7 • Monsoon Delta",
		"subtitle": "Thunder & Lightning • Padma Truss Bridges & Flooded Rivers",
		"weather": "storm",
		"tree_style": "tropical",
		"bridge_color": Color(0.72, 0.76, 0.80),
		"env": {
			"sky_top": Color(0.08, 0.12, 0.20),
			"sky_horizon": Color(0.28, 0.36, 0.44),
			"ground_horizon": Color(0.14, 0.20, 0.20),
			"sun_color": Color(0.78, 0.86, 0.96),
			"sun_energy": 0.88,
			"sun_pitch_deg": -48.0,
			"sun_yaw_deg": 18.0,
			"fog_color": Color(0.26, 0.32, 0.38),
			"fog_density": 0.0024,
			"snow_height": 400.0,
			"grass_tint": Color(0.14, 0.42, 0.20),
			"rock_tint": Color(0.32, 0.35, 0.34),
			"road_tint": Color(0.34, 0.30, 0.26),
			"water_shallow": Color(0.14, 0.48, 0.46),
			"water_deep": Color(0.06, 0.22, 0.26),
		}
	},
	{
		"biome_id": "volcanic_peak",
		"title": "Volcanic Obsidian Peak",
		"chapter_name": "Chapter 8 • Volcanic Peak",
		"subtitle": "Crimson Dusk • Basalt Cliffs & Thermal Crater Bridges",
		"weather": "sunset",
		"tree_style": "charred",
		"bridge_color": Color(0.90, 0.26, 0.12),
		"env": {
			"sky_top": Color(0.12, 0.08, 0.16),
			"sky_horizon": Color(0.88, 0.30, 0.14),
			"ground_horizon": Color(0.22, 0.12, 0.10),
			"sun_color": Color(1.0, 0.60, 0.34),
			"sun_energy": 1.28,
			"sun_pitch_deg": -26.0,
			"sun_yaw_deg": -42.0,
			"fog_color": Color(0.52, 0.24, 0.18),
			"fog_density": 0.0016,
			"snow_height": 450.0,
			"grass_tint": Color(0.24, 0.22, 0.18),
			"rock_tint": Color(0.20, 0.19, 0.21),
			"road_tint": Color(0.26, 0.25, 0.27),
			"water_shallow": Color(0.14, 0.64, 0.72),
			"water_deep": Color(0.05, 0.28, 0.40),
		}
	},
	{
		"biome_id": "arctic_fjord",
		"title": "Arctic Glacier Fjord",
		"chapter_name": "Chapter 9 • Arctic Fjord",
		"subtitle": "Snow Flurries • Glacial Rivers & Cable-Stayed Bridges",
		"weather": "snow",
		"tree_style": "snow_pine",
		"bridge_color": Color(0.20, 0.68, 0.94),
		"env": {
			"sky_top": Color(0.16, 0.36, 0.64),
			"sky_horizon": Color(0.76, 0.88, 0.96),
			"ground_horizon": Color(0.54, 0.64, 0.74),
			"sun_color": Color(0.96, 0.98, 1.0),
			"sun_energy": 1.28,
			"sun_pitch_deg": -36.0,
			"sun_yaw_deg": -44.0,
			"fog_color": Color(0.76, 0.86, 0.95),
			"fog_density": 0.0016,
			"snow_height": 65.0,
			"grass_tint": Color(0.32, 0.46, 0.42),
			"rock_tint": Color(0.42, 0.48, 0.56),
			"road_tint": Color(0.42, 0.44, 0.48),
			"water_shallow": Color(0.20, 0.78, 0.94),
			"water_deep": Color(0.05, 0.38, 0.66),
		}
	},
	{
		"biome_id": "himalayan_summit",
		"title": "Himalayan Blizzard Summit",
		"chapter_name": "Chapter 10 • Himalayan Summit",
		"subtitle": "Extreme Blizzard • Sky-High Bridges & 8,000m Peaks",
		"weather": "snow",
		"tree_style": "snow_pine",
		"bridge_color": Color(0.96, 0.74, 0.16),
		"env": {
			"sky_top": Color(0.10, 0.24, 0.50),
			"sky_horizon": Color(0.72, 0.82, 0.94),
			"ground_horizon": Color(0.52, 0.58, 0.68),
			"sun_color": Color(0.96, 0.97, 1.0),
			"sun_energy": 1.30,
			"sun_pitch_deg": -38.0,
			"sun_yaw_deg": 38.0,
			"fog_color": Color(0.74, 0.82, 0.92),
			"fog_density": 0.0020,
			"snow_height": 32.0,
			"grass_tint": Color(0.36, 0.44, 0.44),
			"rock_tint": Color(0.36, 0.40, 0.48),
			"road_tint": Color(0.40, 0.41, 0.44),
			"water_shallow": Color(0.24, 0.80, 0.96),
			"water_deep": Color(0.06, 0.36, 0.64),
		}
	}
]


# Returns the 10 Free-Play World Map Biomes (stage_id 0..9)
static func get_all_levels() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for b_idx in range(BIOMES.size()):
		out.append(_generate_stage_spec(b_idx, b_idx, 0, float(b_idx) / 9.0, false))
	return out


# Unified stage getter:
# - stage_id 0..9     => 10 Signature World Map Biomes
# - stage_id 100..199 => Campaign Level 1..100 (each progressively harder than the previous!)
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

	# Smoothly & monotonically increasing length, climb, switchback sweep, rivers & bridges from Level 1 -> 100!
	var total_z := lerpf(470.0, 1360.0, diff) if is_campaign else lerpf(620.0, 980.0, diff)
	var total_climb := lerpf(36.0, 255.0, pow(diff, 1.08)) if is_campaign else lerpf(65.0, 175.0, diff)
	var base_width := lerpf(18.2, 14.4, diff * 0.85)
	var min_width := lerpf(15.2, 11.8, diff * 0.85)
	var seg_count := clampi(int(round(total_z / 64.0)), 8, 20)
	var seg_dz := total_z / float(seg_count)

	# Decide 3D Bridge spans & 3D River crossings along non-overlapping interior segments
	var bridge_zones: Array[Dictionary] = []
	var water_zones: Array[Dictionary] = []
	var mud_zones: Array[Dictionary] = []
	var narrow_zones: Array[Dictionary] = []
	var rock_zones: Array[Dictionary] = []

	# Bridge 1 around 32%-38% of track, optional Bridge 2 around 70%-76% on higher stages!
	var bridge_1_seg := maxi(2, int(round(float(seg_count) * 0.34)))
	var bridge_2_seg := maxi(bridge_1_seg + 3, int(round(float(seg_count) * 0.72))) if (seg_count >= 10 and (diff > 0.22 or not is_campaign)) else -99

	# River Ford 1 around 52%-58% of track, optional River Ford 2 around 18%-23% on medium/hard stages!
	var ford_1_seg := clampi(int(round(float(seg_count) * 0.54)), 3, seg_count - 2)
	if abs(ford_1_seg - bridge_1_seg) <= 1:
		ford_1_seg = mini(seg_count - 2, bridge_1_seg + 2)
	if abs(ford_1_seg - bridge_2_seg) <= 1:
		ford_1_seg = maxi(3, bridge_2_seg - 2)

	var ford_2_seg := 2 if (diff > 0.42 and bridge_1_seg >= 4) else -99

	# Build smooth, drivable 3D spline waypoints with a LEVEL STARTING PADDOCK (0..34m at y=0.0!)
	var waypoints: Array[Vector3] = [
		Vector3(0.0, 0.0, 0.0),
		Vector3(0.0, 0.0, 32.0), # 100% flat launch paddock — zero rollback on start!
	]

	var cur_x := 0.0
	var cur_y := 0.0
	var lateral_amp := lerpf(16.0, 44.0, diff)
	var freq := 0.62 + float((camp_lvl if is_campaign else biome_idx) % 4) * 0.11

	for s in range(1, seg_count + 1):
		var z := 32.0 + float(s) * seg_dz
		var frac := float(s) / float(seg_count)
		var target_x := sin(float(s) * freq + float(biome_idx) * 0.9) * lateral_amp
		# Keep bridge & river crossing segments straighter for clean high-speed approaches!
		if s == bridge_1_seg or s == bridge_2_seg or s == ford_1_seg or s == ford_2_seg:
			target_x = lerpf(cur_x, target_x, 0.35)
		cur_x = target_x

		var dy := (total_climb / float(seg_count)) * lerpf(0.75, 1.22, sin(frac * PI))
		# River ford dips slightly into a natural valley basin; bridge stays level across the gorge!
		if s == ford_1_seg or s == ford_2_seg:
			dy = -1.6
		elif s == bridge_1_seg or s == bridge_2_seg or s == seg_count:
			dy = maxf(0.4, dy * 0.25)
		# Strictly clamp grade so every car climbs smoothly without stalling!
		dy = clampf(dy, -4.0, seg_dz * 0.34)
		cur_y = maxf(0.0, cur_y + dy)
		waypoints.append(Vector3(cur_x, cur_y, z))

	# Normalize feature normalized `t` positions accurately against total Z span
	var approx_total := 32.0 + total_z
	for b_seg in [bridge_1_seg, bridge_2_seg]:
		if b_seg < 0:
			continue
		var center_t := clampf((32.0 + (float(b_seg) - 0.15) * seg_dz) / approx_total, 0.16, 0.86)
		var half_span_t := clampf(21.0 / approx_total, 0.022, 0.045)
		bridge_zones.append({
			"start": center_t - half_span_t,
			"end": center_t + half_span_t,
			"gorge_depth": lerpf(2.4, 3.8, diff),
			"bridge_color": b["bridge_color"],
			"waterfall": true,
			"flow_side": 1.0 if (b_seg % 2 == 0) else -1.0,
		})

	for f_seg in [ford_1_seg, ford_2_seg]:
		if f_seg < 0:
			continue
		var center_t := clampf((32.0 + float(f_seg) * seg_dz) / approx_total, 0.14, 0.88)
		var half_w_t := clampf(25.0 / approx_total, 0.025, 0.048)
		var w_depth := lerpf(0.38, 0.66, diff)
		var f_spd := lerpf(1.4, 3.1, diff)
		water_zones.append({
			"start": center_t - half_w_t,
			"end": center_t + half_w_t,
			"depth": w_depth,
			"flow_speed": f_spd,
			"flow_side": -1.0 if (f_seg % 2 == 0) else 1.0,
			"waterfall": (f_seg == ford_1_seg),
		})
		mud_zones.append({
			"start": center_t + half_w_t,
			"end": minf(0.92, center_t + half_w_t + 0.04),
			"grip_mult": lerpf(0.80, 0.64, diff),
			"drag": lerpf(0.9, 1.5, diff),
		})

	# Cliff guardrail / banked scenic curve zones
	narrow_zones.append({
		"start": 0.60,
		"end": 0.78,
		"width_mult": lerpf(0.92, 0.82, diff),
		"camber_deg": lerpf(1.2, 2.6, diff) * (1.0 if (camp_lvl % 2 == 0) else -1.0),
		"cliff_side": 1 if (camp_lvl % 2 == 0) else -1,
	})
	if diff > 0.35:
		narrow_zones.append({
			"start": 0.80,
			"end": 0.92,
			"width_mult": lerpf(0.90, 0.80, diff),
			"camber_deg": -lerpf(1.4, 2.5, diff),
			"cliff_side": 0,
		})

	# Roadside verge boulders ONLY (central racing highway stays 100% clear!)
	rock_zones.append({
		"start": 0.22,
		"end": 0.88,
		"count": int(lerpf(6.0, 14.0, diff)),
		"scale": lerpf(0.65, 0.90, diff),
	})

	# Checkpoints every ~25% (or ~20% on longer stages)
	var cp_fracs: Array = [0.28, 0.56, 0.82] if total_z < 850.0 else [0.22, 0.44, 0.66, 0.84]

	# Fair, progressive 3-Star Par Time calibrated to track length & climb
	var avg_target_mps := lerpf(14.5, 20.5, diff)
	var par_time: float = roundf((approx_total / avg_target_mps) + total_climb * 0.08 + 14.0)

	var diff_stars := clampi(1 + int(floor(diff * 4.99)), 1, 5)
	var diff_labels := ["Rookie", "Skilled", "Pro", "Expert", "Master Legend"]
	var stage_name := ""
	var stage_sub := ""
	var stage_desc := ""

	if is_campaign:
		stage_name = "LEVEL %d • %s" % [camp_lvl, String(b["title"])]
		stage_sub = "Ch.%d Stage %d/10  •  %s" % [biome_idx + 1, stage_in_chap, String(b["subtitle"])]
		stage_desc = "%dm Clear Mountain Highway • +%dm Climb • %d 3D Bridge%s • 3★ Target %.0fs" % [
			int(round(approx_total)), int(round(cur_y)), bridge_zones.size(), "s" if bridge_zones.size() != 1 else "", par_time
		]
	else:
		stage_name = "MAP %d • %s" % [biome_idx + 1, String(b["title"])]
		stage_sub = String(b["subtitle"])
		stage_desc = "Open World Biome Map • %dm Clear Highway • %d Suspension Bridge%s & River Crossings" % [
			int(round(approx_total)), bridge_zones.size(), "s" if bridge_zones.size() != 1 else ""
		]

	# Weather escalates naturally on late-chapter finale stages too!
	var weather_str := String(b["weather"])
	if is_campaign and stage_in_chap == 10 and weather_str == "clear":
		weather_str = "sunset" if biome_idx < 4 else "rain"

	return {
		"index": stage_id,
		"is_campaign": is_campaign,
		"campaign_level": camp_lvl,
		"chapter_index": biome_idx,
		"id": ("camp_%d" % camp_lvl) if is_campaign else String(b["biome_id"]),
		"name": stage_name,
		"short_biome": String(b["title"]),
		"subtitle": stage_sub,
		"description": stage_desc,
		"difficulty": diff_labels[diff_stars - 1],
		"difficulty_stars": diff_stars,
		"weather": weather_str,
		"tree_style": String(b["tree_style"]),
		"surface_summary": "%dm Road • +%dm Alt • %d Bridge%s" % [
			int(round(approx_total)), int(round(cur_y)), bridge_zones.size(), "s" if bridge_zones.size() != 1 else ""
		],
		"par_time_sec": par_time,
		"completion_reward": 500 + camp_lvl * 120,
		"seed": int(rng.seed),
		"base_road_width": base_width,
		"min_road_width": min_width,
		"road_roughness": lerpf(0.05, 0.12, diff),
		"cliff_intensity": lerpf(0.28, 0.88, diff),
		"tree_density": 0.85,
		"coin_clusters": clampi(10 + int(diff * 12.0), 10, 22),
		"checkpoint_fractions": cp_fracs,
		"waypoints": waypoints,
		"bridge_zones": bridge_zones,
		"water_zones": water_zones,
		"mud_zones": mud_zones,
		"narrow_zones": narrow_zones,
		"rock_zones": rock_zones,
		"environment": (b["env"] as Dictionary).duplicate(true),
	}
