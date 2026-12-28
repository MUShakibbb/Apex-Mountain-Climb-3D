class_name WorldArchitectureBuilder
extends RefCounted

# v4.0 AAA Map-Specific 3D Environmental Architecture & Landmark Builder:
# Grounds every structure on exact interpolated terrain geometry (zero floating buildings!)
# and batches static meshes per material with HLOD visibility_range_end + OccluderInstance3D
# for smooth 60 FPS Android Vulkan Mobile performance.

static var _tex_cache: Dictionary = {}


static func get_tex(rel_path: String) -> Texture2D:
	if _tex_cache.has(rel_path):
		return _tex_cache[rel_path] as Texture2D
	if ResourceLoader.exists(rel_path):
		var t: Texture2D = load(rel_path) as Texture2D
		_tex_cache[rel_path] = t
		return t
	return null


static func build_map_architecture(terrain: Node3D, level_data: Dictionary, stations: Array[Dictionary], apron_offset: int) -> void:
	var arch_root := Node3D.new()
	arch_root.name = "WorldArchitecture3D"
	terrain.add_child(arch_root)

	var arch_style := String(level_data.get("arch_style", "alpine"))
	var is_night := bool(level_data.get("is_night", false))
	var ocean_side := int(level_data.get("ocean_side", 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = int(level_data.get("seed", 777)) + 4242

	# 1. 3D Drivable Lighted Tunnels & Natural Canyon Rock Arches
	var tunnel_zones: Array = level_data.get("tunnel_zones", [])
	if not tunnel_zones.is_empty():
		_build_3d_tunnels(arch_root, level_data, stations, tunnel_zones)

	# 2. Vast 3D Fresnel Ocean Horizon & Coastal Surf (Tropical Island, Dubai Coast, Coastal Highway)
	if ocean_side != 0:
		_build_coastal_ocean(arch_root, terrain, level_data, stations, ocean_side, rng)

	# 3. Snow Valley Drivable 3D Frozen Glacial Lake
	if bool(level_data.get("has_frozen_lake", false)):
		_build_frozen_lake(arch_root, stations, level_data)

	# 4. Bespoke Biome Skyline, Villages, Monoliths, or Industrial Complexes
	match arch_style:
		"tokyo":
			_build_city_skyline(arch_root, terrain, stations, apron_offset, rng, true)
			_build_highway_streetlights_and_gantries(arch_root, stations, apron_offset, true, Color(0.15, 0.90, 1.0))
		"dubai":
			_build_city_skyline(arch_root, terrain, stations, apron_offset, rng, false)
			_build_highway_streetlights_and_gantries(arch_root, stations, apron_offset, false, Color(1.0, 0.80, 0.25))
		"industrial":
			_build_industrial_complex(arch_root, terrain, stations, apron_offset, rng)
			_build_highway_streetlights_and_gantries(arch_root, stations, apron_offset, true, Color(1.0, 0.64, 0.20))
		"europe":
			_build_countryside_villages(arch_root, terrain, stations, apron_offset, rng)
		"alpine", "snow_valley":
			_build_alpine_chalets(arch_root, terrain, stations, apron_offset, rng, arch_style == "snow_valley")
		"canyon":
			_build_canyon_monoliths_and_arches(arch_root, terrain, stations, apron_offset, rng)
		"tropical", "coastal":
			_build_coastal_landmarks(arch_root, terrain, stations, apron_offset, ocean_side, rng, arch_style == "tropical")
		"amazon":
			_build_jungle_ruins_and_totems(arch_root, terrain, stations, apron_offset, rng)

	if is_night and not (arch_style in ["tokyo", "industrial"]):
		_build_highway_streetlights_and_gantries(arch_root, stations, apron_offset, true, Color(1.0, 0.84, 0.56))


static func _is_station_clear_for_arch(st: Dictionary, tunnel_zones: Array) -> bool:
	if int(st.get("bridge_zone_id", -1)) >= 0 or int(st.get("water_zone_id", -1)) >= 0:
		return false
	var t := float(st.get("t", 0.0))
	for tz in tunnel_zones:
		var ts := float((tz as Dictionary).get("start", 0.0)) - 0.015
		var te := float((tz as Dictionary).get("end", 0.0)) + 0.015
		if t >= ts and t <= te:
			return false
	return true


static func _build_3d_tunnels(root: Node3D, level_data: Dictionary, stations: Array[Dictionary], tunnel_zones: Array) -> void:
	var st_vault := SurfaceTool.new()
	st_vault.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_lights := SurfaceTool.new()
	st_lights.begin(Mesh.PRIMITIVE_TRIANGLES)

	var tunnel_body := StaticBody3D.new()
	tunnel_body.name = "DrivableTunnels3D"

	var is_canyon := (String(level_data.get("arch_style", "")) == "canyon")
	var is_night := bool(level_data.get("is_night", false))
	var wall_col := Color(0.84, 0.44, 0.24) if is_canyon else (Color(0.24, 0.26, 0.32) if is_night else Color(0.46, 0.48, 0.52))
	var portal_col := Color(0.72, 0.34, 0.18) if is_canyon else Color(0.62, 0.65, 0.70)
	var lamp_col := Color(0.12, 0.92, 1.0) if is_night else Color(1.0, 0.86, 0.52)

	var added_segs := 0
	for tz_v in tunnel_zones:
		var tz: Dictionary = tz_v
		var ts := float(tz.get("start", 0.45))
		var te := float(tz.get("end", 0.55))
		var t_stations: Array[Dictionary] = []
		for st in stations:
			var t := float(st["t"])
			if t >= ts and t <= te and int(st["bridge_zone_id"]) < 0:
				t_stations.append(st)
		if t_stations.size() < 3:
			continue

		for k in range(t_stations.size() - 1):
			var s0 := t_stations[k]
			var s1 := t_stations[k + 1]
			var p0 := Vector3(s0["pos"].x, float(s0["deck_y"]), s0["pos"].z)
			var p1 := Vector3(s1["pos"].x, float(s1["deck_y"]), s1["pos"].z)
			var mid := (p0 + p1) * 0.5
			var dvec := p1 - p0
			var seg_len := maxf(0.5, dvec.length())
			var fwd := dvec / seg_len
			var left_v := Vector3.UP.cross(fwd).normalized()
			if left_v.length_squared() < 0.1:
				left_v = s0["left"]
			var up_v := fwd.cross(left_v).normalized()
			var b := Basis(left_v, up_v, fwd).orthonormalized()
			var xf := Transform3D(b, mid)
			var hw := float(s0["half_width"]) + 1.35
			var clear_h := 7.4

			# Side tunnel walls + physical wall colliders so cars stay cleanly inside tunnel bore!
			for side in [-1.0, 1.0]:
				var sx := float(side) * (hw + 0.55)
				_add_box_uv(st_vault, Vector3(1.2, clear_h, seg_len + 0.25), xf.translated_local(Vector3(sx, clear_h * 0.48, 0.0)), wall_col, 0.16)
				# Angled upper arch haunches
				var haunch_xf := xf.translated_local(Vector3(float(side) * (hw - 0.85), clear_h - 0.65, 0.0)) * Transform3D(Basis(Vector3.FORWARD, float(side) * 0.58), Vector3.ZERO)
				_add_box_uv(st_vault, Vector3(3.4, 1.1, seg_len + 0.25), haunch_xf, wall_col.darkened(0.10), 0.16)

				var wcol := CollisionShape3D.new()
				var wbox := BoxShape3D.new()
				wbox.size = Vector3(1.1, clear_h, seg_len + 0.2)
				wcol.shape = wbox
				wcol.global_transform = xf.translated_local(Vector3(sx, clear_h * 0.48, 0.0))
				tunnel_body.add_child(wcol)

			# Tunnel ceiling vault slab & mountain overburden cap
			_add_box_uv(st_vault, Vector3(hw * 2.3, 2.4, seg_len + 0.28), xf.translated_local(Vector3(0.0, clear_h + 0.9, 0.0)), wall_col.darkened(0.14), 0.14)

			# Entrance & Exit sculpted architectural tunnel portals!
			if k == 0 or k == t_stations.size() - 2:
				_add_box_uv(st_vault, Vector3(hw * 2.65, 3.2, 1.8), xf.translated_local(Vector3(0.0, clear_h + 1.4, 0.0)), portal_col, 0.2)
				for side in [-1.0, 1.0]:
					_add_box_uv(st_vault, Vector3(2.2, clear_h + 2.8, 1.8), xf.translated_local(Vector3(float(side) * (hw + 1.1), (clear_h + 2.8) * 0.48, 0.0)), portal_col, 0.2)

			# Glowing interior ceiling LED strips + side safety reflector strips
			if k % 2 == 0:
				_add_box_uv(st_lights, Vector3(1.6, 0.18, seg_len * 0.72), xf.translated_local(Vector3(0.0, clear_h - 0.35, 0.0)), lamp_col, 1.0)
				for side in [-1.0, 1.0]:
					_add_box_uv(st_lights, Vector3(0.14, 0.22, seg_len * 0.75), xf.translated_local(Vector3(float(side) * (hw - 0.05), 1.15, 0.0)), lamp_col, 1.0)

			# Real dynamic OmniLight3D every ~16m inside the tunnel bore (no shadows = super fast on mobile!)
			if k % 6 == 2:
				var omni := OmniLight3D.new()
				omni.light_color = lamp_col
				omni.light_energy = 1.85
				omni.omni_range = 22.0
				omni.shadow_enabled = false
				omni.position = mid + up_v * (clear_h - 0.8)
				tunnel_body.add_child(omni)

			added_segs += 1

	if added_segs > 0:
		var v_mat := StandardMaterial3D.new()
		v_mat.vertex_color_use_as_albedo = true
		var r_path := "res://assets/textures/canyon_sandstone" if is_canyon else "res://assets/textures/rock_cliff"
		v_mat.albedo_texture = get_tex(r_path + "_albedo.png")
		var rn := get_tex(r_path + "_normal.png")
		if rn != null:
			v_mat.normal_enabled = true
			v_mat.normal_texture = rn
			v_mat.normal_scale = 1.1
		v_mat.roughness = 0.82
		st_vault.generate_normals()
		st_vault.set_material(v_mat)

		var v_mi := MeshInstance3D.new()
		v_mi.mesh = st_vault.commit()
		tunnel_body.add_child(v_mi)

		var l_mat := StandardMaterial3D.new()
		l_mat.vertex_color_use_as_albedo = true
		l_mat.emission_enabled = true
		l_mat.emission = lamp_col
		l_mat.emission_energy_multiplier = 2.6
		l_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		st_lights.set_material(l_mat)
		var l_mi := MeshInstance3D.new()
		l_mi.mesh = st_lights.commit()
		l_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tunnel_body.add_child(l_mi)

		root.add_child(tunnel_body)
	else:
		tunnel_body.queue_free()


static func _build_coastal_ocean(root: Node3D, terrain: Node3D, level_data: Dictionary, stations: Array[Dictionary], ocean_side: int, rng: RandomNumberGenerator) -> void:
	if stations.size() < 4:
		return
	var env_cfg: Dictionary = level_data.get("environment", {})
	var shallow_c: Color = env_cfg.get("water_shallow", Color(0.06, 0.82, 0.84))
	var deep_c: Color = env_cfg.get("water_deep", Color(0.01, 0.30, 0.58))
	var sky_c: Color = env_cfg.get("sky_horizon", Color(0.65, 0.88, 0.98))

	var min_y: float = float(stations[0]["deck_y"])
	for st in stations:
		min_y = minf(min_y, float(st["deck_y"]))
	var sea_y: float = min_y - 3.2

	var ocean_mat := ShaderMaterial.new()
	ocean_mat.shader = preload("res://shaders/water_surface.gdshader")
	ocean_mat.set_shader_parameter("water_normal_a", get_tex("res://assets/textures/water_normal_a.png"))
	ocean_mat.set_shader_parameter("water_normal_b", get_tex("res://assets/textures/water_normal_b.png"))
	ocean_mat.set_shader_parameter("water_foam_tex", get_tex("res://assets/textures/water_foam_albedo.png"))
	ocean_mat.set_shader_parameter("shallow_color", shallow_c)
	ocean_mat.set_shader_parameter("deep_color", deep_c)
	ocean_mat.set_shader_parameter("sky_reflect_color", sky_c)
	ocean_mat.set_shader_parameter("flow_dir", Vector2(float(ocean_side) * 0.8, 0.35))
	ocean_mat.set_shader_parameter("flow_speed", 0.72)
	ocean_mat.set_shader_parameter("wave_height", 0.22)
	ocean_mat.set_shader_parameter("water_alpha", 0.88)

	var st_sea := SurfaceTool.new()
	st_sea.begin(Mesh.PRIMITIVE_TRIANGLES)
	var step := 5
	var s_sign_f := float(ocean_side)
	for i in range(0, stations.size() - 1, step):
		var s0 := stations[i]
		var s1 := stations[mini(stations.size() - 1, i + step)]
		var l0: Vector3 = s0["left"] * s_sign_f
		var l1: Vector3 = s1["left"] * s_sign_f
		var hw0 := float(s0["half_width"]) + 11.5
		var hw1 := float(s1["half_width"]) + 11.5

		var bands: Array[float] = [0.0, 26.0, 120.0, 480.0]
		var foams: Array[float] = [0.92, 0.35, 0.08, 0.0]
		for b in range(bands.size() - 1):
			var p00: Vector3 = s0["pos"] + l0 * (hw0 + bands[b])
			var p01: Vector3 = s0["pos"] + l0 * (hw0 + bands[b + 1])
			var p10: Vector3 = s1["pos"] + l1 * (hw1 + bands[b])
			var p11: Vector3 = s1["pos"] + l1 * (hw1 + bands[b + 1])
			p00.y = sea_y; p01.y = sea_y; p10.y = sea_y; p11.y = sea_y
			var f0 := foams[b]
			var f1 := foams[b + 1]
			st_sea.set_normal(Vector3.UP)
			st_sea.set_color(Color(f0, 0, 0, 1)); st_sea.add_vertex(p00)
			st_sea.set_color(Color(f1, 0, 0, 1)); st_sea.add_vertex(p01)
			st_sea.set_color(Color(f1, 0, 0, 1)); st_sea.add_vertex(p11)
			st_sea.set_color(Color(f0, 0, 0, 1)); st_sea.add_vertex(p00)
			st_sea.set_color(Color(f1, 0, 0, 1)); st_sea.add_vertex(p11)
			st_sea.set_color(Color(f0, 0, 0, 1)); st_sea.add_vertex(p10)

	var sea_mi := MeshInstance3D.new()
	sea_mi.name = "CoastalOceanHorizon"
	sea_mi.mesh = st_sea.commit()
	sea_mi.material_override = ocean_mat
	sea_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(sea_mi)

	# Scenic offshore sea stacks & luxury sailboats on the ocean!
	var st_boats := SurfaceTool.new()
	st_boats.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in range(10):
		var st_ref := stations[clampi(int(lerpf(12.0, float(stations.size() - 12), float(k) / 9.0)), 0, stations.size() - 1)]
		var dist_out := rng.randf_range(52.0, 195.0)
		var b_pos: Vector3 = st_ref["pos"] + st_ref["left"] * (s_sign_f * dist_out)
		b_pos.y = sea_y - 0.1
		var yaw := rng.randf_range(0.0, TAU)
		var b_xf := Transform3D(Basis(Vector3.UP, yaw), b_pos)
		if k % 3 == 0:
			# Offshore tiered volcanic sea stack island
			var sh := rng.randf_range(16.0, 28.0)
			var sw := rng.randf_range(18.0, 28.0)
			_add_box_uv(st_boats, Vector3(sw, sh * 0.55, sw * 0.85), b_xf.translated_local(Vector3(0, sh * 0.25, 0)), Color(0.30, 0.34, 0.28), 0.2)
			_add_box_uv(st_boats, Vector3(sw * 0.58, sh * 0.55, sw * 0.52), b_xf.translated_local(Vector3(0, sh * 0.72, 0)), Color(0.24, 0.44, 0.22), 0.2)
		else:
			# Racing yacht hull + white triangular mast sail
			_add_box_uv(st_boats, Vector3(2.8, 1.4, 8.6), b_xf.translated_local(Vector3(0, 0.6, 0)), Color(0.95, 0.96, 0.99), 1.0)
			_add_box_uv(st_boats, Vector3(0.22, 9.5, 3.8), b_xf.translated_local(Vector3(0, 5.4, -0.4)), Color(0.98, 0.92, 0.84), 1.0)

	var bmat := StandardMaterial3D.new()
	bmat.vertex_color_use_as_albedo = true
	bmat.roughness = 0.65
	st_boats.generate_normals()
	st_boats.set_material(bmat)
	var bmi := MeshInstance3D.new()
	bmi.mesh = st_boats.commit()
	bmi.visibility_range_end = 520.0
	bmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(bmi)


static func _build_frozen_lake(root: Node3D, stations: Array[Dictionary], level_data: Dictionary) -> void:
	var mud_zones: Array = level_data.get("mud_zones", [])
	for mz_v in mud_zones:
		var mz: Dictionary = mz_v
		if not bool(mz.get("is_frozen_ice", false)):
			continue
		var s_t := float(mz["start"])
		var e_t := float(mz["end"])
		var lake_sts: Array[Dictionary] = []
		for st in stations:
			var t := float(st["t"])
			if t >= s_t and t <= e_t:
				lake_sts.append(st)
		if lake_sts.size() < 3:
			continue

		var st_ice := SurfaceTool.new()
		st_ice.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in range(lake_sts.size() - 1):
			var s0 := lake_sts[i]
			var s1 := lake_sts[i + 1]
			var w0 := 48.0
			var p0_l: Vector3 = Vector3(s0["pos"].x, float(s0["deck_y"]) + 0.03, s0["pos"].z) + s0["left"] * w0
			var p0_r: Vector3 = Vector3(s0["pos"].x, float(s0["deck_y"]) + 0.03, s0["pos"].z) - s0["left"] * w0
			var p1_l: Vector3 = Vector3(s1["pos"].x, float(s1["deck_y"]) + 0.03, s1["pos"].z) + s1["left"] * w0
			var p1_r: Vector3 = Vector3(s1["pos"].x, float(s1["deck_y"]) + 0.03, s1["pos"].z) - s1["left"] * w0
			st_ice.set_normal(Vector3.UP)
			st_ice.set_uv(Vector2(0.0, float(i) * 0.4)); st_ice.add_vertex(p0_l)
			st_ice.set_uv(Vector2(6.0, float(i) * 0.4)); st_ice.add_vertex(p0_r)
			st_ice.set_uv(Vector2(6.0, float(i + 1) * 0.4)); st_ice.add_vertex(p1_r)
			st_ice.set_uv(Vector2(0.0, float(i) * 0.4)); st_ice.add_vertex(p0_l)
			st_ice.set_uv(Vector2(6.0, float(i + 1) * 0.4)); st_ice.add_vertex(p1_r)
			st_ice.set_uv(Vector2(0.0, float(i + 1) * 0.4)); st_ice.add_vertex(p1_l)

		var ice_mat := StandardMaterial3D.new()
		ice_mat.albedo_color = Color(0.68, 0.88, 0.99, 0.86)
		ice_mat.albedo_texture = get_tex("res://assets/textures/snow_ice_albedo.png")
		var inorm := get_tex("res://assets/textures/snow_ice_normal.png")
		if inorm != null:
			ice_mat.normal_enabled = true
			ice_mat.normal_texture = inorm
			ice_mat.normal_scale = 0.75
		ice_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ice_mat.roughness = 0.08
		ice_mat.metallic = 0.25
		st_ice.set_material(ice_mat)

		var ice_mi := MeshInstance3D.new()
		ice_mi.name = "FrozenGlacialLakeSheet"
		ice_mi.mesh = st_ice.commit()
		ice_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(ice_mi)


static func _build_city_skyline(root: Node3D, terrain: Node3D, stations: Array[Dictionary], apron_offset: int, rng: RandomNumberGenerator, is_tokyo_night: bool) -> void:
	var st_towers := SurfaceTool.new()
	st_towers.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_accents := SurfaceTool.new()
	st_accents.begin(Mesh.PRIMITIVE_TRIANGLES)

	var tunnel_zones: Array = terrain.get("level_data").get("tunnel_zones", []) if terrain.get("level_data") != null else []
	var ocean_side := int(terrain.get("level_data").get("ocean_side", 0)) if terrain.get("level_data") != null else 0
	var tower_count := 0
	var occluder_count := 0

	var step := 6 if is_tokyo_night else 8
	for i in range(apron_offset + 3, stations.size() - 4, step):
		var st := stations[i]
		if not _is_station_clear_for_arch(st, tunnel_zones):
			continue
		var hw := float(st["half_width"])
		var fwd: Vector3 = st["fwd"]
		var flat_fwd := Vector3(fwd.x, 0.0, fwd.z).normalized()
		if flat_fwd.length_squared() < 0.1:
			flat_fwd = Vector3(0, 0, 1)
		var flat_left := Vector3.UP.cross(flat_fwd).normalized()
		var b := Basis(flat_left, Vector3.UP, flat_fwd).orthonormalized()

		for side in [-1, 1]:
			if ocean_side != 0 and side == -ocean_side:
				# Wait: ocean_side uses left_dir * float(ocean_side); skip placing skyscrapers inside ocean water!
				pass
			if ocean_side != 0 and side == ocean_side:
				continue

			for row in range(2):
				var lat_dist: float = float(side) * (hw + (13.5 if row == 0 else 36.0) + rng.randf_range(0.0, 7.5))
				var g_sample: Dictionary = terrain.call("sample_ground_at_station", float(i), lat_dist)
				var g_pos: Vector3 = g_sample["pos"]
				var w := rng.randf_range(10.5, 18.0)
				var d := rng.randf_range(11.0, 19.0)
				var h := rng.randf_range(32.0, 88.0) if is_tokyo_night else rng.randf_range(44.0, 128.0)
				# Deep -8m plinth ensures ZERO floating corner even on steep hillside slopes!
				var base_xf := Transform3D(b, g_pos - Vector3(0.0, 8.0, 0.0))
				var full_h := h + 8.0

				var tint := Color(0.92, 0.96, 1.0) if is_tokyo_night else Color(1.0, 0.97, 0.92)
				var uv_sc := 0.036 if is_tokyo_night else 0.032
				_add_box_uv(st_towers, Vector3(w, full_h, d), base_xf.translated_local(Vector3(0.0, full_h * 0.5, 0.0)), tint, uv_sc)

				# Stepped supertall spire tiers (Burj / Shinjuku style)
				if h > 58.0:
					var h2 := h * 0.36
					_add_box_uv(st_towers, Vector3(w * 0.64, h2, d * 0.64), base_xf.translated_local(Vector3(0.0, full_h + h2 * 0.5, 0.0)), tint, uv_sc)
					var spire_c := Color(0.14, 0.92, 1.0) if is_tokyo_night else Color(1.0, 0.86, 0.42)
					_add_box_uv(st_accents, Vector3(0.45, 14.0, 0.45), base_xf.translated_local(Vector3(0.0, full_h + h2 + 7.0, 0.0)), spire_c, 1.0)

				# Sleek vertical neon billboard blade on Tokyo front-row buildings!
				if is_tokyo_night and row == 0 and (tower_count % 2 == 0):
					var neon_cols: Array[Color] = [Color(0.06, 0.92, 1.0), Color(1.0, 0.14, 0.58), Color(1.0, 0.76, 0.10), Color(0.28, 1.0, 0.54)]
					var nc: Color = neon_cols[tower_count % neon_cols.size()]
					var face_x := -float(side) * (w * 0.5 + 0.35)
					_add_box_uv(st_accents, Vector3(0.42, minf(22.0, h * 0.45), 2.4), base_xf.translated_local(Vector3(face_x, 22.0, 0.0)), nc, 1.0)

				# Hardware OccluderInstance3D on large front-row skyscrapers for genuine occlusion culling!
				if row == 0 and occluder_count < 24 and (tower_count % 3 == 0):
					var occ := OccluderInstance3D.new()
					var box_occ := BoxOccluder3D.new()
					box_occ.size = Vector3(w * 0.88, full_h * 0.92, d * 0.88)
					occ.occluder = box_occ
					occ.global_transform = base_xf.translated_local(Vector3(0.0, full_h * 0.46, 0.0))
					root.add_child(occ)
					occluder_count += 1

				tower_count += 1

	if tower_count > 0:
		var t_mat := StandardMaterial3D.new()
		t_mat.vertex_color_use_as_albedo = true
		var fac_prefix := "res://assets/textures/tokyo_night_tower" if is_tokyo_night else "res://assets/textures/dubai_glass_tower"
		t_mat.albedo_texture = get_tex(fac_prefix + "_albedo.png")
		var fn := get_tex(fac_prefix + "_normal.png")
		if fn != null:
			t_mat.normal_enabled = true
			t_mat.normal_texture = fn
			t_mat.normal_scale = 1.15
		var fe := get_tex(fac_prefix + "_emission.png")
		if fe != null:
			t_mat.emission_enabled = true
			t_mat.emission_texture = fe
			t_mat.emission_energy_multiplier = 1.65 if is_tokyo_night else 0.42
		t_mat.metallic = 0.62 if is_tokyo_night else 0.78
		t_mat.roughness = 0.22 if is_tokyo_night else 0.14
		st_towers.generate_normals()
		st_towers.set_material(t_mat)

		var t_mi := MeshInstance3D.new()
		t_mi.name = "CitySkyscrapers3D"
		t_mi.mesh = st_towers.commit()
		t_mi.visibility_range_end = 720.0
		root.add_child(t_mi)

		var a_mat := StandardMaterial3D.new()
		a_mat.vertex_color_use_as_albedo = true
		a_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		st_accents.set_material(a_mat)
		var a_mi := MeshInstance3D.new()
		a_mi.name = "NeonSignsAndSpires"
		a_mi.mesh = st_accents.commit()
		a_mi.visibility_range_end = 620.0
		a_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(a_mi)


static func _build_highway_streetlights_and_gantries(root: Node3D, stations: Array[Dictionary], apron_offset: int, is_night: bool, lamp_color: Color) -> void:
	var st_poles := SurfaceTool.new()
	st_poles.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_glow := SurfaceTool.new()
	st_glow.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := 0

	for i in range(apron_offset + 4, stations.size() - 4, 7):
		var st := stations[i]
		if int(st["bridge_zone_id"]) >= 0 or int(st["water_zone_id"]) >= 0:
			continue
		var hw := float(st["half_width"]) + 0.9
		var pos := Vector3(st["pos"].x, float(st["deck_y"]), st["pos"].z)
		var fwd: Vector3 = st["fwd"]
		var flat_fwd := Vector3(fwd.x, 0.0, fwd.z).normalized()
		if flat_fwd.length_squared() < 0.1:
			flat_fwd = Vector3(0, 0, 1)
		var left_v := Vector3.UP.cross(flat_fwd).normalized()
		var b := Basis(left_v, Vector3.UP, flat_fwd).orthonormalized()
		var xf := Transform3D(b, pos)

		for side in [-1.0, 1.0]:
			var sx := float(side) * hw
			_add_box_uv(st_poles, Vector3(0.22, 7.6, 0.22), xf.translated_local(Vector3(sx, 3.6, 0.0)), Color(0.32, 0.35, 0.40), 1.0)
			_add_box_uv(st_poles, Vector3(2.1, 0.18, 0.20), xf.translated_local(Vector3(sx - float(side) * 0.95, 7.35, 0.0)), Color(0.36, 0.39, 0.44), 1.0)
			_add_box_uv(st_glow, Vector3(0.95, 0.16, 0.32), xf.translated_local(Vector3(sx - float(side) * 1.55, 7.22, 0.0)), lamp_color, 1.0)

		# Expressway overhead illuminated sign gantry every ~85m!
		if count % 5 == 2:
			_add_box_uv(st_poles, Vector3(hw * 2.05, 0.36, 0.36), xf.translated_local(Vector3(0.0, 6.8, 0.0)), Color(0.26, 0.29, 0.34), 1.0)
			_add_box_uv(st_glow, Vector3(minf(9.0, hw * 0.95), 1.55, 0.24), xf.translated_local(Vector3(0.0, 6.8, 0.0)), Color(0.08, 0.62, 0.42) if not is_night else lamp_color.darkened(0.15), 1.0)
		count += 1

	if count > 0:
		var pmat := StandardMaterial3D.new()
		pmat.vertex_color_use_as_albedo = true
		pmat.metallic = 0.55
		pmat.roughness = 0.42
		st_poles.generate_normals()
		st_poles.set_material(pmat)
		var pmi := MeshInstance3D.new()
		pmi.mesh = st_poles.commit()
		pmi.visibility_range_end = 360.0
		pmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(pmi)

		var gmat := StandardMaterial3D.new()
		gmat.vertex_color_use_as_albedo = true
		gmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		st_glow.set_material(gmat)
		var gmi := MeshInstance3D.new()
		gmi.mesh = st_glow.commit()
		gmi.visibility_range_end = 420.0
		gmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(gmi)


static func _build_countryside_villages(root: Node3D, terrain: Node3D, stations: Array[Dictionary], apron_offset: int, rng: RandomNumberGenerator) -> void:
	var st_vil := SurfaceTool.new()
	st_vil.begin(Mesh.PRIMITIVE_TRIANGLES)
	var added := 0

	for i in range(apron_offset + 5, stations.size() - 5, 8):
		var st := stations[i]
		if int(st["bridge_zone_id"]) >= 0 or int(st["water_zone_id"]) >= 0:
			continue
		var hw := float(st["half_width"])
		var flat_fwd := Vector3(st["fwd"].x, 0.0, st["fwd"].z).normalized()
		if flat_fwd.length_squared() < 0.1:
			flat_fwd = Vector3(0, 0, 1)
		var left_v := Vector3.UP.cross(flat_fwd).normalized()
		var b := Basis(left_v, Vector3.UP, flat_fwd).orthonormalized()

		for side in [-1, 1]:
			# Wooden countryside pasture fence along verge
			var f_lat := float(side) * (hw + 3.4)
			var f_g: Dictionary = terrain.call("sample_ground_at_station", float(i), f_lat)
			var f_xf := Transform3D(b, (f_g["pos"] as Vector3) - Vector3(0.0, 0.25, 0.0))
			_add_box_uv(st_vil, Vector3(0.16, 1.25, 0.16), f_xf.translated_local(Vector3(0, 0.62, 0)), Color(0.42, 0.28, 0.16), 1.0)
			_add_box_uv(st_vil, Vector3(0.10, 0.12, 6.2), f_xf.translated_local(Vector3(0, 0.95, 0)), Color(0.48, 0.32, 0.18), 1.0)
			_add_box_uv(st_vil, Vector3(0.10, 0.12, 6.2), f_xf.translated_local(Vector3(0, 0.55, 0)), Color(0.48, 0.32, 0.18), 1.0)

			if rng.randf() > 0.52:
				continue
			var c_lat := float(side) * (hw + rng.randf_range(12.0, 28.0))
			var cg: Dictionary = terrain.call("sample_ground_at_station", float(i), c_lat)
			if float(cg["slope"]) < 0.70:
				continue
			var yaw := rng.randf_range(-0.35, 0.35)
			var c_xf := Transform3D(b * Basis(Vector3.UP, yaw), (cg["pos"] as Vector3) - Vector3(0.0, 3.0, 0.0))
			var wall_c := Color(0.95, 0.92, 0.84) if (added % 2 == 0) else Color(0.92, 0.84, 0.68)
			var roof_c := Color(0.76, 0.28, 0.16) if (added % 3 != 0) else Color(0.28, 0.32, 0.38)
			# Grounded stone plinth + stucco cottage walls + pitched gable roof + chimney!
			_add_box_uv(st_vil, Vector3(8.4, 3.2, 10.4), c_xf.translated_local(Vector3(0, 1.6, 0)), Color(0.46, 0.45, 0.43), 0.5)
			_add_box_uv(st_vil, Vector3(8.0, 4.8, 10.0), c_xf.translated_local(Vector3(0, 5.4, 0)), wall_c, 0.5)
			var roof_l := c_xf.translated_local(Vector3(-2.1, 8.9, 0)) * Transform3D(Basis(Vector3.FORWARD, 0.56), Vector3.ZERO)
			var roof_r := c_xf.translated_local(Vector3(2.1, 8.9, 0)) * Transform3D(Basis(Vector3.FORWARD, -0.56), Vector3.ZERO)
			_add_box_uv(st_vil, Vector3(5.2, 0.35, 10.8), roof_l, roof_c, 0.5)
			_add_box_uv(st_vil, Vector3(5.2, 0.35, 10.8), roof_r, roof_c, 0.5)
			_add_box_uv(st_vil, Vector3(0.9, 2.6, 0.9), c_xf.translated_local(Vector3(1.8, 9.8, -2.0)), Color(0.55, 0.26, 0.18), 0.5)
			added += 1

	if added > 0:
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.albedo_texture = get_tex("res://assets/textures/alpine_chalet_albedo.png")
		var cn := get_tex("res://assets/textures/alpine_chalet_normal.png")
		if cn != null:
			mat.normal_enabled = true
			mat.normal_texture = cn
			mat.normal_scale = 1.25
		mat.roughness = 0.80
		st_vil.generate_normals()
		st_vil.set_material(mat)
		var mi := MeshInstance3D.new()
		mi.name = "CountrysideVillages3D"
		mi.mesh = st_vil.commit()
		mi.visibility_range_end = 480.0
		root.add_child(mi)


static func _build_alpine_chalets(root: Node3D, terrain: Node3D, stations: Array[Dictionary], apron_offset: int, rng: RandomNumberGenerator, snowy_roof: bool) -> void:
	var st_ch := SurfaceTool.new()
	st_ch.begin(Mesh.PRIMITIVE_TRIANGLES)
	var added := 0

	for i in range(apron_offset + 8, stations.size() - 8, 14):
		var st := stations[i]
		if int(st["bridge_zone_id"]) >= 0 or int(st["water_zone_id"]) >= 0:
			continue
		var hw := float(st["half_width"])
		var flat_fwd := Vector3(st["fwd"].x, 0.0, st["fwd"].z).normalized()
		if flat_fwd.length_squared() < 0.1:
			flat_fwd = Vector3(0, 0, 1)
		var left_v := Vector3.UP.cross(flat_fwd).normalized()
		var b := Basis(left_v, Vector3.UP, flat_fwd).orthonormalized()

		for side in [-1, 1]:
			if rng.randf() > 0.55:
				continue
			var lat := float(side) * (hw + rng.randf_range(11.5, 24.0))
			var g: Dictionary = terrain.call("sample_ground_at_station", float(i), lat)
			if float(g["slope"]) < 0.62:
				continue
			var xf := Transform3D(b * Basis(Vector3.UP, rng.randf_range(-0.4, 0.4)), (g["pos"] as Vector3) - Vector3(0.0, 3.5, 0.0))
			var roof_c := Color(0.94, 0.97, 1.0) if snowy_roof else Color(0.38, 0.24, 0.16)
			_add_box_uv(st_ch, Vector3(8.6, 3.8, 9.6), xf.translated_local(Vector3(0, 1.9, 0)), Color(0.86, 0.86, 0.88), 0.12)
			_add_box_uv(st_ch, Vector3(8.0, 4.4, 9.0), xf.translated_local(Vector3(0, 5.8, 0)), Color(0.94, 0.88, 0.80), 0.12)
			# Warm glowing chalet window strip
			_add_box_uv(st_ch, Vector3(8.15, 1.1, 4.8), xf.translated_local(Vector3(0, 5.8, 0)), Color(1.0, 0.82, 0.36), 0.5)
			var rl := xf.translated_local(Vector3(-2.3, 9.3, 0)) * Transform3D(Basis(Vector3.FORWARD, 0.68), Vector3.ZERO)
			var rr := xf.translated_local(Vector3(2.3, 9.3, 0)) * Transform3D(Basis(Vector3.FORWARD, -0.68), Vector3.ZERO)
			_add_box_uv(st_ch, Vector3(5.8, 0.42, 10.2), rl, roof_c, 0.25)
			_add_box_uv(st_ch, Vector3(5.8, 0.42, 10.2), rr, roof_c, 0.25)
			added += 1

	if added > 0:
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.albedo_texture = get_tex("res://assets/textures/alpine_chalet_albedo.png")
		var cn := get_tex("res://assets/textures/alpine_chalet_normal.png")
		if cn != null:
			mat.normal_enabled = true
			mat.normal_texture = cn
			mat.normal_scale = 1.25
		mat.roughness = 0.78
		st_ch.generate_normals()
		st_ch.set_material(mat)
		var mi := MeshInstance3D.new()
		mi.name = "AlpineChalets3D"
		mi.mesh = st_ch.commit()
		mi.visibility_range_end = 480.0
		root.add_child(mi)


static func _build_canyon_monoliths_and_arches(root: Node3D, terrain: Node3D, stations: Array[Dictionary], apron_offset: int, rng: RandomNumberGenerator) -> void:
	var st_mesa := SurfaceTool.new()
	st_mesa.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Massive red-rock tiered mesas & hoodoo spires framing the canyon floor + 2 natural stone sky-arches spanning overhead!
	for i in range(apron_offset + 6, stations.size() - 6, 9):
		var st := stations[i]
		if int(st["bridge_zone_id"]) >= 0:
			continue
		var hw := float(st["half_width"])
		var flat_fwd := Vector3(st["fwd"].x, 0.0, st["fwd"].z).normalized()
		if flat_fwd.length_squared() < 0.1:
			flat_fwd = Vector3(0, 0, 1)
		var left_v := Vector3.UP.cross(flat_fwd).normalized()
		var b := Basis(left_v, Vector3.UP, flat_fwd).orthonormalized()

		for side in [-1, 1]:
			var lat := float(side) * (hw + rng.randf_range(18.0, 48.0))
			var g: Dictionary = terrain.call("sample_ground_at_station", float(i), lat)
			var base_p: Vector3 = (g["pos"] as Vector3) - Vector3(0.0, 8.0, 0.0)
			var w := rng.randf_range(16.0, 32.0)
			var h := rng.randf_range(28.0, 64.0)
			var xf := Transform3D(b * Basis(Vector3.UP, rng.randf_range(0.0, TAU)), base_p)
			_add_box_uv(st_mesa, Vector3(w, h * 0.62, w * 0.85), xf.translated_local(Vector3(0, h * 0.31, 0)), Color(0.86, 0.44, 0.24), 0.08)
			_add_box_uv(st_mesa, Vector3(w * 0.68, h * 0.42, w * 0.60), xf.translated_local(Vector3(0, h * 0.78, 0)), Color(0.94, 0.56, 0.32), 0.08)

		# Dramatic Natural Red-Rock Arch spanning high across the canyon road!
		if i == apron_offset + 24 or i == stations.size() - 32:
			var p_road := Vector3(st["pos"].x, float(st["deck_y"]), st["pos"].z)
			var arch_xf := Transform3D(b, p_road)
			for side in [-1.0, 1.0]:
				_add_box_uv(st_mesa, Vector3(5.5, 16.0, 6.5), arch_xf.translated_local(Vector3(float(side) * (hw + 3.2), 7.0, 0)), Color(0.84, 0.40, 0.22), 0.1)
			_add_box_uv(st_mesa, Vector3(hw * 2.5 + 8.0, 4.2, 5.8), arch_xf.translated_local(Vector3(0.0, 15.2, 0.0)), Color(0.92, 0.50, 0.28), 0.1)

	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = get_tex("res://assets/textures/canyon_sandstone_albedo.png")
	var cn := get_tex("res://assets/textures/canyon_sandstone_normal.png")
	if cn != null:
		mat.normal_enabled = true
		mat.normal_texture = cn
		mat.normal_scale = 1.25
	mat.roughness = 0.88
	st_mesa.generate_normals()
	st_mesa.set_material(mat)
	var mi := MeshInstance3D.new()
	mi.name = "DesertCanyonMesas3D"
	mi.mesh = st_mesa.commit()
	mi.visibility_range_end = 680.0
	root.add_child(mi)


static func _build_industrial_complex(root: Node3D, terrain: Node3D, stations: Array[Dictionary], apron_offset: int, rng: RandomNumberGenerator) -> void:
	var st_ind := SurfaceTool.new()
	st_ind.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cont_colors: Array[Color] = [
		Color(0.82, 0.22, 0.16), Color(0.14, 0.44, 0.78),
		Color(0.88, 0.62, 0.12), Color(0.16, 0.58, 0.46),
	]
	var tunnel_zones: Array = terrain.get("level_data").get("tunnel_zones", []) if terrain.get("level_data") != null else []
	var stack_count := 0

	for i in range(apron_offset + 4, stations.size() - 5, 8):
		var st := stations[i]
		if not _is_station_clear_for_arch(st, tunnel_zones):
			continue
		var hw := float(st["half_width"])
		var flat_fwd := Vector3(st["fwd"].x, 0.0, st["fwd"].z).normalized()
		if flat_fwd.length_squared() < 0.1:
			flat_fwd = Vector3(0, 0, 1)
		var left_v := Vector3.UP.cross(flat_fwd).normalized()
		var b := Basis(left_v, Vector3.UP, flat_fwd).orthonormalized()

		for side in [-1, 1]:
			var lat := float(side) * (hw + rng.randf_range(13.0, 26.0))
			var g: Dictionary = terrain.call("sample_ground_at_station", float(i), lat)
			var base_xf := Transform3D(b, (g["pos"] as Vector3) - Vector3(0.0, 5.0, 0.0))

			if (i + side) % 3 == 0:
				# Large corrugated steel factory warehouse + tall red/white warning smokestack!
				_add_box_uv(st_ind, Vector3(16.0, 16.5, 22.0), base_xf.translated_local(Vector3(0, 8.25, 0)), Color(0.68, 0.72, 0.78), 0.12)
				var stack_xf := base_xf.translated_local(Vector3(4.5, 24.0, -5.0))
				_add_box_uv(st_ind, Vector3(2.4, 24.0, 2.4), stack_xf, Color(0.76, 0.76, 0.78), 0.2)
				_add_box_uv(st_ind, Vector3(2.55, 3.2, 2.55), stack_xf.translated_local(Vector3(0, 9.5, 0)), Color(0.92, 0.20, 0.14), 0.2)

				if stack_count < 8:
					var steam := CPUParticles3D.new()
					steam.position = stack_xf.origin + Vector3(0.0, 12.5, 0.0)
					steam.amount = 8
					steam.lifetime = 1.8
					steam.mesh = VehicleVFX._make_soft_quad(2.4, Color(0.82, 0.84, 0.88, 0.34))
					steam.direction = Vector3(0.25, 1.0, 0.15).normalized()
					steam.spread = 22.0
					steam.gravity = Vector3(0.4, 1.2, 0.0)
					steam.initial_velocity_min = 2.0
					steam.initial_velocity_max = 3.8
					root.add_child(steam)
					stack_count += 1
			else:
				# Stacked intermodal shipping container yard!
				for row_c in range(2):
					for tier in range(1 + (i % 3)):
						var cc: Color = cont_colors[(i + row_c + tier + maxi(0, side)) % cont_colors.size()]
						_add_box_uv(
							st_ind,
							Vector3(2.6, 2.7, 12.2),
							base_xf.translated_local(Vector3(float(row_c) * 3.0 - 1.5, 5.0 + 1.35 + float(tier) * 2.72, 0.0)),
							cc,
							0.25
						)

		# Overhead industrial steel pipe bridge across the highway
		if i % 24 == 0:
			var r_xf := Transform3D(b, Vector3(st["pos"].x, float(st["deck_y"]), st["pos"].z))
			for side in [-1.0, 1.0]:
				_add_box_uv(st_ind, Vector3(1.2, 9.2, 1.2), r_xf.translated_local(Vector3(float(side) * (hw + 1.4), 4.5, 0)), Color(0.88, 0.56, 0.14), 0.3)
			_add_box_uv(st_ind, Vector3(hw * 2.3 + 3.0, 1.5, 1.6), r_xf.translated_local(Vector3(0, 8.6, 0)), Color(0.72, 0.76, 0.80), 0.2)

	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = get_tex("res://assets/textures/industrial_metal_albedo.png")
	var inorm := get_tex("res://assets/textures/industrial_metal_normal.png")
	if inorm != null:
		mat.normal_enabled = true
		mat.normal_texture = inorm
	mat.metallic = 0.48
	mat.roughness = 0.46
	st_ind.generate_normals()
	st_ind.set_material(mat)
	var mi := MeshInstance3D.new()
	mi.name = "IndustrialComplex3D"
	mi.mesh = st_ind.commit()
	mi.visibility_range_end = 560.0
	root.add_child(mi)


static func _build_coastal_landmarks(root: Node3D, terrain: Node3D, stations: Array[Dictionary], apron_offset: int, ocean_side: int, rng: RandomNumberGenerator, is_tropical: bool) -> void:
	var st_lm := SurfaceTool.new()
	st_lm.begin(Mesh.PRIMITIVE_TRIANGLES)
	var land_side := -ocean_side if ocean_side != 0 else 1

	# Scenic coastal lighthouse + resort cabanas / cliffside villas on the inland terrace!
	for i in range(apron_offset + 10, stations.size() - 10, 16):
		var st := stations[i]
		if int(st["bridge_zone_id"]) >= 0:
			continue
		var hw := float(st["half_width"])
		var flat_fwd := Vector3(st["fwd"].x, 0.0, st["fwd"].z).normalized()
		if flat_fwd.length_squared() < 0.1:
			flat_fwd = Vector3(0, 0, 1)
		var left_v := Vector3.UP.cross(flat_fwd).normalized()
		var b := Basis(left_v, Vector3.UP, flat_fwd).orthonormalized()

		var lat := float(land_side) * (hw + rng.randf_range(12.0, 22.0))
		var g: Dictionary = terrain.call("sample_ground_at_station", float(i), lat)
		var xf := Transform3D(b, (g["pos"] as Vector3) - Vector3(0.0, 3.0, 0.0))

		if i == apron_offset + 26:
			# Iconic Red & White Coastal Lighthouse!
			for band in range(5):
				var bc := Color(0.92, 0.18, 0.14) if (band % 2 == 0) else Color(0.96, 0.97, 0.99)
				_add_box_uv(st_lm, Vector3(4.2 - float(band) * 0.35, 4.2, 4.2 - float(band) * 0.35), xf.translated_local(Vector3(0, 3.0 + float(band) * 4.1, 0)), bc, 0.4)
			_add_box_uv(st_lm, Vector3(3.2, 2.4, 3.2), xf.translated_local(Vector3(0, 24.2, 0)), Color(1.0, 0.92, 0.46), 0.4)
		elif is_tropical:
			# Tropical tiki beach resort bungalow with pitched thatched gable roof
			_add_box_uv(st_lm, Vector3(7.0, 5.5, 7.0), xf.translated_local(Vector3(0, 3.2, 0)), Color(0.76, 0.58, 0.36), 0.4)
			var rl := xf.translated_local(Vector3(-2.0, 6.9, 0)) * Transform3D(Basis(Vector3.FORWARD, 0.55), Vector3.ZERO)
			var rr := xf.translated_local(Vector3(2.0, 6.9, 0)) * Transform3D(Basis(Vector3.FORWARD, -0.55), Vector3.ZERO)
			_add_box_uv(st_lm, Vector3(4.8, 0.38, 8.0), rl, Color(0.68, 0.52, 0.24), 0.4)
			_add_box_uv(st_lm, Vector3(4.8, 0.38, 8.0), rr, Color(0.68, 0.52, 0.24), 0.4)
		else:
			# Modern white Mediterranean cliffside villa
			_add_box_uv(st_lm, Vector3(10.0, 7.5, 9.0), xf.translated_local(Vector3(0, 4.2, 0)), Color(0.95, 0.94, 0.91), 0.4)
			_add_box_uv(st_lm, Vector3(9.4, 1.8, 8.6), xf.translated_local(Vector3(0, 6.4, 0)), Color(0.24, 0.66, 0.92), 0.4)

	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.72
	st_lm.generate_normals()
	st_lm.set_material(mat)
	var mi := MeshInstance3D.new()
	mi.name = "CoastalLandmarks3D"
	mi.mesh = st_lm.commit()
	mi.visibility_range_end = 520.0
	root.add_child(mi)


static func _build_jungle_ruins_and_totems(root: Node3D, terrain: Node3D, stations: Array[Dictionary], apron_offset: int, rng: RandomNumberGenerator) -> void:
	var st_ruin := SurfaceTool.new()
	st_ruin.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Moss-covered ancient stepped stone jungle pyramids & carved archway pillars!
	for i in range(apron_offset + 10, stations.size() - 10, 18):
		var st := stations[i]
		if int(st["bridge_zone_id"]) >= 0 or int(st["water_zone_id"]) >= 0:
			continue
		var hw := float(st["half_width"])
		var flat_fwd := Vector3(st["fwd"].x, 0.0, st["fwd"].z).normalized()
		if flat_fwd.length_squared() < 0.1:
			flat_fwd = Vector3(0, 0, 1)
		var left_v := Vector3.UP.cross(flat_fwd).normalized()
		var b := Basis(left_v, Vector3.UP, flat_fwd).orthonormalized()

		var side := 1.0 if ((i / 18) % 2 == 0) else -1.0
		var lat := side * (hw + rng.randf_range(16.0, 28.0))
		var g: Dictionary = terrain.call("sample_ground_at_station", float(i), lat)
		var xf := Transform3D(b, (g["pos"] as Vector3) - Vector3(0.0, 4.0, 0.0))
		for tier in range(4):
			var w := 18.0 - float(tier) * 3.6
			_add_box_uv(st_ruin, Vector3(w, 3.6, w), xf.translated_local(Vector3(0, 2.5 + float(tier) * 3.5, 0)), Color(0.46, 0.54, 0.42), 0.15)

	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = get_tex("res://assets/textures/rock_cliff_albedo.png")
	mat.roughness = 0.88
	st_ruin.generate_normals()
	st_ruin.set_material(mat)
	var mi := MeshInstance3D.new()
	mi.name = "JungleTempleRuins3D"
	mi.mesh = st_ruin.commit()
	mi.visibility_range_end = 480.0
	root.add_child(mi)


static func _add_box_uv(st: SurfaceTool, sz: Vector3, xf: Transform3D, col: Color, uv_scale: float) -> void:
	var hx := sz.x * 0.5
	var hy := sz.y * 0.5
	var hz := sz.z * 0.5
	var faces := [
		[Vector3(-hx, -hy, hz), Vector3(hx, -hy, hz), Vector3(hx, hy, hz), Vector3(-hx, hy, hz), sz.x, sz.y],
		[Vector3(hx, -hy, -hz), Vector3(-hx, -hy, -hz), Vector3(-hx, hy, -hz), Vector3(hx, hy, -hz), sz.x, sz.y],
		[Vector3(hx, -hy, hz), Vector3(hx, -hy, -hz), Vector3(hx, hy, -hz), Vector3(hx, hy, hz), sz.z, sz.y],
		[Vector3(-hx, -hy, -hz), Vector3(-hx, -hy, hz), Vector3(-hx, hy, hz), Vector3(-hx, hy, -hz), sz.z, sz.y],
		[Vector3(-hx, hy, hz), Vector3(hx, hy, hz), Vector3(hx, hy, -hz), Vector3(-hx, hy, -hz), sz.x, sz.z],
		[Vector3(-hx, -hy, -hz), Vector3(hx, -hy, -hz), Vector3(hx, -hy, hz), Vector3(-hx, -hy, hz), sz.x, sz.z],
	]
	for f in faces:
		var p0: Vector3 = xf * (f[0] as Vector3)
		var p1: Vector3 = xf * (f[1] as Vector3)
		var p2: Vector3 = xf * (f[2] as Vector3)
		var p3: Vector3 = xf * (f[3] as Vector3)
		var u_max: float = float(f[4]) * uv_scale
		var v_max: float = float(f[5]) * uv_scale
		st.set_color(col)
		st.set_uv(Vector2(0.0, v_max)); st.add_vertex(p0)
		st.set_uv(Vector2(u_max, v_max)); st.add_vertex(p1)
		st.set_uv(Vector2(u_max, 0.0)); st.add_vertex(p2)
		st.set_uv(Vector2(0.0, v_max)); st.add_vertex(p0)
		st.set_uv(Vector2(u_max, 0.0)); st.add_vertex(p2)
		st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(p3)
