class_name VehicleMeshFactory
extends RefCounted

# High-Detail, Ultra-High-FPS Batched 3D Automotive & Wheel Mesh Factory (v3.0):
# - Bakes sculpted 45-to-75-part exotic/luxury bodywork (sloped supercar wedges, kidney/Pantheon/horseshoe grilles,
#   side mirrors, flared arches, spoilers, exhaust pipes, roof scoops) into a SINGLE 1-draw-call Opaque ArrayMesh
#   + 1 Glass ArrayMesh + 1 Soft Oval Contact Shadow (eliminating real-time shadow GPU bottlenecks on budget phones!)
# - Includes Twin 3D Blue/Violet Nitrous Afterburner Flame Jets and double-sided Motorsport Display Nameplates!

static var _wheel_mesh_cache: Dictionary = {}
static var _strut_mesh_cache: Dictionary = {}
static var _contact_shadow_tex: ImageTexture
static var _display_font: Font


static func _get_display_font() -> Font:
	if _display_font == null:
		if ResourceLoader.exists("res://assets/fonts/Montserrat-BlackItalic.ttf"):
			_display_font = load("res://assets/fonts/Montserrat-BlackItalic.ttf") as Font
		else:
			_display_font = ThemeDB.fallback_font
	return _display_font


static func _get_contact_shadow_texture() -> ImageTexture:
	if _contact_shadow_tex != null:
		return _contact_shadow_tex
	var sz := 64
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	for y in range(sz):
		var ny := (float(y) / float(sz - 1)) * 2.0 - 1.0
		for x in range(sz):
			var nx := (float(x) / float(sz - 1)) * 2.0 - 1.0
			var r := sqrt(nx * nx + ny * ny)
			var alpha := clampf(pow(maxf(0.0, 1.0 - r), 1.65) * 0.68, 0.0, 0.68)
			img.set_pixel(x, y, Color(0.01, 0.02, 0.04, alpha))
	_contact_shadow_tex = ImageTexture.create_from_image(img)
	return _contact_shadow_tex


static func build_vehicle_body(spec: Dictionary) -> Dictionary:
	var root := Node3D.new()
	root.name = "VehicleBodyVisual"

	var style := String(spec.get("body_style", spec.get("id", "sakib")))
	var csize: Vector3 = spec.get("chassis_size", Vector3(2.0, 0.70, 4.4))
	var half_wb := float(spec.get("wheelbase", 2.85)) * 0.5
	var p_col: Color = spec.get("primary_color", Color(0.86, 0.12, 0.16))
	var s_col: Color = spec.get("secondary_color", Color(0.08, 0.09, 0.11))
	var a_col: Color = spec.get("accent_color", Color(1.0, 0.78, 0.16))
	var is_god := bool(spec.get("is_god_tier", false))

	var chrome_col := Color(0.82, 0.86, 0.92)
	var dark_grill_col := Color(0.05, 0.06, 0.08)

	# 1. Single Batched Opaque Automotive Body SurfaceTool (1 Draw Call for entire sculpted car body!)
	var st_body := SurfaceTool.new()
	st_body.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 2. Single Batched Tinted Glass SurfaceTool
	var st_glass := SurfaceTool.new()
	st_glass.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Underbody aero floorpan, front/rear differentials & axle housings
	_st_box(st_body, Vector3(csize.x * 0.74, 0.15, csize.z * 0.90), Vector3(0.0, 0.06, 0.0), dark_grill_col)
	_st_box(st_body, Vector3(csize.x * 0.84, 0.10, 0.12), Vector3(0.0, -0.13, half_wb), dark_grill_col)
	_st_box(st_body, Vector3(csize.x * 0.84, 0.10, 0.12), Vector3(0.0, -0.13, -half_wb), dark_grill_col)

	var exhaust_positions: Array[Vector3] = []

	match style:
		"god_sakib", "god_nasrullah", "god_mahir":
			exhaust_positions = _bake_god_hyper_4x4(st_body, st_glass, style, csize, half_wb, p_col, s_col, a_col, chrome_col, dark_grill_col)
		"lamborghini", "mclaren", "bugatti":
			exhaust_positions = _bake_exotic_supercar(st_body, st_glass, style, csize, half_wb, p_col, s_col, a_col, chrome_col, dark_grill_col)
		"porsche", "bmw":
			exhaust_positions = _bake_rally_gt_coupe(st_body, st_glass, style, csize, half_wb, p_col, s_col, a_col, chrome_col, dark_grill_col)
		"rolls_royce", "g63":
			exhaust_positions = _bake_luxury_flagship_suv(st_body, st_glass, style, csize, half_wb, p_col, s_col, a_col, chrome_col, dark_grill_col)
		"pickup":
			exhaust_positions = _bake_trophy_pickup(st_body, st_glass, csize, half_wb, p_col, s_col, a_col, chrome_col, dark_grill_col)
		_:
			exhaust_positions = _bake_rubicon_jeep(st_body, st_glass, csize, half_wb, p_col, s_col, a_col, chrome_col, dark_grill_col)

	var body_mat := ShaderMaterial.new()
	body_mat.shader = preload("res://shaders/vehicle_pbr_paint.gdshader")
	body_mat.set_shader_parameter("wetness", 0.0)
	body_mat.set_shader_parameter("trail_dust_amount", 0.10 if style in ["lamborghini", "mclaren", "bugatti", "rolls_royce", "porsche", "bmw"] else 0.22)
	st_body.set_material(body_mat)

	var body_mi := MeshInstance3D.new()
	body_mi.name = "SculptedChassisMesh"
	body_mi.mesh = st_body.commit()
	root.add_child(body_mi)

	var glass_mat := StandardMaterial3D.new()
	glass_mat.vertex_color_use_as_albedo = true
	glass_mat.albedo_color = Color(0.06, 0.11, 0.17, 0.78)
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_mat.metallic = 0.0
	glass_mat.roughness = 0.05
	glass_mat.clearcoat_enabled = true
	glass_mat.clearcoat = 1.0
	glass_mat.clearcoat_roughness = 0.04
	st_glass.set_material(glass_mat)

	var glass_mi := MeshInstance3D.new()
	glass_mi.name = "TintedCanopyGlass"
	glass_mi.mesh = st_glass.commit()
	glass_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(glass_mi)

	# 3. Ultra-Fast Ground Contact Blob Shadow (makes every car look grounded at 60 FPS even with shadows OFF!)
	var shadow_quad := QuadMesh.new()
	shadow_quad.size = Vector2(csize.x * 1.28, csize.z * 1.18)
	shadow_quad.orientation = PlaneMesh.FACE_Y
	var sh_mat := StandardMaterial3D.new()
	sh_mat.albedo_texture = _get_contact_shadow_texture()
	sh_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sh_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var mount_y := float(spec.get("wheel_mount_y", -0.21))
	var rest_len := float(spec.get("wheel_rest_length", 0.28)) * 0.74
	var w_rad := float(spec.get("wheel_radius", 0.48))
	var ground_local_y := mount_y - rest_len - w_rad + 0.05
	var shadow_mi := MeshInstance3D.new()
	shadow_mi.name = "FastContactShadow"
	shadow_mi.mesh = shadow_quad
	shadow_mi.material_override = sh_mat
	shadow_mi.position = Vector3(0.0, ground_local_y, 0.0)
	shadow_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(shadow_mi)

	# 4. Dynamic Emissive Headlights, Full-Width LED Brake Bar & Reverse Lamps
	var hl_mat := StandardMaterial3D.new()
	hl_mat.albedo_color = Color(1.0, 0.98, 0.92)
	hl_mat.emission_enabled = true
	hl_mat.emission = a_col.lerp(Color(1.0, 0.97, 0.90), 0.72)
	hl_mat.emission_energy_multiplier = 2.6

	var hl_y := 0.35 if style in ["lamborghini", "mclaren", "bugatti"] else 0.46
	var hl_z := csize.z * (0.445 if style in ["lamborghini", "mclaren", "bugatti"] else 0.485)
	for sgn in [-1.0, 1.0]:
		var s: float = float(sgn)
		_add_emissive_box(root, Vector3(0.30, 0.07, 0.09), Vector3(s * csize.x * 0.33, hl_y, hl_z), hl_mat)
	if is_god or style in ["porsche", "g63", "pickup", "jeep"]:
		var rbar := _add_emissive_box(root, Vector3(csize.x * 0.68, 0.07, 0.10), Vector3(0.0, csize.y + 0.46, 0.36), hl_mat)
		rbar.name = "RoofLightBarMesh"

	var brake_mat := StandardMaterial3D.new()
	brake_mat.albedo_color = Color(0.92, 0.08, 0.10)
	brake_mat.emission_enabled = true
	brake_mat.emission = Color(1.0, 0.10, 0.08)
	brake_mat.emission_energy_multiplier = 0.50
	_add_emissive_box(root, Vector3(csize.x * 0.84, 0.10, 0.08), Vector3(0.0, 0.52, -csize.z * 0.488), brake_mat)

	var reverse_mat := StandardMaterial3D.new()
	reverse_mat.albedo_color = Color(0.88, 0.92, 0.96)
	reverse_mat.emission_enabled = false
	reverse_mat.emission = Color(0.96, 0.99, 1.0)
	reverse_mat.emission_energy_multiplier = 0.0
	_add_emissive_box(root, Vector3(csize.x * 0.36, 0.07, 0.08), Vector3(0.0, 0.39, -csize.z * 0.488), reverse_mat)

	# 5. Twin 3D Nitrous Afterburner Flame Cones (ignite dynamically when Nitro Boost fires!)
	var nitro_root := Node3D.new()
	nitro_root.name = "NitroAfterburnerJets"
	nitro_root.visible = false
	var flame_outer_mat := StandardMaterial3D.new()
	flame_outer_mat.albedo_color = Color(0.08, 0.76, 1.0, 0.84)
	flame_outer_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flame_outer_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame_outer_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var flame_core_mat := StandardMaterial3D.new()
	flame_core_mat.albedo_color = Color(0.92, 0.98, 1.0, 0.96)
	flame_core_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flame_core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	if exhaust_positions.is_empty():
		exhaust_positions = [
			Vector3(0.46, 0.24, -csize.z * 0.49),
			Vector3(-0.46, 0.24, -csize.z * 0.49),
		]

	for ep in exhaust_positions:
		var outer_cone := CylinderMesh.new()
		outer_cone.top_radius = 0.015
		outer_cone.bottom_radius = 0.13
		outer_cone.height = 1.05
		outer_cone.radial_segments = 10
		var o_mi := MeshInstance3D.new()
		o_mi.mesh = outer_cone
		o_mi.material_override = flame_outer_mat
		o_mi.position = ep + Vector3(0.0, 0.0, -0.52)
		o_mi.rotation.x = -PI * 0.5
		o_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		nitro_root.add_child(o_mi)

		var core_cone := CylinderMesh.new()
		core_cone.top_radius = 0.008
		core_cone.bottom_radius = 0.065
		core_cone.height = 0.56
		core_cone.radial_segments = 8
		var c_mi := MeshInstance3D.new()
		c_mi.mesh = core_cone
		c_mi.material_override = flame_core_mat
		c_mi.position = ep + Vector3(0.0, 0.0, -0.28)
		c_mi.rotation.x = -PI * 0.5
		c_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		nitro_root.add_child(c_mi)
	root.add_child(nitro_root)

	# 6. Double-Sided Crisp Motorsport Display Badge on God-Tier & Exotic Roofs (never reads backwards!)
	var badge_text := String(spec.get("name", "APEX")).split(" ")[0].to_upper()
	if is_god:
		for rot_y in [PI, 0.0]:
			var plate := Label3D.new()
			plate.font = _get_display_font()
			plate.text = badge_text
			plate.font_size = 54
			plate.pixel_size = 0.0058
			plate.modulate = a_col.lightened(0.25)
			plate.outline_size = 12
			plate.outline_modulate = Color(0.02, 0.03, 0.06, 0.96)
			plate.position = Vector3(0.0, csize.y + 0.68, -0.14 + (0.02 if rot_y == 0.0 else -0.02))
			plate.double_sided = false
			plate.rotation.y = float(rot_y)
			root.add_child(plate)

	return {
		"root": root,
		"brake_mat": brake_mat,
		"reverse_mat": reverse_mat,
		"nitro_jets": nitro_root,
		"exhaust_positions": exhaust_positions,
	}


static func _bake_god_hyper_4x4(st: SurfaceTool, st_glass: SurfaceTool, style: String, csize: Vector3, half_wb: float, p_col: Color, s_col: Color, a_col: Color, chrome: Color, dark: Color) -> Array[Vector3]:
	# Sculpted multi-angle hyper-offroader body + sloped aero hood + widebody fender flares + side mirrors + wing
	_st_box(st, Vector3(csize.x * 0.88, 0.36, csize.z * 0.92), Vector3(0.0, 0.34, 0.0), p_col)
	_st_box(st, Vector3(csize.x * 0.82, 0.20, csize.z * 0.42), Vector3(0.0, 0.56, csize.z * 0.24), p_col, Vector3(0.11, 0.0, 0.0))
	_st_box(st, Vector3(csize.x * 0.50, 0.12, csize.z * 0.30), Vector3(0.0, 0.68, csize.z * 0.24), s_col, Vector3(0.08, 0.0, 0.0))
	# Twin glowing hood power strakes & front predator splitter
	for sgn in [-1.0, 1.0]:
		var s: float = float(sgn)
		_st_box(st, Vector3(0.09, 0.05, csize.z * 0.28), Vector3(s * 0.20, 0.74, csize.z * 0.24), a_col, Vector3(0.08, 0.0, 0.0))
		# Sculpted side mirrors
		_st_box(st, Vector3(0.18, 0.10, 0.12), Vector3(s * csize.x * 0.49, 0.76, 0.52), p_col)
		# Widebody sculpted trapezoid wheel arches + rock sliders
		_st_fender_arch(st, Vector3(s * csize.x * 0.48, 0.42, half_wb), 1.12, 0.24, s_col, a_col, s)
		_st_fender_arch(st, Vector3(s * csize.x * 0.48, 0.42, -half_wb), 1.12, 0.24, s_col, a_col, s)
		_st_box(st, Vector3(0.14, 0.09, half_wb * 1.12), Vector3(s * csize.x * 0.46, 0.18, 0.0), s_col)

	# Sleek angled cockpit + panoramic tinted glass
	_st_box(st, Vector3(csize.x * 0.80, 0.46, csize.z * 0.46), Vector3(0.0, 0.82, -0.08), s_col)
	_st_box(st, Vector3(csize.x * 0.76, 0.07, csize.z * 0.43), Vector3(0.0, 1.07, -0.08), p_col)
	_st_box(st_glass, Vector3(csize.x * 0.74, 0.36, 0.07), Vector3(0.0, 0.84, csize.z * 0.17), Color.WHITE, Vector3(-0.44, 0.0, 0.0))
	_st_box(st_glass, Vector3(csize.x * 0.82, 0.30, csize.z * 0.36), Vector3(0.0, 0.86, -0.08), Color.WHITE)

	# Front armored bullbar, winch & mesh grille slats
	_st_box(st, Vector3(csize.x * 0.94, 0.22, 0.20), Vector3(0.0, 0.24, csize.z * 0.47), s_col)
	_st_box(st, Vector3(csize.x * 0.58, 0.16, 0.08), Vector3(0.0, 0.46, csize.z * 0.48), dark)
	_st_box(st, Vector3(csize.x * 0.54, 0.06, 0.12), Vector3(0.0, 0.22, csize.z * 0.51), a_col)

	# Style-specific signature Aero & Exhausts
	if style == "god_nasrullah":
		_st_box(st, Vector3(0.10, 0.62, 0.11), Vector3(-csize.x * 0.43, 0.92, 0.55), s_col) # River snorkel
		for sgn in [-1.0, 1.0]:
			_st_cyl(st, 0.065, 1.05, Vector3(float(sgn) * csize.x * 0.35, 0.82, -csize.z * 0.25), Vector3.ZERO, chrome)
	elif style == "god_mahir":
		_st_box(st, Vector3(0.34, 0.12, 0.48), Vector3(0.0, 1.13, -0.05), a_col) # Roof rally scoop
		_st_box(st, Vector3(csize.x * 0.96, 0.06, 0.32), Vector3(0.0, 1.14, -csize.z * 0.42), a_col, Vector3(0.15, 0.0, 0.0))
		for sgn in [-1.0, 1.0]:
			_st_box(st, Vector3(0.06, 0.42, 0.22), Vector3(float(sgn) * csize.x * 0.37, 0.90, -csize.z * 0.40), s_col)
	else: # god_sakib golden flying buttresses + active GT wing
		for sgn in [-1.0, 1.0]:
			_st_cyl(st, 0.05, 1.10, Vector3(float(sgn) * csize.x * 0.35, 0.82, -csize.z * 0.31), Vector3(0.58, 0.0, 0.0), a_col)
		_st_box(st, Vector3(csize.x * 0.90, 0.06, 0.26), Vector3(0.0, 0.96, -csize.z * 0.44), a_col, Vector3(0.12, 0.0, 0.0))

	# Rear diffuser & quad chrome exhaust tips
	_st_box(st, Vector3(csize.x * 0.84, 0.16, 0.14), Vector3(0.0, 0.22, -csize.z * 0.47), dark)
	for x_off in [-0.52, -0.38, 0.38, 0.52]:
		_st_cyl(st, 0.052, 0.18, Vector3(float(x_off), 0.23, -csize.z * 0.49), Vector3(PI * 0.5, 0.0, 0.0), chrome)

	return [
		Vector3(0.45, 0.23, -csize.z * 0.52),
		Vector3(-0.45, 0.23, -csize.z * 0.52),
	]


static func _bake_exotic_supercar(st: SurfaceTool, st_glass: SurfaceTool, style: String, csize: Vector3, half_wb: float, p_col: Color, s_col: Color, a_col: Color, chrome: Color, dark: Color) -> Array[Vector3]:
	# Low-slung mid-engine aerodynamic supercar wedge (Lamborghini Sterrato / McLaren 765LT / Bugatti Chiron)
	_st_box(st, Vector3(csize.x * 0.90, 0.26, csize.z * 0.90), Vector3(0.0, 0.26, 0.0), p_col)
	# Sharp plunging supercar nose cone
	_st_box(st, Vector3(csize.x * 0.84, 0.18, csize.z * 0.36), Vector3(0.0, 0.36, csize.z * 0.28), p_col, Vector3(0.22, 0.0, 0.0))
	# Carbon front splitter & side aero blades
	_st_box(st, Vector3(csize.x * 0.94, 0.05, 0.26), Vector3(0.0, 0.14, csize.z * 0.44), s_col)
	_st_box(st, Vector3(csize.x * 0.92, 0.04, 0.06), Vector3(0.0, 0.15, csize.z * 0.51), a_col)

	# Teardrop mid-engine cockpit canopy + sharply raked windshield
	_st_box(st, Vector3(csize.x * 0.72, 0.34, csize.z * 0.42), Vector3(0.0, 0.58, 0.02), s_col if style == "mclaren" else p_col)
	_st_box(st_glass, Vector3(csize.x * 0.68, 0.34, 0.06), Vector3(0.0, 0.58, csize.z * 0.24), Color.WHITE, Vector3(-0.72, 0.0, 0.0))
	_st_box(st_glass, Vector3(csize.x * 0.74, 0.24, csize.z * 0.32), Vector3(0.0, 0.60, 0.02), Color.WHITE)

	# Mid-engine louvered decklid + side cooling intakes
	_st_box(st, Vector3(csize.x * 0.84, 0.22, csize.z * 0.34), Vector3(0.0, 0.46, -csize.z * 0.26), s_col if style == "bugatti" else p_col, Vector3(-0.10, 0.0, 0.0))
	for louver in range(4):
		_st_box(st, Vector3(csize.x * 0.44, 0.04, 0.08), Vector3(0.0, 0.60 - float(louver) * 0.03, -0.45 - float(louver) * 0.22), dark)

	for sgn in [-1.0, 1.0]:
		var s: float = float(sgn)
		_st_box(st, Vector3(0.14, 0.18, 0.58), Vector3(s * csize.x * 0.45, 0.38, -0.22), dark) # Side air scoop!
		_st_box(st, Vector3(0.18, 0.08, 0.12), Vector3(s * csize.x * 0.47, 0.58, 0.46), p_col) # Aero mirror
		_st_fender_arch(st, Vector3(s * csize.x * 0.47, 0.34, half_wb), 1.02, 0.21, s_col, a_col, s)
		_st_fender_arch(st, Vector3(s * csize.x * 0.47, 0.36, -half_wb), 1.06, 0.22, s_col, a_col, s)

	if style == "lamborghini":
		# Sterrato roof intake snorkel + rally hood light pods + rear diffuser fins
		_st_box(st, Vector3(0.26, 0.12, 0.52), Vector3(0.0, 0.80, -0.06), s_col)
		_st_box(st, Vector3(0.22, 0.05, 0.12), Vector3(0.22, 0.38, csize.z * 0.48), chrome)
		_st_box(st, Vector3(0.22, 0.05, 0.12), Vector3(-0.22, 0.38, csize.z * 0.48), chrome)
		_st_box(st, Vector3(csize.x * 0.90, 0.05, 0.24), Vector3(0.0, 0.78, -csize.z * 0.44), s_col, Vector3(0.12, 0.0, 0.0))
	elif style == "mclaren":
		# 765LT active longtail carbon wing + high-mount quad titanium exhausts
		_st_box(st, Vector3(csize.x * 0.94, 0.05, 0.30), Vector3(0.0, 0.84, -csize.z * 0.43), s_col, Vector3(0.16, 0.0, 0.0))
		for sgn in [-1.0, 1.0]:
			_st_box(st, Vector3(0.05, 0.28, 0.16), Vector3(float(sgn) * 0.38, 0.68, -csize.z * 0.41), s_col)
	elif style == "bugatti":
		# Signature Bugatti Horseshoe front chrome grille + dorsal W16 aero spine fin + C-line accent!
		_st_box(st, Vector3(0.38, 0.26, 0.10), Vector3(0.0, 0.28, csize.z * 0.485), chrome)
		_st_box(st, Vector3(0.28, 0.20, 0.11), Vector3(0.0, 0.26, csize.z * 0.49), dark)
		_st_box(st, Vector3(0.05, 0.22, 0.95), Vector3(0.0, 0.74, -0.58), a_col)
		for sgn in [-1.0, 1.0]:
			_st_box(st, Vector3(0.06, 0.38, 0.82), Vector3(float(sgn) * csize.x * 0.45, 0.50, -0.02), a_col)

	# Rear GT diffuser + twin central/wide titanium exhausts
	_st_box(st, Vector3(csize.x * 0.86, 0.16, 0.14), Vector3(0.0, 0.20, -csize.z * 0.47), dark)
	var ex_x := 0.24 if style in ["mclaren", "bugatti"] else 0.48
	var ex_y := 0.44 if style == "mclaren" else 0.23
	for sgn in [-1.0, 1.0]:
		_st_cyl(st, 0.06, 0.18, Vector3(float(sgn) * ex_x, ex_y, -csize.z * 0.49), Vector3(PI * 0.5, 0.0, 0.0), chrome)

	return [
		Vector3(ex_x, ex_y, -csize.z * 0.52),
		Vector3(-ex_x, ex_y, -csize.z * 0.52),
	]


static func _bake_rally_gt_coupe(st: SurfaceTool, st_glass: SurfaceTool, style: String, csize: Vector3, half_wb: float, p_col: Color, s_col: Color, a_col: Color, chrome: Color, dark: Color) -> Array[Vector3]:
	# Porsche 911 Dakar & BMW M4 Dakar XDrive
	_st_box(st, Vector3(csize.x * 0.88, 0.34, csize.z * 0.92), Vector3(0.0, 0.32, 0.0), p_col)
	if style == "porsche":
		# Sloping 911 bonnet with white rally stripe + oval 911 frog-eye headlamp pods + whale-tail spoiler + Dakar roof basket!
		_st_box(st, Vector3(csize.x * 0.82, 0.18, csize.z * 0.34), Vector3(0.0, 0.46, csize.z * 0.27), s_col, Vector3(0.18, 0.0, 0.0))
		_st_box(st, Vector3(0.32, 0.04, csize.z * 0.34), Vector3(0.0, 0.56, csize.z * 0.27), a_col, Vector3(0.18, 0.0, 0.0))
		for sgn in [-1.0, 1.0]:
			_st_cyl(st, 0.13, 0.14, Vector3(float(sgn) * csize.x * 0.33, 0.50, csize.z * 0.42), Vector3(1.15, 0.0, 0.0), chrome)
		# Sloping 911 fastback roofline
		_st_box(st, Vector3(csize.x * 0.76, 0.38, csize.z * 0.42), Vector3(0.0, 0.68, -0.02), p_col)
		_st_box(st, Vector3(csize.x * 0.74, 0.24, csize.z * 0.30), Vector3(0.0, 0.58, -csize.z * 0.28), p_col, Vector3(-0.34, 0.0, 0.0))
		# Classic 911 Dakar Whale-Tail Wing + Safari Roof Basket
		_st_box(st, Vector3(csize.x * 0.84, 0.07, 0.28), Vector3(0.0, 0.68, -csize.z * 0.43), s_col, Vector3(0.14, 0.0, 0.0))
		_st_box(st, Vector3(csize.x * 0.66, 0.08, 0.78), Vector3(0.0, 0.92, -0.02), dark)
	else:
		# BMW M4 Competition Dakar: Muscular power-dome hood, iconic vertical Twin-Kidney Grille, carbon roof & M wing!
		_st_box(st, Vector3(csize.x * 0.84, 0.20, csize.z * 0.36), Vector3(0.0, 0.48, csize.z * 0.26), p_col, Vector3(0.08, 0.0, 0.0))
		_st_box(st, Vector3(csize.x * 0.42, 0.06, csize.z * 0.28), Vector3(0.0, 0.59, csize.z * 0.24), p_col)
		# Iconic BMW Vertical Twin-Kidney Grille
		for sgn in [-1.0, 1.0]:
			_st_box(st, Vector3(0.20, 0.30, 0.09), Vector3(float(sgn) * 0.13, 0.36, csize.z * 0.475), chrome)
			_st_box(st, Vector3(0.16, 0.26, 0.10), Vector3(float(sgn) * 0.13, 0.36, csize.z * 0.48), dark)
		# Coupe cabin with M-Carbon roof + M-Sport GT wing
		_st_box(st, Vector3(csize.x * 0.78, 0.38, csize.z * 0.44), Vector3(0.0, 0.70, -0.05), p_col)
		_st_box(st, Vector3(csize.x * 0.74, 0.05, csize.z * 0.40), Vector3(0.0, 0.91, -0.05), dark)
		_st_box(st, Vector3(csize.x * 0.86, 0.05, 0.22), Vector3(0.0, 0.78, -csize.z * 0.44), dark, Vector3(0.14, 0.0, 0.0))

	_st_box(st_glass, Vector3(csize.x * 0.70, 0.32, 0.06), Vector3(0.0, 0.70, csize.z * 0.18), Color.WHITE, Vector3(-0.52, 0.0, 0.0))
	_st_box(st_glass, Vector3(csize.x * 0.78, 0.26, csize.z * 0.34), Vector3(0.0, 0.71, -0.05), Color.WHITE)

	for sgn in [-1.0, 1.0]:
		var s: float = float(sgn)
		_st_box(st, Vector3(0.17, 0.09, 0.11), Vector3(s * csize.x * 0.47, 0.66, 0.44), dark)
		_st_fender_arch(st, Vector3(s * csize.x * 0.46, 0.36, half_wb), 1.02, 0.20, dark, a_col, s)
		_st_fender_arch(st, Vector3(s * csize.x * 0.46, 0.36, -half_wb), 1.04, 0.20, dark, a_col, s)

	_st_box(st, Vector3(csize.x * 0.82, 0.15, 0.12), Vector3(0.0, 0.21, -csize.z * 0.47), dark)
	for x_off in [-0.46, -0.34, 0.34, 0.46]:
		_st_cyl(st, 0.048, 0.16, Vector3(float(x_off), 0.22, -csize.z * 0.49), Vector3(PI * 0.5, 0.0, 0.0), chrome)

	return [
		Vector3(0.40, 0.22, -csize.z * 0.52),
		Vector3(-0.40, 0.22, -csize.z * 0.52),
	]


static func _bake_luxury_flagship_suv(st: SurfaceTool, st_glass: SurfaceTool, style: String, csize: Vector3, half_wb: float, p_col: Color, s_col: Color, a_col: Color, chrome: Color, dark: Color) -> Array[Vector3]:
	# Rolls-Royce Cullinan Black Badge V12 & Mercedes-AMG G63 4x4²
	_st_box(st, Vector3(csize.x * 0.92, 0.48, csize.z * 0.94), Vector3(0.0, 0.40, 0.0), p_col)

	if style == "rolls_royce":
		# Two-Tone Satin Silver Rolls-Royce Bonnet + Vertical Chrome Pantheon Waterfall Grille + Spirit of Ecstasy!
		_st_box(st, Vector3(csize.x * 0.78, 0.12, csize.z * 0.34), Vector3(0.0, 0.68, csize.z * 0.28), s_col)
		_st_box(st, Vector3(0.76, 0.40, 0.10), Vector3(0.0, 0.48, csize.z * 0.475), chrome)
		for slat in range(-4, 5):
			_st_box(st, Vector3(0.035, 0.34, 0.11), Vector3(float(slat) * 0.075, 0.47, csize.z * 0.48), dark)
		# Spirit of Ecstasy hood ornament!
		_st_box(st, Vector3(0.04, 0.11, 0.06), Vector3(0.0, 0.77, csize.z * 0.45), chrome, Vector3(-0.35, 0.0, 0.0))
		# Mandarin Gold luxury coachline along both flanks
		for sgn in [-1.0, 1.0]:
			_st_box(st, Vector3(0.03, 0.03, csize.z * 0.86), Vector3(float(sgn) * csize.x * 0.465, 0.56, 0.0), a_col)
		# stately coach-door luxury cabin
		_st_box(st, Vector3(csize.x * 0.86, 0.52, csize.z * 0.56), Vector3(0.0, 0.88, -0.22), p_col)
		_st_box(st, Vector3(csize.x * 0.80, 0.06, csize.z * 0.52), Vector3(0.0, 1.15, -0.22), s_col)
	else:
		# Mercedes-AMG G63 4x4²: Upright boxy military-luxury heritage cabin, chrome bullbar, round LED halos & rear spare cover!
		_st_box(st, Vector3(csize.x * 0.86, 0.14, csize.z * 0.32), Vector3(0.0, 0.68, csize.z * 0.28), p_col)
		_st_box(st, Vector3(csize.x * 0.88, 0.58, csize.z * 0.58), Vector3(0.0, 0.92, -0.22), p_col)
		_st_box(st, Vector3(csize.x * 0.84, 0.06, csize.z * 0.56), Vector3(0.0, 1.22, -0.22), s_col)
		_st_box(st, Vector3(0.84, 0.28, 0.09), Vector3(0.0, 0.48, csize.z * 0.475), dark)
		_st_box(st, Vector3(0.96, 0.26, 0.16), Vector3(0.0, 0.34, csize.z * 0.51), chrome) # AMG Bullbar
		# Iconic G-Wagon rear door spare wheel carrier
		_st_cyl(st, 0.44, 0.24, Vector3(0.18, 0.72, -csize.z * 0.50), Vector3(PI * 0.5, 0.0, 0.0), p_col)
		_st_cyl(st, 0.38, 0.26, Vector3(0.18, 0.72, -csize.z * 0.50), Vector3(PI * 0.5, 0.0, 0.0), chrome)

	_st_box(st_glass, Vector3(csize.x * 0.78, 0.42, 0.07), Vector3(0.0, 0.90, csize.z * 0.08), Color.WHITE, Vector3(-0.30, 0.0, 0.0))
	_st_box(st_glass, Vector3(csize.x * 0.88, 0.36, csize.z * 0.48), Vector3(0.0, 0.91, -0.23), Color.WHITE)

	for sgn in [-1.0, 1.0]:
		var s: float = float(sgn)
		_st_box(st, Vector3(0.18, 0.11, 0.12), Vector3(s * csize.x * 0.50, 0.78, 0.38), s_col)
		_st_fender_arch(st, Vector3(s * csize.x * 0.47, 0.40, half_wb), 1.08, 0.22, s_col, a_col, s)
		_st_fender_arch(st, Vector3(s * csize.x * 0.47, 0.40, -half_wb), 1.08, 0.22, s_col, a_col, s)
		_st_box(st, Vector3(0.16, 0.07, half_wb * 1.18), Vector3(s * csize.x * 0.48, 0.16, 0.0), chrome)

	for x_off in [-0.54, 0.54]:
		_st_cyl(st, 0.055, 0.18, Vector3(float(x_off), 0.22, -csize.z * 0.49), Vector3(PI * 0.5, 0.0, 0.0), chrome)

	return [
		Vector3(0.54, 0.22, -csize.z * 0.52),
		Vector3(-0.54, 0.22, -csize.z * 0.52),
	]


static func _bake_trophy_pickup(st: SurfaceTool, st_glass: SurfaceTool, csize: Vector3, half_wb: float, p_col: Color, s_col: Color, a_col: Color, chrome: Color, dark: Color) -> Array[Vector3]:
	_st_box(st, Vector3(csize.x * 0.90, 0.46, csize.z * 0.54), Vector3(0.0, 0.40, csize.z * 0.20), p_col)
	_st_box(st, Vector3(csize.x * 0.52, 0.12, csize.z * 0.26), Vector3(0.0, 0.68, csize.z * 0.30), s_col)
	_st_box(st, Vector3(csize.x * 0.84, 0.50, csize.z * 0.34), Vector3(0.0, 0.86, csize.z * 0.06), p_col)
	_st_box(st_glass, Vector3(csize.x * 0.76, 0.38, 0.07), Vector3(0.0, 0.88, csize.z * 0.24), Color.WHITE, Vector3(-0.34, 0.0, 0.0))
	_st_box(st_glass, Vector3(csize.x * 0.86, 0.34, csize.z * 0.24), Vector3(0.0, 0.88, csize.z * 0.05), Color.WHITE)
	# Baja Trophy Bed + Angled Spare Tire + Sports Roll-Bar
	_st_box(st, Vector3(csize.x * 0.88, 0.14, csize.z * 0.40), Vector3(0.0, 0.26, -csize.z * 0.26), dark)
	for sgn in [-1.0, 1.0]:
		var s: float = float(sgn)
		_st_box(st, Vector3(0.14, 0.42, csize.z * 0.40), Vector3(s * csize.x * 0.42, 0.48, -csize.z * 0.26), p_col)
		_st_cyl(st, 0.05, 1.08, Vector3(s * csize.x * 0.34, 0.82, -csize.z * 0.18), Vector3(0.55, 0.0, 0.0), s_col)
		_st_fender_arch(st, Vector3(s * csize.x * 0.48, 0.40, half_wb), 1.10, 0.24, s_col, a_col, s)
		_st_fender_arch(st, Vector3(s * csize.x * 0.48, 0.40, -half_wb), 1.10, 0.24, s_col, a_col, s)
	_st_cyl(st, 0.44, 0.30, Vector3(0.0, 0.56, -csize.z * 0.28), Vector3(0.85, 0.0, 0.0), dark)
	_st_box(st, Vector3(csize.x * 0.94, 0.24, 0.20), Vector3(0.0, 0.24, csize.z * 0.48), s_col)
	for x_off in [-0.50, 0.50]:
		_st_cyl(st, 0.055, 0.18, Vector3(float(x_off), 0.22, -csize.z * 0.49), Vector3(PI * 0.5, 0.0, 0.0), chrome)
	return [Vector3(0.50, 0.22, -csize.z * 0.52), Vector3(-0.50, 0.22, -csize.z * 0.52)]


static func _bake_rubicon_jeep(st: SurfaceTool, st_glass: SurfaceTool, csize: Vector3, half_wb: float, p_col: Color, s_col: Color, a_col: Color, chrome: Color, dark: Color) -> Array[Vector3]:
	_st_box(st, Vector3(csize.x * 0.86, 0.46, csize.z * 0.90), Vector3(0.0, 0.36, -0.02), p_col)
	_st_box(st, Vector3(csize.x * 0.78, 0.20, csize.z * 0.34), Vector3(0.0, 0.62, csize.z * 0.24), p_col)
	# Iconic 7-slot vertical Jeep grille
	_st_box(st, Vector3(csize.x * 0.74, 0.36, 0.08), Vector3(0.0, 0.50, csize.z * 0.44), p_col)
	for slot in range(-3, 4):
		_st_box(st, Vector3(0.05, 0.24, 0.09), Vector3(float(slot) * 0.12, 0.50, csize.z * 0.445), dark)
	_st_box(st, Vector3(csize.x * 0.80, 0.52, 0.08), Vector3(0.0, 0.92, 0.30), p_col, Vector3(-0.24, 0.0, 0.0))
	_st_box(st_glass, Vector3(csize.x * 0.70, 0.40, 0.10), Vector3(0.0, 0.93, 0.30), Color.WHITE, Vector3(-0.24, 0.0, 0.0))
	# Exposed Safari Roll Cage + Winch Bumper + Spare Tire
	for sgn in [-1.0, 1.0]:
		var s: float = float(sgn)
		_st_cyl(st, 0.045, 0.68, Vector3(s * csize.x * 0.35, 0.90, -0.35), Vector3.ZERO, s_col)
		_st_cyl(st, 0.045, 1.44, Vector3(s * csize.x * 0.35, 1.18, -0.36), Vector3(PI * 0.5, 0.0, 0.0), s_col)
		_st_fender_arch(st, Vector3(s * csize.x * 0.47, 0.40, half_wb), 0.96, 0.22, s_col, a_col, s)
		_st_fender_arch(st, Vector3(s * csize.x * 0.47, 0.40, -half_wb), 0.96, 0.22, s_col, a_col, s)
	_st_box(st, Vector3(csize.x * 0.98, 0.18, 0.22), Vector3(0.0, 0.22, csize.z * 0.48), s_col)
	_st_box(st, Vector3(0.42, 0.14, 0.16), Vector3(0.0, 0.32, csize.z * 0.50), a_col)
	_st_cyl(st, 0.40, 0.24, Vector3(0.0, 0.64, -csize.z * 0.48), Vector3(PI * 0.5, 0.0, 0.0), dark)
	for x_off in [-0.42, 0.42]:
		_st_cyl(st, 0.048, 0.16, Vector3(float(x_off), 0.22, -csize.z * 0.48), Vector3(PI * 0.5, 0.0, 0.0), chrome)
	return [Vector3(0.42, 0.22, -csize.z * 0.51), Vector3(-0.42, 0.22, -csize.z * 0.51)]


static func _st_fender_arch(st: SurfaceTool, center: Vector3, length: float, width: float, col: Color, accent: Color, side_sgn: float) -> void:
	# Multi-piece contoured trapezoid wheel arch flare (top crown + angled front/rear brow + accent blade)
	_st_box(st, Vector3(width, 0.11, length * 0.56), center + Vector3(0.0, 0.12, 0.0), col)
	_st_box(st, Vector3(width * 0.92, 0.10, length * 0.32), center + Vector3(0.0, 0.03, length * 0.36), col, Vector3(0.52, 0.0, 0.0))
	_st_box(st, Vector3(width * 0.92, 0.10, length * 0.32), center + Vector3(0.0, 0.03, -length * 0.36), col, Vector3(-0.52, 0.0, 0.0))
	_st_box(st, Vector3(0.04, 0.04, length * 0.52), center + Vector3(side_sgn * width * 0.50, 0.13, 0.0), accent)


static func build_wheel_mesh(radius: float, width: float, rim_color: Color, is_left: bool, caliper_color: Color = Color(0.95, 0.20, 0.12)) -> Node3D:
	var cache_key := "%.3f_%.3f_%s_%s_%s" % [radius, width, rim_color.to_html(false), caliper_color.to_html(false), str(is_left)]
	if not _wheel_mesh_cache.has(cache_key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

		var rot_z := Basis(Vector3.FORWARD, PI * 0.5)
		# 1. Smooth 22-segment rubber tire carcass + sculpted dual sidewall shoulders
		var carcass := CylinderMesh.new()
		carcass.top_radius = radius * 0.97
		carcass.bottom_radius = radius * 0.97
		carcass.height = width * 0.88
		carcass.radial_segments = 22
		carcass.rings = 1
		_append_prim_to_st(st, carcass, Transform3D(rot_z, Vector3.ZERO), Color(0.10, 0.11, 0.12))

		var shoulder := CylinderMesh.new()
		shoulder.top_radius = radius * 0.91
		shoulder.bottom_radius = radius * 0.91
		shoulder.height = width * 0.98
		shoulder.radial_segments = 22
		shoulder.rings = 1
		_append_prim_to_st(st, shoulder, Transform3D(rot_z, Vector3.ZERO), Color(0.13, 0.14, 0.16))

		# 2. 16 Sculpted all-terrain tread blocks around circumference
		var lug := BoxMesh.new()
		lug.size = Vector3(width * 0.92, radius * 0.075, radius * 0.16)
		var lug_count := 16
		for i in range(lug_count):
			var ang := (float(i) / float(lug_count)) * TAU
			var b := Basis(Vector3.RIGHT, ang)
			var pos := Vector3(0.0, cos(ang) * (radius * 0.955), sin(ang) * (radius * 0.955))
			_append_prim_to_st(st, lug, Transform3D(b, pos), Color(0.07, 0.08, 0.09))

		# 3. Deep-dish alloy outer lip + ventilated steel brake rotor disc + 6 twin Y-spokes + center lock nut
		var lip := CylinderMesh.new()
		lip.top_radius = radius * 0.63
		lip.bottom_radius = radius * 0.63
		lip.height = width * 0.99
		lip.radial_segments = 20
		lip.rings = 1
		_append_prim_to_st(st, lip, Transform3D(rot_z, Vector3.ZERO), rim_color.darkened(0.18))

		var rotor := CylinderMesh.new()
		rotor.top_radius = radius * 0.48
		rotor.bottom_radius = radius * 0.48
		rotor.height = width * 1.00
		rotor.radial_segments = 16
		rotor.rings = 1
		_append_prim_to_st(st, rotor, Transform3D(rot_z, Vector3.ZERO), Color(0.52, 0.55, 0.60))

		var spoke := BoxMesh.new()
		spoke.size = Vector3(width * 1.03, radius * 1.12, radius * 0.085)
		for s in range(5):
			var sb := Basis(Vector3.RIGHT, (float(s) / 5.0) * PI)
			_append_prim_to_st(st, spoke, Transform3D(sb, Vector3.ZERO), rim_color)

		var hub := CylinderMesh.new()
		hub.top_radius = radius * 0.17
		hub.bottom_radius = radius * 0.17
		hub.height = width * 1.06
		hub.radial_segments = 12
		hub.rings = 1
		_append_prim_to_st(st, hub, Transform3D(rot_z, Vector3.ZERO), caliper_color)

		var w_mat := ShaderMaterial.new()
		w_mat.shader = preload("res://shaders/wheel_pbr.gdshader")
		w_mat.set_shader_parameter("wetness", 0.0)
		st.set_material(w_mat)
		_wheel_mesh_cache[cache_key] = st.commit()

	var wheel_root := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = _wheel_mesh_cache[cache_key]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wheel_root.add_child(mi)
	return wheel_root


static func build_suspension_strut(spring_color: Color) -> Node3D:
	var key := spring_color.to_html(false)
	if not _strut_mesh_cache.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

		var rod := CylinderMesh.new()
		rod.top_radius = 0.036
		rod.bottom_radius = 0.036
		rod.height = 0.54
		rod.radial_segments = 8
		rod.rings = 1
		_append_prim_to_st(st, rod, Transform3D.IDENTITY, Color(0.84, 0.87, 0.92))

		var coil := CylinderMesh.new()
		coil.top_radius = 0.072
		coil.bottom_radius = 0.072
		coil.height = 0.34
		coil.radial_segments = 8
		coil.rings = 1
		_append_prim_to_st(st, coil, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.04, 0.0)), spring_color)

		var smat := StandardMaterial3D.new()
		smat.vertex_color_use_as_albedo = true
		smat.metallic = 0.92
		smat.roughness = 0.18
		st.set_material(smat)
		_strut_mesh_cache[key] = st.commit()

	var strut_root := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = _strut_mesh_cache[key]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	strut_root.add_child(mi)
	return strut_root


static func _st_box(st: SurfaceTool, size: Vector3, pos: Vector3, col: Color, rot_rad: Vector3 = Vector3.ZERO) -> void:
	var bm := BoxMesh.new()
	bm.size = size
	var xf := Transform3D(Basis.from_euler(rot_rad), pos)
	_append_prim_to_st(st, bm, xf, col)


static func _st_cyl(st: SurfaceTool, radius: float, height: float, pos: Vector3, rot_rad: Vector3, col: Color) -> void:
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = 12
	cm.rings = 1
	var xf := Transform3D(Basis.from_euler(rot_rad), pos)
	_append_prim_to_st(st, cm, xf, col)


static func _append_prim_to_st(st: SurfaceTool, prim: PrimitiveMesh, xf: Transform3D, col: Color) -> void:
	var arrays := prim.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var b := xf.basis

	if indices.size() > 0:
		for idx in indices:
			st.set_color(col)
			st.set_normal((b * norms[idx]).normalized())
			st.add_vertex(xf * verts[idx])
	else:
		for idx in range(verts.size()):
			st.set_color(col)
			st.set_normal((b * norms[idx]).normalized())
			st.add_vertex(xf * verts[idx])


static func _add_emissive_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi
