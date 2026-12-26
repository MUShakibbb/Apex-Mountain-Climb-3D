class_name VehicleMeshFactory
extends RefCounted

# High-FPS batched 3D vehicle & off-road tire mesh builder.
# Optimization: Bakes each entire knobby wheel (carcass + 12 3D tread lugs + alloy rim + spokes)
# into a SINGLE cached 1-draw-call ArrayMesh (cutting wheel draw calls by 19x for 60+ FPS multiplayer!),
# and builds bespoke 3D God-Tier bodywork for NASRULLAH, MAHIR, and SAKIB.

static var _wheel_mesh_cache: Dictionary = {}
static var _strut_mesh_cache: Dictionary = {}


static func build_vehicle_body(spec: Dictionary) -> Dictionary:
	var root := Node3D.new()
	root.name = "VehicleBodyVisual"

	var style := String(spec.get("body_style", spec.get("id", "jeep")))
	var csize: Vector3 = spec.get("chassis_size", Vector3(1.9, 0.75, 4.1))
	var p_col: Color = spec.get("primary_color", Color(0.85, 0.20, 0.16))
	var s_col: Color = spec.get("secondary_color", Color(0.10, 0.11, 0.13))
	var a_col: Color = spec.get("accent_color", Color(1.0, 0.76, 0.16))
	var is_god := bool(spec.get("is_god_tier", false))

	var paint_mat := StandardMaterial3D.new()
	paint_mat.albedo_color = p_col
	paint_mat.metallic = 0.52 if is_god else 0.30
	paint_mat.roughness = 0.24 if is_god else 0.36

	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = s_col
	trim_mat.metallic = 0.22
	trim_mat.roughness = 0.68

	var metal_mat := StandardMaterial3D.new()
	metal_mat.albedo_color = Color(0.72, 0.76, 0.80)
	metal_mat.metallic = 0.82
	metal_mat.roughness = 0.26

	var accent_mat := StandardMaterial3D.new()
	accent_mat.albedo_color = a_col
	accent_mat.metallic = 0.45
	accent_mat.roughness = 0.28
	if is_god:
		accent_mat.emission_enabled = true
		accent_mat.emission = a_col
		accent_mat.emission_energy_multiplier = 0.85

	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_color = Color(0.08, 0.13, 0.20, 0.88)
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_mat.metallic = 0.70
	glass_mat.roughness = 0.10

	var headlight_mat := StandardMaterial3D.new()
	headlight_mat.albedo_color = Color(1.0, 0.98, 0.90)
	headlight_mat.emission_enabled = true
	headlight_mat.emission = a_col.lerp(Color(1.0, 0.96, 0.85), 0.65)
	headlight_mat.emission_energy_multiplier = 2.8 if is_god else 2.2

	var brake_mat := StandardMaterial3D.new()
	brake_mat.albedo_color = Color(0.88, 0.08, 0.08)
	brake_mat.emission_enabled = true
	brake_mat.emission = Color(1.0, 0.12, 0.08)
	brake_mat.emission_energy_multiplier = 0.45

	var reverse_mat := StandardMaterial3D.new()
	reverse_mat.albedo_color = Color(0.85, 0.88, 0.92)
	reverse_mat.emission_enabled = false
	reverse_mat.emission = Color(0.95, 0.98, 1.0)
	reverse_mat.emission_energy_multiplier = 0.0

	var half_wb := float(spec.get("wheelbase", 2.85)) * 0.5
	# Reinforced chassis frame & axles
	_add_box(root, Vector3(csize.x * 0.68, 0.18, csize.z * 0.92), Vector3(0.0, 0.04, 0.0), trim_mat)
	_add_box(root, Vector3(csize.x * 0.84, 0.11, 0.13), Vector3(0.0, -0.14, half_wb), trim_mat)
	_add_box(root, Vector3(csize.x * 0.84, 0.11, 0.13), Vector3(0.0, -0.14, -half_wb), trim_mat)

	match style:
		"god_nasrullah":
			_build_god_nasrullah(root, csize, half_wb, paint_mat, trim_mat, metal_mat, accent_mat, glass_mat, headlight_mat, brake_mat, reverse_mat)
		"god_mahir":
			_build_god_mahir(root, csize, half_wb, paint_mat, trim_mat, metal_mat, accent_mat, glass_mat, headlight_mat, brake_mat, reverse_mat)
		"god_sakib":
			_build_god_sakib(root, csize, half_wb, paint_mat, trim_mat, metal_mat, accent_mat, glass_mat, headlight_mat, brake_mat, reverse_mat)
		"suv":
			_build_suv_geometry(root, csize, half_wb, paint_mat, trim_mat, metal_mat, accent_mat, glass_mat, headlight_mat, brake_mat, reverse_mat)
		"pickup":
			_build_pickup_geometry(root, csize, half_wb, paint_mat, trim_mat, metal_mat, accent_mat, glass_mat, headlight_mat, brake_mat, reverse_mat)
		_:
			_build_jeep_geometry(root, csize, half_wb, paint_mat, trim_mat, metal_mat, accent_mat, glass_mat, headlight_mat, brake_mat, reverse_mat)

	# 3D Roof/Tail Nameplate Banner for the 3 God-Tier Signature Cars!
	if is_god:
		var plate := Label3D.new()
		plate.text = String(spec.get("name", "GOD"))
		plate.font_size = 54
		plate.pixel_size = 0.0065
		plate.modulate = a_col.lightened(0.25)
		plate.outline_size = 12
		plate.outline_modulate = Color(0.03, 0.04, 0.06, 0.96)
		plate.position = Vector3(0.0, 1.48, -0.25)
		plate.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		# Face backward (-Z) toward chase camera!
		plate.rotation.y = PI
		root.add_child(plate)

	return {
		"root": root,
		"brake_mat": brake_mat,
		"reverse_mat": reverse_mat,
	}


static func _build_god_nasrullah(root: Node3D, csize: Vector3, half_wb: float, paint_mat: Material, trim_mat: Material, metal_mat: Material, accent_mat: Material, glass_mat: Material, hl_mat: Material, brk_mat: Material, rev_mat: Material) -> void:
	# NASRULLAH STORM COMMANDER: Widebody Armored Mega-Raptor 4x4 with twin turbo stacks, river snorkel & quad roof lasers
	_add_box(root, Vector3(csize.x * 0.92, 0.54, csize.z * 0.94), Vector3(0.0, 0.40, 0.0), paint_mat)
	_add_box(root, Vector3(csize.x * 0.62, 0.16, csize.z * 0.30), Vector3(0.0, 0.72, csize.z * 0.28), trim_mat) # Supercharger cowl
	_add_box(root, Vector3(csize.x * 0.42, 0.06, csize.z * 0.26), Vector3(0.0, 0.81, csize.z * 0.28), accent_mat)
	# Armored command cabin
	_add_box(root, Vector3(csize.x * 0.86, 0.56, csize.z * 0.42), Vector3(0.0, 0.94, -0.06), paint_mat)
	_add_box(root, Vector3(csize.x * 0.78, 0.40, 0.09), Vector3(0.0, 0.96, csize.z * 0.16), glass_mat, Vector3(-0.34, 0.0, 0.0))
	_add_box(root, Vector3(csize.x * 0.88, 0.36, csize.z * 0.34), Vector3(0.0, 0.97, -0.06), glass_mat)
	# Raised river-wading snorkel on right pillar + twin chrome exhaust stacks + slanted trophy bed
	_add_box(root, Vector3(0.11, 0.68, 0.12), Vector3(-csize.x * 0.45, 0.98, csize.z * 0.18), trim_mat)
	for sgn in [-1.0, 1.0]:
		var s: float = float(sgn)
		_add_cyl(root, 0.07, 1.18, Vector3(s * csize.x * 0.36, 0.88, -csize.z * 0.26), Vector3.ZERO, metal_mat)
		_add_box(root, Vector3(0.22, 0.18, 1.12), Vector3(s * csize.x * 0.50, 0.44, half_wb), trim_mat)
		_add_box(root, Vector3(0.22, 0.18, 1.12), Vector3(s * csize.x * 0.50, 0.44, -half_wb), trim_mat)
		_add_box(root, Vector3(0.06, 0.06, 1.06), Vector3(s * csize.x * 0.56, 0.46, half_wb), accent_mat)
		_add_box(root, Vector3(0.06, 0.06, 1.06), Vector3(s * csize.x * 0.56, 0.46, -half_wb), accent_mat)
	# Roof laser bar + predator bullbar + full-width cyber tail lightbar
	_add_box(root, Vector3(csize.x * 0.78, 0.11, 0.14), Vector3(0.0, 1.27, 0.42), hl_mat)
	_add_box(root, Vector3(csize.x * 0.98, 0.26, 0.26), Vector3(0.0, 0.26, csize.z * 0.49), trim_mat)
	_add_box(root, Vector3(csize.x * 0.74, 0.10, 0.09), Vector3(0.0, 0.56, csize.z * 0.48), accent_mat)
	_add_box(root, Vector3(csize.x * 0.88, 0.16, 0.09), Vector3(0.0, 0.58, -csize.z * 0.48), brk_mat)
	_add_box(root, Vector3(csize.x * 0.44, 0.09, 0.09), Vector3(0.0, 0.42, -csize.z * 0.48), rev_mat)


static func _build_god_mahir(root: Node3D, csize: Vector3, half_wb: float, paint_mat: Material, trim_mat: Material, metal_mat: Material, accent_mat: Material, glass_mat: Material, hl_mat: Material, brk_mat: Material, rev_mat: Material) -> void:
	# MAHIR PHANTOM EVO: Sleek Wide-Track Rally-Raid Trophy Hyper-Coupe with aero wing & glowing neon viper blades
	_add_box(root, Vector3(csize.x * 0.88, 0.44, csize.z * 0.92), Vector3(0.0, 0.38, 0.0), paint_mat)
	_add_box(root, Vector3(csize.x * 0.76, 0.18, csize.z * 0.36), Vector3(0.0, 0.62, csize.z * 0.25), paint_mat, Vector3(0.10, 0.0, 0.0))
	# Fastback carbon rally cockpit + roof intake scoop
	_add_box(root, Vector3(csize.x * 0.78, 0.48, csize.z * 0.48), Vector3(0.0, 0.84, -0.10), trim_mat)
	_add_box(root, Vector3(csize.x * 0.72, 0.36, 0.09), Vector3(0.0, 0.86, 0.78), glass_mat, Vector3(-0.48, 0.0, 0.0))
	_add_box(root, Vector3(0.38, 0.14, 0.54), Vector3(0.0, 1.12, -0.05), accent_mat) # Roof air intake
	# High-downforce Trophy Raid Rear Wing!
	_add_box(root, Vector3(csize.x * 0.96, 0.07, 0.34), Vector3(0.0, 1.18, -csize.z * 0.42), accent_mat, Vector3(0.14, 0.0, 0.0))
	for sgn in [-1.0, 1.0]:
		var s: float = float(sgn)
		_add_box(root, Vector3(0.07, 0.44, 0.24), Vector3(s * csize.x * 0.38, 0.96, -csize.z * 0.40), trim_mat)
		_add_box(root, Vector3(0.24, 0.15, 1.06), Vector3(s * csize.x * 0.49, 0.44, half_wb), trim_mat)
		_add_box(root, Vector3(0.24, 0.15, 1.06), Vector3(s * csize.x * 0.49, 0.44, -half_wb), trim_mat)
		_add_box(root, Vector3(0.28, 0.12, 0.10), Vector3(s * 0.62, 0.52, csize.z * 0.46), hl_mat)
	# Dual angled trophy spare wheel deck + brake/reverse strip
	_add_cyl(root, 0.42, 0.30, Vector3(0.0, 0.68, -csize.z * 0.34), Vector3(0.88, 0.0, 0.0), trim_mat)
	_add_cyl(root, 0.20, 0.32, Vector3(0.0, 0.68, -csize.z * 0.34), Vector3(0.88, 0.0, 0.0), metal_mat)
	_add_box(root, Vector3(csize.x * 0.84, 0.13, 0.09), Vector3(0.0, 0.50, -csize.z * 0.47), brk_mat)
	_add_box(root, Vector3(csize.x * 0.38, 0.08, 0.09), Vector3(0.0, 0.36, -csize.z * 0.47), rev_mat)


static func _build_god_sakib(root: Node3D, csize: Vector3, half_wb: float, paint_mat: Material, trim_mat: Material, metal_mat: Material, accent_mat: Material, glass_mat: Material, hl_mat: Material, brk_mat: Material, rev_mat: Material) -> void:
	# SAKIB APEX TITAN X: Flagship Crimson-Obsidian & Molten Gold Hyper-4x4 with twin gold intercooler scoops, halo roof bar & aero roll-buttresses
	_add_box(root, Vector3(csize.x * 0.90, 0.50, csize.z * 0.93), Vector3(0.0, 0.40, 0.0), paint_mat)
	_add_box(root, Vector3(csize.x * 0.56, 0.16, csize.z * 0.34), Vector3(0.0, 0.70, csize.z * 0.26), trim_mat)
	# Twin golden hood power strakes
	for sgn in [-1.0, 1.0]:
		var s: float = float(sgn)
		_add_box(root, Vector3(0.11, 0.06, csize.z * 0.32), Vector3(s * 0.22, 0.79, csize.z * 0.26), accent_mat)
	# Sculpted Hyper-SUV Cockpit + Golden Exo-Buttresses
	_add_box(root, Vector3(csize.x * 0.84, 0.54, csize.z * 0.46), Vector3(0.0, 0.90, -0.06), trim_mat)
	_add_box(root, Vector3(csize.x * 0.80, 0.08, csize.z * 0.44), Vector3(0.0, 1.19, -0.06), paint_mat)
	_add_box(root, Vector3(csize.x * 0.76, 0.38, 0.09), Vector3(0.0, 0.92, 0.86), glass_mat, Vector3(-0.38, 0.0, 0.0))
	_add_box(root, Vector3(csize.x * 0.86, 0.34, csize.z * 0.36), Vector3(0.0, 0.94, -0.06), glass_mat)
	for sgn in [-1.0, 1.0]:
		var s: float = float(sgn)
		# Golden flying buttress roll-bars to rear deck
		_add_cyl(root, 0.055, 1.15, Vector3(s * csize.x * 0.36, 0.90, -csize.z * 0.32), Vector3(0.58, 0.0, 0.0), accent_mat)
		_add_box(root, Vector3(0.24, 0.17, 1.10), Vector3(s * csize.x * 0.50, 0.44, half_wb), trim_mat)
		_add_box(root, Vector3(0.24, 0.17, 1.10), Vector3(s * csize.x * 0.50, 0.44, -half_wb), trim_mat)
		_add_box(root, Vector3(0.06, 0.06, 1.04), Vector3(s * csize.x * 0.56, 0.46, half_wb), accent_mat)
		_add_box(root, Vector3(0.06, 0.06, 1.04), Vector3(s * csize.x * 0.56, 0.46, -half_wb), accent_mat)
	# Overhead molten-gold LED lightbar + armored front winch splitter + quad gold exhaust tips
	_add_box(root, Vector3(csize.x * 0.76, 0.11, 0.12), Vector3(0.0, 1.26, 0.54), hl_mat)
	_add_box(root, Vector3(csize.x * 0.96, 0.24, 0.24), Vector3(0.0, 0.24, csize.z * 0.48), trim_mat)
	_add_box(root, Vector3(csize.x * 0.64, 0.10, 0.14), Vector3(0.0, 0.24, csize.z * 0.53), accent_mat)
	for sgn in [-1.0, 1.0]:
		var s: float = float(sgn)
		_add_box(root, Vector3(0.30, 0.14, 0.10), Vector3(s * 0.64, 0.54, csize.z * 0.47), hl_mat)
	_add_box(root, Vector3(csize.x * 0.88, 0.15, 0.09), Vector3(0.0, 0.56, -csize.z * 0.47), brk_mat)
	_add_box(root, Vector3(csize.x * 0.42, 0.09, 0.09), Vector3(0.0, 0.40, -csize.z * 0.47), rev_mat)


static func _build_jeep_geometry(root: Node3D, csize: Vector3, half_wb: float, paint_mat: Material, trim_mat: Material, metal_mat: Material, accent_mat: Material, glass_mat: Material, hl_mat: Material, brk_mat: Material, rev_mat: Material) -> void:
	_add_box(root, Vector3(csize.x * 0.86, 0.48, csize.z * 0.90), Vector3(0.0, 0.36, -0.04), paint_mat)
	_add_box(root, Vector3(csize.x * 0.78, 0.22, csize.z * 0.36), Vector3(0.0, 0.64, csize.z * 0.24), paint_mat)
	_add_box(root, Vector3(csize.x * 0.76, 0.38, 0.08), Vector3(0.0, 0.52, csize.z * 0.43), trim_mat)
	for sgn in [-1.0, 1.0]:
		var s: float = float(sgn)
		_add_cyl(root, 0.13, 0.08, Vector3(s * 0.54, 0.55, csize.z * 0.45), Vector3(PI * 0.5, 0.0, 0.0), hl_mat)
		_add_box(root, Vector3(0.20, 0.14, 0.92), Vector3(s * csize.x * 0.48, 0.42, half_wb), trim_mat)
		_add_box(root, Vector3(0.20, 0.14, 0.92), Vector3(s * csize.x * 0.48, 0.42, -half_wb), trim_mat)
		_add_cyl(root, 0.045, 0.68, Vector3(s * csize.x * 0.36, 0.92, -0.35), Vector3.ZERO, trim_mat)
		_add_cyl(root, 0.045, 1.48, Vector3(s * csize.x * 0.36, 1.22, -0.38), Vector3(PI * 0.5, 0.0, 0.0), trim_mat)
		_add_box(root, Vector3(0.18, 0.22, 0.08), Vector3(s * csize.x * 0.36, 0.52, -csize.z * 0.46), brk_mat)
		_add_box(root, Vector3(0.14, 0.09, 0.09), Vector3(s * csize.x * 0.36, 0.38, -csize.z * 0.46), rev_mat)
	_add_box(root, Vector3(csize.x * 0.98, 0.18, 0.24), Vector3(0.0, 0.22, csize.z * 0.49), trim_mat)
	_add_box(root, Vector3(0.46, 0.14, 0.18), Vector3(0.0, 0.34, csize.z * 0.51), accent_mat)
	_add_box(root, Vector3(csize.x * 0.80, 0.54, 0.08), Vector3(0.0, 0.96, 0.32), paint_mat, Vector3(-0.26, 0.0, 0.0))
	_add_box(root, Vector3(csize.x * 0.70, 0.42, 0.10), Vector3(0.0, 0.97, 0.32), glass_mat, Vector3(-0.26, 0.0, 0.0))
	_add_cyl(root, 0.39, 0.25, Vector3(0.0, 0.64, -csize.z * 0.49), Vector3(PI * 0.5, 0.0, 0.0), trim_mat)
	_add_cyl(root, 0.18, 0.27, Vector3(0.0, 0.64, -csize.z * 0.49), Vector3(PI * 0.5, 0.0, 0.0), metal_mat)


static func _build_suv_geometry(root: Node3D, csize: Vector3, half_wb: float, paint_mat: Material, trim_mat: Material, metal_mat: Material, _accent_mat: Material, glass_mat: Material, hl_mat: Material, brk_mat: Material, rev_mat: Material) -> void:
	_add_box(root, Vector3(csize.x * 0.92, 0.52, csize.z * 0.94), Vector3(0.0, 0.38, 0.0), paint_mat)
	_add_box(root, Vector3(csize.x * 0.88, 0.16, csize.z * 0.30), Vector3(0.0, 0.68, csize.z * 0.29), paint_mat)
	_add_box(root, Vector3(csize.x * 0.84, 0.58, csize.z * 0.58), Vector3(0.0, 0.92, -0.34), paint_mat)
	_add_box(root, Vector3(csize.x * 0.78, 0.46, 0.08), Vector3(0.0, 0.94, 0.92), glass_mat, Vector3(-0.42, 0.0, 0.0))
	_add_box(root, Vector3(csize.x * 0.86, 0.38, csize.z * 0.50), Vector3(0.0, 0.96, -0.34), glass_mat)
	_add_box(root, Vector3(csize.x * 0.78, 0.08, csize.z * 0.48), Vector3(0.0, 1.25, -0.36), trim_mat)
	_add_box(root, Vector3(0.96, 0.12, 0.10), Vector3(0.0, 1.31, 0.66), hl_mat)
	_add_box(root, Vector3(csize.x * 0.62, 0.28, 0.08), Vector3(0.0, 0.50, csize.z * 0.47), metal_mat)
	_add_box(root, Vector3(csize.x * 0.96, 0.22, 0.22), Vector3(0.0, 0.24, csize.z * 0.48), trim_mat)
	for sgn in [-1.0, 1.0]:
		var s: float = float(sgn)
		_add_box(root, Vector3(0.28, 0.16, 0.09), Vector3(s * 0.68, 0.54, csize.z * 0.47), hl_mat)
		_add_box(root, Vector3(0.16, 0.14, 0.98), Vector3(s * csize.x * 0.48, 0.38, half_wb), trim_mat)
		_add_box(root, Vector3(0.16, 0.14, 0.98), Vector3(s * csize.x * 0.48, 0.38, -half_wb), trim_mat)
		_add_box(root, Vector3(0.22, 0.09, 0.09), Vector3(s * 0.58, 0.45, -csize.z * 0.47), rev_mat)
	_add_box(root, Vector3(csize.x * 0.84, 0.14, 0.08), Vector3(0.0, 0.58, -csize.z * 0.47), brk_mat)


static func _build_pickup_geometry(root: Node3D, csize: Vector3, half_wb: float, paint_mat: Material, trim_mat: Material, metal_mat: Material, _accent_mat: Material, glass_mat: Material, hl_mat: Material, brk_mat: Material, rev_mat: Material) -> void:
	_add_box(root, Vector3(csize.x * 0.92, 0.58, csize.z * 0.34), Vector3(0.0, 0.44, csize.z * 0.31), paint_mat)
	_add_box(root, Vector3(csize.x * 0.90, 1.06, csize.z * 0.31), Vector3(0.0, 0.68, csize.z * 0.01), paint_mat)
	_add_box(root, Vector3(csize.x * 0.82, 0.42, 0.09), Vector3(0.0, 0.98, csize.z * 0.17), glass_mat, Vector3(-0.30, 0.0, 0.0))
	_add_box(root, Vector3(csize.x * 0.92, 0.38, csize.z * 0.25), Vector3(0.0, 0.98, csize.z * 0.01), glass_mat)
	_add_box(root, Vector3(csize.x * 0.90, 0.20, csize.z * 0.36), Vector3(0.0, 0.26, -csize.z * 0.31), trim_mat)
	_add_box(root, Vector3(csize.x * 0.88, 0.44, 0.12), Vector3(0.0, 0.50, -csize.z * 0.48), paint_mat)
	_add_box(root, Vector3(csize.x * 0.68, 0.40, 0.10), Vector3(0.0, 0.50, csize.z * 0.48), metal_mat)
	_add_box(root, Vector3(csize.x * 0.98, 0.24, 0.24), Vector3(0.0, 0.22, csize.z * 0.49), metal_mat)
	for sgn in [-1.0, 1.0]:
		var s: float = float(sgn)
		_add_box(root, Vector3(0.16, 0.44, csize.z * 0.36), Vector3(s * csize.x * 0.41, 0.50, -csize.z * 0.31), paint_mat)
		_add_cyl(root, 0.065, 1.15, Vector3(s * csize.x * 0.36, 0.86, -csize.z * 0.16), Vector3.ZERO, metal_mat)
		_add_box(root, Vector3(0.18, 0.15, 1.04), Vector3(s * csize.x * 0.48, 0.40, half_wb), trim_mat)
		_add_box(root, Vector3(0.18, 0.15, 1.04), Vector3(s * csize.x * 0.48, 0.40, -half_wb), trim_mat)
		_add_box(root, Vector3(0.24, 0.24, 0.10), Vector3(s * 0.74, 0.52, csize.z * 0.48), hl_mat)
		_add_box(root, Vector3(0.16, 0.32, 0.09), Vector3(s * csize.x * 0.41, 0.52, -csize.z * 0.49), brk_mat)
		_add_box(root, Vector3(0.16, 0.10, 0.09), Vector3(s * csize.x * 0.41, 0.33, -csize.z * 0.49), rev_mat)


static func build_wheel_mesh(radius: float, width: float, rim_color: Color, _is_left: bool) -> Node3D:
	# 1-DRAW-CALL BATCHED WHEEL MESH! Merges carcass, 12 knobby tread blocks, alloy rim, and spokes into 1 ArrayMesh!
	var hub := Node3D.new()
	hub.name = "WheelVisual"

	var cache_key := "%.2f_%.2f_%s" % [radius, width, rim_color.to_html(false)]
	var baked_mesh: ArrayMesh
	if _wheel_mesh_cache.has(cache_key):
		baked_mesh = _wheel_mesh_cache[cache_key]
	else:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

		var rot_z90 := Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3.ZERO) # Align cylinder Y to X-axis
		var tire_cyl := CylinderMesh.new()
		tire_cyl.top_radius = radius * 0.95
		tire_cyl.bottom_radius = radius * 0.95
		tire_cyl.height = width
		tire_cyl.radial_segments = 14
		tire_cyl.rings = 1
		_append_prim_to_st(st, tire_cyl, Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), Vector3.ZERO), Color(0.12, 0.12, 0.13))

		var lug_box := BoxMesh.new()
		lug_box.size = Vector3(width * 0.94, radius * 0.11, radius * 0.19)
		for i in range(12):
			var ang := (float(i) / 12.0) * TAU
			var xf := Transform3D(Basis(Vector3(1, 0, 0), -ang), Vector3(0.0, cos(ang) * radius * 0.95, sin(ang) * radius * 0.95))
			_append_prim_to_st(st, lug_box, xf, Color(0.07, 0.07, 0.08))

		var rim_cyl := CylinderMesh.new()
		rim_cyl.top_radius = radius * 0.55
		rim_cyl.bottom_radius = radius * 0.55
		rim_cyl.height = width * 1.03
		rim_cyl.radial_segments = 12
		rim_cyl.rings = 1
		_append_prim_to_st(st, rim_cyl, Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), Vector3.ZERO), rim_color)

		var spoke_box := BoxMesh.new()
		spoke_box.size = Vector3(width * 1.07, radius * 0.98, radius * 0.13)
		for s in range(3):
			var sxf := Transform3D(Basis(Vector3(1, 0, 0), float(s) * (PI / 3.0)), Vector3.ZERO)
			_append_prim_to_st(st, spoke_box, sxf, rim_color.lightened(0.22))

		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.roughness = 0.68
		mat.metallic = 0.22
		st.set_material(mat)
		baked_mesh = st.commit()
		_wheel_mesh_cache[cache_key] = baked_mesh

	var mi := MeshInstance3D.new()
	mi.mesh = baked_mesh
	hub.add_child(mi)
	return hub


static func build_suspension_strut(coil_color: Color) -> Node3D:
	# 1-DRAW-CALL BATCHED COILOVER STRUT!
	var strut := Node3D.new()
	strut.name = "SuspensionStrut"

	var key := coil_color.to_html(false)
	var baked: ArrayMesh
	if _strut_mesh_cache.has(key):
		baked = _strut_mesh_cache[key]
	else:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var scyl := CylinderMesh.new()
		scyl.top_radius = 0.032
		scyl.bottom_radius = 0.032
		scyl.height = 0.55
		scyl.radial_segments = 6
		scyl.rings = 1
		_append_prim_to_st(st, scyl, Transform3D.IDENTITY, Color(0.75, 0.78, 0.82))

		var ring_mesh := CylinderMesh.new()
		ring_mesh.top_radius = 0.068
		ring_mesh.bottom_radius = 0.068
		ring_mesh.height = 0.034
		ring_mesh.radial_segments = 8
		ring_mesh.rings = 1
		for r in range(4):
			_append_prim_to_st(st, ring_mesh, Transform3D(Basis.IDENTITY, Vector3(0.0, -0.14 + float(r) * 0.09, 0.0)), coil_color)

		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.metallic = 0.50
		mat.roughness = 0.35
		st.set_material(mat)
		baked = st.commit()
		_strut_mesh_cache[key] = baked

	var mi := MeshInstance3D.new()
	mi.mesh = baked
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	strut.add_child(mi)
	return strut


static func _append_prim_to_st(st: SurfaceTool, prim: PrimitiveMesh, xf: Transform3D, col: Color) -> void:
	var arr := prim.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var b := xf.basis
	if indices.size() > 0:
		for idx in indices:
			st.set_color(col)
			st.set_normal((b * norms[idx]).normalized())
			st.add_vertex(xf * verts[idx])
	else:
		for i in range(verts.size()):
			st.set_color(col)
			st.set_normal((b * norms[i]).normalized())
			st.add_vertex(xf * verts[i])


static func _add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.rotation = rot
	mi.material_override = mat
	parent.add_child(mi)
	return mi


static func _add_cyl(parent: Node3D, radius: float, height: float, pos: Vector3, rot: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = 10
	cm.rings = 1
	mi.mesh = cm
	mi.position = pos
	mi.rotation = rot
	mi.material_override = mat
	parent.add_child(mi)
	return mi
