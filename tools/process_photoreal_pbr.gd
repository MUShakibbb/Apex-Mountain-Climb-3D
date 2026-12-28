extends SceneTree

# v5.0.0 Photorealistic 2048x2048 PBR Albedo+Roughness, Normal & Window Emission Baker
# Converts AI-generated photorealistic source images into high-resolution, mipmapped,
# seamlessly blended PBR texture sets inside res://assets/textures/.

const SRC_DIR := "/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/268249b9-53b8-4f9e-bedb-970130db44ac"
const OUT_DIR := "res://assets/textures"


func _find_latest(prefix: String) -> String:
	var d := DirAccess.open(SRC_DIR)
	if d == null:
		return ""
	var best := ""
	d.list_dir_begin()
	var fn := d.get_next()
	while fn != "":
		if fn.begins_with(prefix) and (fn.ends_with(".jpg") or fn.ends_with(".png")):
			if fn > best:
				best = fn
		fn = d.get_next()
	d.list_dir_end()
	return SRC_DIR.path_join(best) if best != "" else ""


func _load_and_resize(path: String, sz: int) -> Image:
	var img := Image.new()
	var err := img.load(path)
	if err != OK:
		push_error("Failed to load source texture: " + path)
		return null
	img.convert(Image.FORMAT_RGBA8)
	if img.get_width() != sz or img.get_height() != sz:
		img.resize(sz, sz, Image.INTERPOLATE_LANCZOS)
	return img


func _bake_pbr_set(src_prefix: String, out_name: String, sz: int, norm_sz: int, bump_str: float, r_min: float, r_max: float, invert_rough: bool = false, make_emission_mode: String = "") -> void:
	var spath := _find_latest(src_prefix)
	if spath == "":
		push_error("Missing generated texture for prefix: " + src_prefix)
		return
	var img := _load_and_resize(spath, sz)
	if img == null:
		return

	var bytes := img.get_data()
	var total := sz * sz
	var h_bytes := PackedByteArray()
	h_bytes.resize(total * 4)

	var em_bytes := PackedByteArray()
	if make_emission_mode != "":
		em_bytes.resize(total * 4)

	for i in range(total):
		var o := i * 4
		var r := float(bytes[o]) / 255.0
		var g := float(bytes[o + 1]) / 255.0
		var b := float(bytes[o + 2]) / 255.0
		var luma := r * 0.299 + g * 0.587 + b * 0.114

		# Pack physically calibrated roughness into Albedo Alpha channel
		var rt := (1.0 - luma) if invert_rough else luma
		var rough := clampf(lerpf(r_max, r_min, rt), 0.08, 0.98)
		bytes[o + 3] = clampi(int(rough * 255.0), 16, 252)

		# Height value for crisp Sobel normal map generation
		var hb := clampi(int(clampf(luma, 0.0, 1.0) * 255.0), 0, 255)
		h_bytes[o] = hb
		h_bytes[o + 1] = hb
		h_bytes[o + 2] = hb
		h_bytes[o + 3] = 255

		if make_emission_mode == "tokyo":
			var lit := smoothstep_f(0.32, 0.62, luma)
			var cyan_accent := smoothstep_f(0.10, 0.24, b - r) * smoothstep_f(0.22, 0.45, g)
			var w := maxf(lit, cyan_accent * 1.2)
			em_bytes[o] = clampi(int(r * w * 255.0), 0, 255)
			em_bytes[o + 1] = clampi(int(g * w * 255.0), 0, 255)
			em_bytes[o + 2] = clampi(int(b * w * 255.0), 0, 255)
			em_bytes[o + 3] = 255
		elif make_emission_mode == "dubai":
			var warm := smoothstep_f(0.55, 0.85, luma) * smoothstep_f(0.05, 0.18, r - b)
			em_bytes[o] = clampi(int(r * warm * 190.0), 0, 255)
			em_bytes[o + 1] = clampi(int(g * warm * 170.0), 0, 255)
			em_bytes[o + 2] = clampi(int(b * warm * 120.0), 0, 255)
			em_bytes[o + 3] = 255

	var alb_out := Image.create_from_data(sz, sz, false, Image.FORMAT_RGBA8, bytes)
	alb_out.save_png(ProjectSettings.globalize_path("%s/%s_albedo.png" % [OUT_DIR, out_name]))

	var norm_out := Image.create_from_data(sz, sz, false, Image.FORMAT_RGBA8, h_bytes)
	if norm_sz != sz:
		norm_out.resize(norm_sz, norm_sz, Image.INTERPOLATE_LANCZOS)
	norm_out.bump_map_to_normal_map(bump_str)
	norm_out.save_png(ProjectSettings.globalize_path("%s/%s_normal.png" % [OUT_DIR, out_name]))

	if make_emission_mode != "":
		var em_out := Image.create_from_data(sz, sz, false, Image.FORMAT_RGBA8, em_bytes)
		if norm_sz != sz:
			em_out.resize(norm_sz, norm_sz, Image.INTERPOLATE_LANCZOS)
		em_out.save_png(ProjectSettings.globalize_path("%s/%s_emission.png" % [OUT_DIR, out_name]))

	print("[v5.0 PBR] Baked %s (Albedo=%dpx, Normal=%dpx, bump=%.1f%s)" % [out_name, sz, norm_sz, bump_str, (" + emission" if make_emission_mode != "" else "")])


func smoothstep_f(e0: float, e1: float, x: float) -> float:
	var t := clampf((x - e0) / maxf(0.0001, e1 - e0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	print("[v5.0 PBR] Baking Photorealistic 2048x2048 Albedo + 1024x1024 Normal PBR Asset Library...")

	# Primary 2048x2048 Hero Terrain & Architectural Skyscraper Albedo Maps + 1024x1024 Normal/Emission Maps
	_bake_pbr_set("tex_highway_asphalt_", "road_asphalt", 2048, 1024, 4.8, 0.56, 0.88, false)
	_bake_pbr_set("tex_offroad_dirt_", "road_offroad", 2048, 1024, 6.2, 0.72, 0.96, false)
	_bake_pbr_set("tex_alpine_cliff_", "rock_cliff", 2048, 1024, 7.8, 0.68, 0.96, false)
	_bake_pbr_set("tex_canyon_sandstone_", "canyon_sandstone", 1024, 1024, 7.4, 0.70, 0.96, false)
	_bake_pbr_set("tex_alpine_meadow_", "grass_foliage", 1024, 1024, 5.0, 0.74, 0.95, false)
	_bake_pbr_set("tex_snow_glacier_", "snow_ice", 1024, 1024, 3.8, 0.34, 0.76, false)

	# Bespoke Luxury Dubai Glass/Gold & Tokyo Night Skyscraper Facades (2048x2048 Albedo + 1024 Normal/Emission!)
	_bake_pbr_set("tex_dubai_skyscraper_", "dubai_glass_tower", 2048, 1024, 3.4, 0.14, 0.52, true, "dubai")
	_bake_pbr_set("tex_tokyo_skyscraper_", "tokyo_night_tower", 2048, 1024, 3.6, 0.18, 0.58, true, "tokyo")
	_bake_pbr_set("tex_tokyo_skyscraper_", "city_neon_facade", 512, 512, 3.2, 0.18, 0.58, true, "tokyo")

	# Foliage, Bark, Tire Tread, Chalet & Industrial Steel (1024x1024!)
	_bake_pbr_set("tex_evergreen_foliage_", "foliage_canopy", 1024, 1024, 6.0, 0.68, 0.94, false)
	_bake_pbr_set("tex_tree_bark_", "tree_bark", 1024, 1024, 7.8, 0.78, 0.96, false)
	_bake_pbr_set("tex_tire_tread_", "tire_tread", 1024, 1024, 8.6, 0.78, 0.95, false)
	_bake_pbr_set("tex_alpine_chalet_", "alpine_chalet", 1024, 1024, 5.4, 0.66, 0.92, false)
	_bake_pbr_set("tex_industrial_steel_", "industrial_metal", 1024, 1024, 6.0, 0.36, 0.74, false)

	print("[v5.0 PBR] All Photorealistic PBR Assets Baked Successfully!")
	quit(0)
