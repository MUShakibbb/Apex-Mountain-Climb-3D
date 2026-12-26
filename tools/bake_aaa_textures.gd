extends SceneTree

# High-Resolution 1024x1024 Seamless PBR Texture & Normal Map Baker (v4.0 AAA Overhaul)
# Uses Godot 4.8 native C++ FastNoiseLite.get_seamless_image() and Image.bump_map_to_normal_map()
# to generate genuine tileable Albedo, Normal, Roughness, and Emission textures.

const TEX_DIR := "res://assets/textures"
const SZ := 1024


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEX_DIR))
	print("[AAA Baker] Generating 1024x1024 seamless PBR texture library...")

	_bake_asphalt_road()
	_bake_offroad_dirt()
	_bake_cliff_rock()
	_bake_canyon_sandstone()
	_bake_grass_foliage()
	_bake_snow_ice()
	_bake_water_normals_and_foam()
	_bake_city_neon_facade()
	_bake_industrial_metal()
	_bake_cockpit_carbon()

	print("[AAA Baker] All 1024x1024 PBR textures generated successfully!")
	quit(0)


func _make_noise(seed_val: int, ntype: FastNoiseLite.NoiseType, freq: float, octaves: int = 4, gain: float = 0.52) -> FastNoiseLite:
	var fn := FastNoiseLite.new()
	fn.seed = seed_val
	fn.noise_type = ntype
	fn.frequency = freq
	fn.fractal_type = FastNoiseLite.FRACTAL_FBM
	fn.fractal_octaves = octaves
	fn.fractal_gain = gain
	return fn


func _save_pair(base_name: String, albedo: Image, height_img: Image, bump_strength: float) -> void:
	var albedo_path := "%s/%s_albedo.png" % [TEX_DIR, base_name]
	var normal_path := "%s/%s_normal.png" % [TEX_DIR, base_name]
	albedo.save_png(ProjectSettings.globalize_path(albedo_path))
	var norm := height_img.duplicate() as Image
	norm.bump_map_to_normal_map(bump_strength)
	norm.save_png(ProjectSettings.globalize_path(normal_path))
	print("  -> Saved %s (+ normal)" % base_name)


func _compose_pbr(n_macro: Image, n_fine: Image, n_cell: Image, c_dark: Color, c_mid: Color, c_light: Color, streak_axis: int = 0) -> Array[Image]:
	var b_mac := n_macro.get_data()
	var b_fin := n_fine.get_data()
	var b_cel := n_cell.get_data()

	var alb_bytes := PackedByteArray()
	alb_bytes.resize(SZ * SZ * 4)
	var h_bytes := PackedByteArray()
	h_bytes.resize(SZ * SZ * 4)

	var total := SZ * SZ
	for idx in range(total):
		var vm := float(b_mac[idx]) / 255.0
		var vf := float(b_fin[idx]) / 255.0
		var vc := float(b_cel[idx]) / 255.0

		var streak := 0.0
		if streak_axis == 1:
			var y := idx / SZ
			streak = 0.5 + 0.5 * sin(float(y) * 0.11 + vm * 4.2)
		elif streak_axis == 2:
			var x := idx % SZ
			streak = 0.5 + 0.5 * sin(float(x) * 0.06 + vm * 2.0)

		var h := clampf(vm * 0.42 + vf * 0.36 + vc * 0.22 + streak * 0.12, 0.0, 1.0)
		var col: Color
		if h < 0.5:
			col = c_dark.lerp(c_mid, h * 2.0)
		else:
			col = c_mid.lerp(c_light, (h - 0.5) * 2.0)

		var o := idx * 4
		alb_bytes[o] = clampi(int(col.r * 255.0), 0, 255)
		alb_bytes[o + 1] = clampi(int(col.g * 255.0), 0, 255)
		alb_bytes[o + 2] = clampi(int(col.b * 255.0), 0, 255)
		# Store roughness in Alpha channel so 1 texture fetch provides Albedo + Roughness!
		var rough := clampi(int((0.92 - h * 0.34) * 255.0), 35, 250)
		alb_bytes[o + 3] = rough

		var hb := clampi(int(h * 255.0), 0, 255)
		h_bytes[o] = hb
		h_bytes[o + 1] = hb
		h_bytes[o + 2] = hb
		h_bytes[o + 3] = 255

	var alb_img := Image.create_from_data(SZ, SZ, false, Image.FORMAT_RGBA8, alb_bytes)
	var h_img := Image.create_from_data(SZ, SZ, false, Image.FORMAT_RGBA8, h_bytes)
	return [alb_img, h_img]


func _bake_asphalt_road() -> void:
	var n1 := _make_noise(101, FastNoiseLite.TYPE_PERLIN, 0.025, 4).get_seamless_image(SZ, SZ, false, false, 0.12)
	var n2 := _make_noise(102, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.16, 4).get_seamless_image(SZ, SZ, false, false, 0.12)
	var n3 := _make_noise(103, FastNoiseLite.TYPE_CELLULAR, 0.22, 2).get_seamless_image(SZ, SZ, false, false, 0.12)
	var pair := _compose_pbr(n1, n2, n3, Color(0.13, 0.14, 0.16), Color(0.22, 0.23, 0.26), Color(0.35, 0.36, 0.39), 2)
	_save_pair("road_asphalt", pair[0], pair[1], 3.8)


func _bake_offroad_dirt() -> void:
	var n1 := _make_noise(201, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.018, 4).get_seamless_image(SZ, SZ, false, false, 0.15)
	var n2 := _make_noise(202, FastNoiseLite.TYPE_PERLIN, 0.09, 4).get_seamless_image(SZ, SZ, false, false, 0.15)
	var n3 := _make_noise(203, FastNoiseLite.TYPE_CELLULAR, 0.14, 3).get_seamless_image(SZ, SZ, false, false, 0.15)
	var pair := _compose_pbr(n1, n2, n3, Color(0.26, 0.18, 0.11), Color(0.46, 0.34, 0.22), Color(0.64, 0.50, 0.35), 2)
	_save_pair("road_offroad", pair[0], pair[1], 5.5)


func _bake_cliff_rock() -> void:
	var n1 := _make_noise(301, FastNoiseLite.TYPE_SIMPLEX, 0.016, 5).get_seamless_image(SZ, SZ, false, false, 0.14)
	var n2 := _make_noise(302, FastNoiseLite.TYPE_PERLIN, 0.065, 4).get_seamless_image(SZ, SZ, false, false, 0.14)
	var nc := _make_noise(303, FastNoiseLite.TYPE_CELLULAR, 0.055, 2)
	nc.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	var n3 := nc.get_seamless_image(SZ, SZ, false, false, 0.14)
	var pair := _compose_pbr(n1, n2, n3, Color(0.20, 0.21, 0.23), Color(0.42, 0.43, 0.45), Color(0.66, 0.65, 0.63), 1)
	_save_pair("rock_cliff", pair[0], pair[1], 8.2)


func _bake_canyon_sandstone() -> void:
	var n1 := _make_noise(401, FastNoiseLite.TYPE_PERLIN, 0.014, 4).get_seamless_image(SZ, SZ, false, false, 0.14)
	var n2 := _make_noise(402, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.055, 4).get_seamless_image(SZ, SZ, false, false, 0.14)
	var n3 := _make_noise(403, FastNoiseLite.TYPE_CELLULAR, 0.075, 2).get_seamless_image(SZ, SZ, false, false, 0.14)
	var pair := _compose_pbr(n1, n2, n3, Color(0.44, 0.19, 0.10), Color(0.74, 0.39, 0.21), Color(0.92, 0.64, 0.40), 1)
	_save_pair("canyon_sandstone", pair[0], pair[1], 7.4)


func _bake_grass_foliage() -> void:
	var n1 := _make_noise(501, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.022, 4).get_seamless_image(SZ, SZ, false, false, 0.14)
	var n2 := _make_noise(502, FastNoiseLite.TYPE_PERLIN, 0.14, 4).get_seamless_image(SZ, SZ, false, false, 0.14)
	var n3 := _make_noise(503, FastNoiseLite.TYPE_CELLULAR, 0.18, 2).get_seamless_image(SZ, SZ, false, false, 0.14)
	var pair := _compose_pbr(n1, n2, n3, Color(0.10, 0.28, 0.10), Color(0.22, 0.48, 0.17), Color(0.42, 0.66, 0.24), 0)
	_save_pair("grass_foliage", pair[0], pair[1], 4.6)


func _bake_snow_ice() -> void:
	var n1 := _make_noise(601, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.015, 4).get_seamless_image(SZ, SZ, false, false, 0.14)
	var n2 := _make_noise(602, FastNoiseLite.TYPE_PERLIN, 0.07, 4).get_seamless_image(SZ, SZ, false, false, 0.14)
	var n3 := _make_noise(603, FastNoiseLite.TYPE_CELLULAR, 0.09, 2).get_seamless_image(SZ, SZ, false, false, 0.14)
	var pair := _compose_pbr(n1, n2, n3, Color(0.70, 0.80, 0.92), Color(0.88, 0.93, 0.98), Color(0.98, 0.99, 1.0), 0)
	_save_pair("snow_ice", pair[0], pair[1], 3.4)


func _bake_water_normals_and_foam() -> void:
	var wa1 := _make_noise(701, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.022, 4).get_seamless_image(SZ, SZ, false, false, 0.15)
	var wa2 := _make_noise(702, FastNoiseLite.TYPE_PERLIN, 0.068, 3).get_seamless_image(SZ, SZ, false, false, 0.15)
	var wc := _make_noise(703, FastNoiseLite.TYPE_CELLULAR, 0.045, 2)
	wc.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
	var w_cell := wc.get_seamless_image(SZ, SZ, false, false, 0.15)

	var pair_a := _compose_pbr(wa1, wa2, w_cell, Color(0.1, 0.4, 0.6), Color(0.3, 0.7, 0.9), Color(0.9, 0.98, 1.0), 0)
	var norm_a := pair_a[1].duplicate() as Image
	norm_a.bump_map_to_normal_map(5.2)
	norm_a.save_png(ProjectSettings.globalize_path("%s/water_normal_a.png" % TEX_DIR))

	var wb1 := _make_noise(711, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.036, 4).get_seamless_image(SZ, SZ, false, false, 0.15)
	var wb2 := _make_noise(712, FastNoiseLite.TYPE_PERLIN, 0.095, 3).get_seamless_image(SZ, SZ, false, false, 0.15)
	var pair_b := _compose_pbr(wb1, wb2, w_cell, Color(0.1, 0.4, 0.6), Color(0.3, 0.7, 0.9), Color(0.9, 0.98, 1.0), 0)
	var norm_b := pair_b[1].duplicate() as Image
	norm_b.bump_map_to_normal_map(4.6)
	norm_b.save_png(ProjectSettings.globalize_path("%s/water_normal_b.png" % TEX_DIR))

	# Lacy cellular whitewater shoreline & waterfall foam mask
	var fc := _make_noise(720, FastNoiseLite.TYPE_CELLULAR, 0.065, 3)
	fc.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	var f_img := fc.get_seamless_image(SZ, SZ, false, false, 0.15)
	var f_data := f_img.get_data()
	var foam_rgba := PackedByteArray()
	foam_rgba.resize(SZ * SZ * 4)
	for i in range(SZ * SZ):
		var v := float(f_data[i]) / 255.0
		var web := clampf(1.0 - smoothstep(0.08, 0.52, v), 0.0, 1.0)
		var o := i * 4
		foam_rgba[o] = 246
		foam_rgba[o + 1] = 252
		foam_rgba[o + 2] = 255
		foam_rgba[o + 3] = clampi(int(web * 255.0), 0, 255)
	var foam_out := Image.create_from_data(SZ, SZ, false, Image.FORMAT_RGBA8, foam_rgba)
	foam_out.save_png(ProjectSettings.globalize_path("%s/water_foam_albedo.png" % TEX_DIR))
	print("  -> Saved water_normal_a, water_normal_b, water_foam_albedo")


func _bake_city_neon_facade() -> void:
	# High-rise glass curtain wall + illuminated office windows + vibrant Tokyo/Dubai neon signage bands!
	var alb := PackedByteArray()
	alb.resize(SZ * SZ * 4)
	var emi := PackedByteArray()
	emi.resize(SZ * SZ * 4)
	var hgt := PackedByteArray()
	hgt.resize(SZ * SZ * 4)

	var neon_palette: Array[Color] = [
		Color(0.05, 0.88, 1.0),
		Color(1.0, 0.16, 0.62),
		Color(1.0, 0.72, 0.12),
		Color(0.24, 0.96, 0.54),
	]

	for y in range(SZ):
		var floor_idx := y / 32
		var fy := y % 32
		var is_h_mullion := (fy < 4 or fy >= 29)
		var is_neon_band := (floor_idx == 7 or floor_idx == 19 or floor_idx == 27)
		for x in range(SZ):
			var col_idx := x / 32
			var fx := x % 32
			var is_v_mullion := (fx < 4 or fx >= 29)
			var o := (y * SZ + x) * 4

			if is_h_mullion or is_v_mullion:
				alb[o] = 28; alb[o + 1] = 33; alb[o + 2] = 44; alb[o + 3] = 170
				emi[o] = 0; emi[o + 1] = 0; emi[o + 2] = 0; emi[o + 3] = 255
				hgt[o] = 230; hgt[o + 1] = 230; hgt[o + 2] = 230; hgt[o + 3] = 255
			else:
				var hash_v := ((floor_idx * 73856093) ^ (col_idx * 19349663)) & 0xff
				if is_neon_band and (col_idx % 8 != 0):
					var nc: Color = neon_palette[(floor_idx + col_idx / 4) % neon_palette.size()]
					var pulse := 0.75 + 0.25 * sin(float(fx) * 0.35)
					alb[o] = clampi(int(nc.r * 255.0), 0, 255)
					alb[o + 1] = clampi(int(nc.g * 255.0), 0, 255)
					alb[o + 2] = clampi(int(nc.b * 255.0), 0, 255)
					alb[o + 3] = 60
					emi[o] = clampi(int(nc.r * pulse * 255.0), 0, 255)
					emi[o + 1] = clampi(int(nc.g * pulse * 255.0), 0, 255)
					emi[o + 2] = clampi(int(nc.b * pulse * 255.0), 0, 255)
					emi[o + 3] = 255
				elif hash_v > 105:
					var warm := Color(1.0, 0.88, 0.66).lerp(Color(0.68, 0.90, 1.0), float(hash_v % 50) / 50.0)
					var grad := 0.65 + 0.35 * (float(fy) / 28.0)
					alb[o] = clampi(int(warm.r * grad * 235.0), 0, 255)
					alb[o + 1] = clampi(int(warm.g * grad * 235.0), 0, 255)
					alb[o + 2] = clampi(int(warm.b * grad * 235.0), 0, 255)
					alb[o + 3] = 45
					emi[o] = clampi(int(warm.r * grad * 210.0), 0, 255)
					emi[o + 1] = clampi(int(warm.g * grad * 210.0), 0, 255)
					emi[o + 2] = clampi(int(warm.b * grad * 210.0), 0, 255)
					emi[o + 3] = 255
				else:
					alb[o] = 18; alb[o + 1] = 28; alb[o + 2] = 46; alb[o + 3] = 35
					emi[o] = 4; emi[o + 1] = 8; emi[o + 2] = 16; emi[o + 3] = 255
				hgt[o] = 110; hgt[o + 1] = 110; hgt[o + 2] = 110; hgt[o + 3] = 255

	var alb_img := Image.create_from_data(SZ, SZ, false, Image.FORMAT_RGBA8, alb)
	var emi_img := Image.create_from_data(SZ, SZ, false, Image.FORMAT_RGBA8, emi)
	var hgt_img := Image.create_from_data(SZ, SZ, false, Image.FORMAT_RGBA8, hgt)
	_save_pair("city_neon_facade", alb_img, hgt_img, 4.5)
	emi_img.save_png(ProjectSettings.globalize_path("%s/city_neon_emission.png" % TEX_DIR))


func _bake_industrial_metal() -> void:
	var n_rust := _make_noise(801, FastNoiseLite.TYPE_PERLIN, 0.03, 4).get_seamless_image(SZ, SZ, false, false, 0.14)
	var r_data := n_rust.get_data()
	var alb := PackedByteArray()
	alb.resize(SZ * SZ * 4)
	var hgt := PackedByteArray()
	hgt.resize(SZ * SZ * 4)

	for y in range(SZ):
		for x in range(SZ):
			var idx := y * SZ + x
			var rib := 0.5 + 0.5 * sin((float(x) / float(SZ)) * TAU * 32.0)
			var rust := float(r_data[idx]) / 255.0
			var base_c := Color(0.28, 0.31, 0.35).lerp(Color(0.46, 0.49, 0.54), rib)
			if rust > 0.66:
				base_c = base_c.lerp(Color(0.48, 0.25, 0.14), (rust - 0.66) * 2.2)
			var o := idx * 4
			alb[o] = clampi(int(base_c.r * 255.0), 0, 255)
			alb[o + 1] = clampi(int(base_c.g * 255.0), 0, 255)
			alb[o + 2] = clampi(int(base_c.b * 255.0), 0, 255)
			alb[o + 3] = 120
			var hb := clampi(int((rib * 0.8 + rust * 0.2) * 255.0), 0, 255)
			hgt[o] = hb; hgt[o + 1] = hb; hgt[o + 2] = hb; hgt[o + 3] = 255

	var alb_img := Image.create_from_data(SZ, SZ, false, Image.FORMAT_RGBA8, alb)
	var hgt_img := Image.create_from_data(SZ, SZ, false, Image.FORMAT_RGBA8, hgt)
	_save_pair("industrial_metal", alb_img, hgt_img, 5.0)


func _bake_cockpit_carbon() -> void:
	var alb := PackedByteArray()
	alb.resize(SZ * SZ * 4)
	var hgt := PackedByteArray()
	hgt.resize(SZ * SZ * 4)
	for y in range(SZ):
		for x in range(SZ):
			var idx := y * SZ + x
			var tx := (x / 8) % 4
			var ty := (y / 8) % 4
			var twill := 1.0 if ((tx + ty) % 4 < 2) else 0.35
			var micro := 0.85 + 0.15 * sin(float(x + y) * 0.785)
			var v := (0.09 + 0.11 * twill) * micro
			var o := idx * 4
			alb[o] = clampi(int(v * 255.0), 0, 255)
			alb[o + 1] = clampi(int((v * 1.03) * 255.0), 0, 255)
			alb[o + 2] = clampi(int((v * 1.12) * 255.0), 0, 255)
			alb[o + 3] = 75
			var hb := clampi(int((twill * 0.7 + micro * 0.3) * 255.0), 0, 255)
			hgt[o] = hb; hgt[o + 1] = hb; hgt[o + 2] = hb; hgt[o + 3] = 255

	var alb_img := Image.create_from_data(SZ, SZ, false, Image.FORMAT_RGBA8, alb)
	var hgt_img := Image.create_from_data(SZ, SZ, false, Image.FORMAT_RGBA8, hgt)
	_save_pair("cockpit_carbon", alb_img, hgt_img, 3.2)
