class_name CockpitInterior3D
extends Node3D

# v4.0 Realistic First-Person 3D Cockpit Interior & Live Instrument Cluster:
# - Sculpted carbon-fiber & stitched leather dashboard, A-pillars, rearview mirror, side mirrors,
#   and painted front hood visible through the windshield!
# - 3D Flat-Bottom Racing Steering Wheel rotating dynamically with real vehicle.smoothed_steer!
# - 100% Real Telemetry Gauges (NO fake animations!):
#   1. Digital + Analog Needle Speedometer (real speed_kmh)
#   2. RPM Tachometer Needle + 10-LED Shift-Light Strip (real engine_rpm)
#   3. Gear Indicator Display (real R / N / 1..6)
#   4. Nitrous Oxide Bar & Percentage Readout (real nitro_charge & is_nitro_active)
#   5. Pitch/Slope & Traction Status Display

const DRIVER_EYE_LOCAL := Vector3(0.30, 1.16, -0.14)

var vehicle: OffroadVehicle
var steering_wheel_pivot: Node3D
var speed_needle_pivot: Node3D
var rpm_needle_pivot: Node3D
var nitro_bar_fill: MeshInstance3D

var lbl_speed: Label3D
var lbl_rpm: Label3D
var lbl_gear: Label3D
var lbl_nitro: Label3D
var lbl_telemetry: Label3D

var _shift_leds: Array[StandardMaterial3D] = []
var _nitro_fill_mat: StandardMaterial3D


func setup(target: OffroadVehicle) -> void:
	vehicle = target
	for c in get_children():
		c.queue_free()
	_shift_leds.clear()
	visible = false

	if vehicle == null:
		return

	var spec: Dictionary = vehicle.spec
	var p_col: Color = spec.get("primary_color", Color(0.88, 0.14, 0.18))
	var a_col: Color = spec.get("accent_color", Color(1.0, 0.78, 0.16))
	var font := VehicleMeshFactory._get_display_font()

	# 1. Sculpted Low-Profile Carbon-Fiber Dashboard, Hood Nose, Slim A-Pillars & Mirrors (1 Batched Mesh)
	# Exact perspective geometry from DRIVER_EYE_LOCAL (0.30, 1.16, -0.14):
	# - Upper 60% of viewport: 100% open multi-lane road, traffic, skyline & horizon!
	# - Middle-lower (60%-76%): Live backlit 3D Instrument Cluster (10-LED shift strip, needles, Gear, KM/H, RPM, NOS)
	# - Lower-center (76%-99%): Rotating 3D Flat-Bottom Racing Steering Wheel cleanly between LEFT/RIGHT & DRIFT/BRAKE!
	var st_dash := SurfaceTool.new()
	st_dash.begin(Mesh.PRIMITIVE_TRIANGLES)

	var dark_leather := Color(0.11, 0.12, 0.15)
	var carbon_tint := Color(0.22, 0.24, 0.28)
	var stitch_trim := a_col

	# Sloped painted front hood nose visible ahead below windshield horizon (+Z is forward!)
	WorldArchitectureBuilder._add_box_uv(st_dash, Vector3(1.74, 0.12, 1.52), Transform3D(Basis(Vector3.RIGHT, 0.10), Vector3(0.0, 0.66, 1.50)), p_col, 0.5)
	WorldArchitectureBuilder._add_box_uv(st_dash, Vector3(0.20, 0.13, 1.46), Transform3D(Basis(Vector3.RIGHT, 0.10), Vector3(0.0, 0.67, 1.50)), a_col, 0.5)
	for sx in [-1.0, 1.0]:
		WorldArchitectureBuilder._add_box_uv(st_dash, Vector3(0.24, 0.135, 1.38), Transform3D(Basis(Vector3.RIGHT, 0.10), Vector3(sx * 0.68, 0.68, 1.46)), p_col.lightened(0.10), 0.5)
		# Exterior wing mirror housings visible outside left/right A-pillars!
		WorldArchitectureBuilder._add_box_uv(st_dash, Vector3(0.24, 0.14, 0.15), Transform3D(Basis.IDENTITY, Vector3(sx * 1.01, 0.96, 0.68)), p_col, 1.0)
		WorldArchitectureBuilder._add_box_uv(st_dash, Vector3(0.20, 0.11, 0.03), Transform3D(Basis.IDENTITY, Vector3(sx * 1.01, 0.96, 0.60)), Color(0.62, 0.78, 0.92), 1.0)

	# Low-Profile Main Dashboard Deck (top at y = 0.895m)
	WorldArchitectureBuilder._add_box_uv(st_dash, Vector3(1.78, 0.28, 0.58), Transform3D(Basis.IDENTITY, Vector3(0.0, 0.75, 0.66)), dark_leather, 1.4)
	WorldArchitectureBuilder._add_box_uv(st_dash, Vector3(1.76, 0.026, 0.54), Transform3D(Basis.IDENTITY, Vector3(0.0, 0.895, 0.64)), stitch_trim, 1.0)

	# Sleek Left-Hand-Drive Supercar Instrument Binnacle centered at x = +0.30 (top at y = 1.028m)
	WorldArchitectureBuilder._add_box_uv(st_dash, Vector3(0.52, 0.165, 0.24), Transform3D(Basis.IDENTITY, Vector3(0.30, 0.945, 0.59)), carbon_tint, 1.8)
	WorldArchitectureBuilder._add_box_uv(st_dash, Vector3(0.48, 0.138, 0.04), Transform3D(Basis.IDENTITY, Vector3(0.30, 0.942, 0.54)), Color(0.03, 0.04, 0.07), 1.0)

	# Center Infotainment / Telemetry Stack (to driver's right at x = -0.15) & Transmission Tunnel
	WorldArchitectureBuilder._add_box_uv(st_dash, Vector3(0.36, 0.19, 0.11), Transform3D(Basis(Vector3.UP, -0.14), Vector3(-0.15, 0.88, 0.56)), carbon_tint, 1.6)
	WorldArchitectureBuilder._add_box_uv(st_dash, Vector3(0.31, 0.145, 0.03), Transform3D(Basis(Vector3.UP, -0.14), Vector3(-0.15, 0.88, 0.505)), Color(0.04, 0.07, 0.12), 1.0)
	WorldArchitectureBuilder._add_box_uv(st_dash, Vector3(0.32, 0.34, 0.95), Transform3D(Basis.IDENTITY, Vector3(-0.02, 0.45, 0.16)), dark_leather, 1.2)

	# Interior Cabin Floor, Door Cards & Slim Wide-Angle Windshield A-Pillars
	WorldArchitectureBuilder._add_box_uv(st_dash, Vector3(1.80, 0.10, 1.50), Transform3D(Basis.IDENTITY, Vector3(0.0, 0.22, 0.05)), Color(0.07, 0.08, 0.10), 1.0)
	for sx in [-1.0, 1.0]:
		WorldArchitectureBuilder._add_box_uv(st_dash, Vector3(0.09, 0.60, 1.40), Transform3D(Basis.IDENTITY, Vector3(sx * 0.89, 0.55, 0.08)), dark_leather, 1.0)
		var pillar_b := Basis(Vector3.RIGHT, -0.64) * Basis(Vector3.FORWARD, -sx * 0.13)
		WorldArchitectureBuilder._add_box_uv(st_dash, Vector3(0.065, 0.84, 0.072), Transform3D(pillar_b, Vector3(sx * 0.88, 1.20, 0.50)), dark_leather, 1.0)

	# High Panoramic Roof Header & Upper Rearview Mirror (never blocks horizon!)
	WorldArchitectureBuilder._add_box_uv(st_dash, Vector3(1.74, 0.08, 0.34), Transform3D(Basis.IDENTITY, Vector3(0.0, 1.54, 0.16)), dark_leather, 1.0)
	WorldArchitectureBuilder._add_box_uv(st_dash, Vector3(0.24, 0.058, 0.035), Transform3D(Basis(Vector3.UP, 0.10), Vector3(-0.02, 1.44, 0.34)), Color(0.16, 0.20, 0.26), 1.0)

	var dash_mat := StandardMaterial3D.new()
	dash_mat.vertex_color_use_as_albedo = true
	dash_mat.albedo_texture = WorldArchitectureBuilder.get_tex("res://assets/textures/cockpit_carbon_albedo.png")
	var cn := WorldArchitectureBuilder.get_tex("res://assets/textures/cockpit_carbon_normal.png")
	if cn != null:
		dash_mat.normal_enabled = true
		dash_mat.normal_texture = cn
		dash_mat.normal_scale = 0.85
	dash_mat.roughness = 0.42
	dash_mat.metallic = 0.24
	st_dash.generate_normals()
	st_dash.set_material(dash_mat)

	var dash_mi := MeshInstance3D.new()
	dash_mi.name = "CockpitDashboardMesh"
	dash_mi.mesh = st_dash.commit()
	dash_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(dash_mi)

	# Subtle warm cabin instrument ambient light so cockpit looks rich even in pitch-black Tokyo Night / Tunnels!
	var cabin_light := OmniLight3D.new()
	cabin_light.light_color = Color(0.75, 0.88, 1.0)
	cabin_light.light_energy = 0.52
	cabin_light.omni_range = 1.6
	cabin_light.shadow_enabled = false
	cabin_light.position = Vector3(0.18, 1.24, 0.24)
	add_child(cabin_light)

	# 2. Rotating 3D Flat-Bottom Racing Steering Wheel (framed cleanly below cluster, between LEFT/RIGHT & DRIFT!)
	var column_mount := Node3D.new()
	column_mount.position = Vector3(0.30, 0.795, 0.35)
	column_mount.rotation_degrees = Vector3(-16.0, 0.0, 0.0)
	add_child(column_mount)

	steering_wheel_pivot = Node3D.new()
	steering_wheel_pivot.name = "SteeringWheelPivot"
	column_mount.add_child(steering_wheel_pivot)
	steering_wheel_pivot.add_child(_build_3d_steering_wheel_mesh(a_col))

	# 3. Live Backlit 3D Instrument Cluster (Gauges, Needles, Shift-Lights & Digital Readouts!)
	var cluster_root := Node3D.new()
	cluster_root.position = Vector3(0.30, 0.946, 0.515)
	cluster_root.rotation_degrees = Vector3(8.0, 180.0, 0.0)
	cluster_root.scale = Vector3(0.92, 0.92, 0.92)
	add_child(cluster_root)

	# 10-LED F1/Supercar RPM Shift-Light Strip across top of instrument cluster
	for i in range(10):
		var led_mi := MeshInstance3D.new()
		var lbox := BoxMesh.new()
		lbox.size = Vector3(0.036, 0.013, 0.008)
		led_mi.mesh = lbox
		led_mi.position = Vector3(-0.20 + float(i) * 0.044, 0.064, 0.004)
		var lmat := StandardMaterial3D.new()
		var base_c := Color(0.14, 0.94, 0.42) if i < 4 else (Color(1.0, 0.76, 0.10) if i < 7 else Color(1.0, 0.16, 0.18))
		lmat.albedo_color = base_c.darkened(0.75)
		lmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		lmat.set_meta("active_color", base_c)
		led_mi.material_override = lmat
		led_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cluster_root.add_child(led_mi)
		_shift_leds.append(lmat)

	# Analog RPM Tachometer Needle (Left Dial) & Analog Speedometer Needle (Right Dial)
	rpm_needle_pivot = _create_analog_dial_and_needle(cluster_root, Vector3(-0.145, -0.004, 0.005), Color(1.0, 0.30, 0.18))
	speed_needle_pivot = _create_analog_dial_and_needle(cluster_root, Vector3(0.145, -0.004, 0.005), Color(0.12, 0.88, 1.0))

	# Center Digital Gear, Speed KM/H & RPM Labels
	lbl_gear = _make_cluster_label(font, "1", 70, Color(1.0, 0.82, 0.18), Vector3(0.0, 0.016, 0.008))
	cluster_root.add_child(lbl_gear)

	lbl_speed = _make_cluster_label(font, "0 KM/H", 44, Color(0.94, 0.98, 1.0), Vector3(0.0, -0.032, 0.008))
	cluster_root.add_child(lbl_speed)

	lbl_rpm = _make_cluster_label(font, "950 RPM", 30, Color(0.62, 0.84, 0.98), Vector3(-0.145, -0.054, 0.008))
	cluster_root.add_child(lbl_rpm)

	lbl_nitro = _make_cluster_label(font, "NOS 100%", 30, Color(0.18, 0.92, 1.0), Vector3(0.145, -0.054, 0.008))
	cluster_root.add_child(lbl_nitro)

	# Center Console Secondary Screen (to driver's right): Live Nitro Bar + Slope & Surface Traction Readout!
	var center_screen := Node3D.new()
	center_screen.position = Vector3(-0.15, 0.88, 0.488)
	center_screen.rotation_degrees = Vector3(6.0, 172.0, 0.0)
	center_screen.scale = Vector3(0.88, 0.88, 0.88)
	add_child(center_screen)

	lbl_telemetry = _make_cluster_label(font, "4WD TRACTION • +0°", 28, Color(0.32, 0.96, 0.68), Vector3(0.0, 0.032, 0.005))
	center_screen.add_child(lbl_telemetry)

	var bar_bg := MeshInstance3D.new()
	var bg_box := BoxMesh.new(); bg_box.size = Vector3(0.25, 0.024, 0.004)
	var bg_mat := StandardMaterial3D.new(); bg_mat.albedo_color = Color(0.08, 0.12, 0.18); bg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bar_bg.mesh = bg_box; bar_bg.material_override = bg_mat; bar_bg.position = Vector3(0.0, -0.020, 0.004)
	center_screen.add_child(bar_bg)

	nitro_bar_fill = MeshInstance3D.new()
	var f_box := BoxMesh.new(); f_box.size = Vector3(0.24, 0.018, 0.006)
	_nitro_fill_mat = StandardMaterial3D.new()
	_nitro_fill_mat.albedo_color = Color(0.12, 0.86, 1.0)
	_nitro_fill_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	nitro_bar_fill.mesh = f_box
	nitro_bar_fill.material_override = _nitro_fill_mat
	nitro_bar_fill.position = Vector3(0.0, -0.020, 0.006)
	center_screen.add_child(nitro_bar_fill)


func set_cockpit_active(active: bool) -> void:
	visible = active
	if vehicle != null and is_instance_valid(vehicle):
		var ext_body := vehicle.get_node_or_null("VehicleBodyVisual") as Node3D
		if ext_body != null:
			ext_body.visible = not active
		for w_vis in vehicle.wheel_visual_spinners:
			if w_vis != null and is_instance_valid(w_vis):
				w_vis.visible = not active
		for strut in vehicle.suspension_struts:
			if strut != null and is_instance_valid(strut):
				strut.visible = not active
		if vehicle.overhead_tag_label != null:
			vehicle.overhead_tag_label.visible = (not active) and (not vehicle.overhead_tag_label.text.is_empty())


func _process(_delta: float) -> void:
	if not visible or vehicle == null or not is_instance_valid(vehicle):
		return

	# 1. Rotate 3D Steering Wheel directly with live smoothed_steer (NO fake animations!)
	if steering_wheel_pivot != null:
		steering_wheel_pivot.rotation.z = -vehicle.smoothed_steer * 2.15

	# 2. Real Speedometer (KM/H + Analog Needle 0..280 km/h)
	var spd_kmh := vehicle.speed_kmh
	if lbl_speed != null:
		lbl_speed.text = "%d KM/H" % int(roundf(spd_kmh))
	if speed_needle_pivot != null:
		var spd_frac := clampf(spd_kmh / 260.0, 0.0, 1.0)
		speed_needle_pivot.rotation.z = lerpf(2.15, -2.15, spd_frac)

	# 3. Real Engine RPM Tachometer + 10-LED Shift-Light Bar
	var rpm := vehicle.engine_rpm
	var max_rpm := maxf(5500.0, float(vehicle.spec.get("max_rpm", 7800.0)))
	var rpm_frac := clampf((rpm - 750.0) / maxf(1000.0, max_rpm - 750.0), 0.0, 1.0)
	if lbl_rpm != null:
		lbl_rpm.text = "%d RPM" % int(roundf(rpm))
	if rpm_needle_pivot != null:
		rpm_needle_pivot.rotation.z = lerpf(2.15, -2.15, rpm_frac)

	var lit_leds := int(roundf(rpm_frac * float(_shift_leds.size())))
	for i in range(_shift_leds.size()):
		var mat := _shift_leds[i]
		var act_c: Color = mat.get_meta("active_color", Color.GREEN)
		mat.albedo_color = act_c if (i < lit_leds) else act_c.darkened(0.78)

	# 4. Real Transmission Gear Indicator
	if lbl_gear != null:
		var gear_str := str(vehicle.current_gear)
		if vehicle.forward_speed_mps < -1.2 or (vehicle.brake_input > 0.5 and vehicle.throttle_input < 0.1 and vehicle.forward_speed_mps < -0.2):
			gear_str = "R"
		elif vehicle.speed_kmh < 1.2 and vehicle.throttle_input < 0.05:
			gear_str = "N"
		lbl_gear.text = gear_str
		lbl_gear.modulate = Color(1.0, 0.32, 0.26) if gear_str == "R" else (Color(0.20, 0.94, 1.0) if vehicle.is_nitro_active else Color(1.0, 0.84, 0.18))

	# 5. Real Nitro Charge Meter & Center Console Bar
	var nit_pct := clampf(vehicle.nitro_charge, 0.0, 100.0)
	if lbl_nitro != null:
		lbl_nitro.text = ("BOOST! %d%%" if vehicle.is_nitro_active else "NOS %d%%") % int(roundf(nit_pct))
		lbl_nitro.modulate = Color(0.35, 1.0, 1.0) if vehicle.is_nitro_active else Color(0.16, 0.84, 1.0)

	if nitro_bar_fill != null:
		var f := maxf(0.02, nit_pct / 100.0)
		nitro_bar_fill.scale.x = f
		nitro_bar_fill.position.x = -0.125 * (1.0 - f)
		if _nitro_fill_mat != null:
			_nitro_fill_mat.albedo_color = Color(0.45, 1.0, 1.0) if vehicle.is_nitro_active else Color(0.10, 0.78, 1.0)

	# 6. Live Slope & Traction Telemetry
	if lbl_telemetry != null:
		var surf_txt := "WATER FORD" if vehicle.is_in_water else ("MUD / SLIP" if vehicle.is_in_mud else ("DRIFTING!" if vehicle.max_wheel_slip > 0.42 else "4WD GRIP"))
		lbl_telemetry.text = "%s • %+d°" % [surf_txt, int(roundf(vehicle.slope_deg))]


func _build_3d_steering_wheel_mesh(accent_col: Color) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rim_r := 0.154
	var segs := 22
	var leather := Color(0.10, 0.11, 0.14)
	var metal := Color(0.24, 0.27, 0.32)

	for i in range(segs):
		var a0 := (float(i) / float(segs)) * TAU
		var a1 := (float(i + 1) / float(segs)) * TAU
		var p0 := Vector3(cos(a0) * rim_r, sin(a0) * rim_r, 0.0)
		var p1 := Vector3(cos(a1) * rim_r, sin(a1) * rim_r, 0.0)
		if p0.y < -0.112:
			p0.y = -0.112
		if p1.y < -0.112:
			p1.y = -0.112
		var mid := (p0 + p1) * 0.5
		var d := p1 - p0
		var seg_l := maxf(0.008, d.length())
		var y_ax := d / seg_l
		var z_ax := Vector3(0.0, 0.0, 1.0)
		var x_ax := y_ax.cross(z_ax).normalized()
		var is_top_mark := (mid.y > 0.134 and absf(mid.x) < 0.036)
		var c := accent_col if is_top_mark else leather
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.0135; cyl.bottom_radius = 0.0135; cyl.height = seg_l + 0.006; cyl.radial_segments = 8
		var b := Basis(x_ax, y_ax, z_ax).orthonormalized()
		VehicleMeshFactory._append_prim_to_st(st, cyl, Transform3D(b, mid), c)

	# 3 Metallic Spokes + Central Airbag Hub & Accent Emblem
	VehicleMeshFactory._st_box(st, Vector3(0.26, 0.024, 0.016), Vector3(0.0, -0.01, 0.0), metal)
	VehicleMeshFactory._st_box(st, Vector3(0.028, 0.115, 0.016), Vector3(0.0, -0.06, 0.0), metal)
	var hub := CylinderMesh.new(); hub.top_radius = 0.052; hub.bottom_radius = 0.056; hub.height = 0.036; hub.radial_segments = 10
	VehicleMeshFactory._append_prim_to_st(st, hub, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO), leather)
	var badge := CylinderMesh.new(); badge.top_radius = 0.022; badge.bottom_radius = 0.022; badge.height = 0.040; badge.radial_segments = 8
	VehicleMeshFactory._append_prim_to_st(st, badge, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO), accent_col)

	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.36
	mat.metallic = 0.30
	st.generate_normals()
	st.set_material(mat)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _create_analog_dial_and_needle(parent: Node3D, pos: Vector3, needle_col: Color) -> Node3D:
	var dial_ring := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.054; cyl.bottom_radius = 0.054; cyl.height = 0.003; cyl.radial_segments = 16
	var dmat := StandardMaterial3D.new()
	dmat.albedo_color = Color(0.10, 0.15, 0.24)
	dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dial_ring.mesh = cyl
	dial_ring.material_override = dmat
	dial_ring.position = pos
	dial_ring.rotation_degrees.x = 90.0
	dial_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(dial_ring)

	var pivot := Node3D.new()
	pivot.position = pos + Vector3(0.0, 0.0, 0.004)
	parent.add_child(pivot)

	var needle := MeshInstance3D.new()
	var nbox := BoxMesh.new()
	nbox.size = Vector3(0.006, 0.042, 0.003)
	var nmat := StandardMaterial3D.new()
	nmat.albedo_color = needle_col
	nmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	needle.mesh = nbox
	needle.material_override = nmat
	needle.position = Vector3(0.0, 0.018, 0.0)
	needle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(needle)
	return pivot


func _make_cluster_label(font: Font, txt: String, fsize: int, col: Color, pos: Vector3) -> Label3D:
	var lbl := Label3D.new()
	lbl.font = font
	lbl.text = txt
	lbl.font_size = fsize
	lbl.pixel_size = 0.00055
	lbl.modulate = col
	lbl.outline_size = 8
	lbl.outline_modulate = Color(0.01, 0.02, 0.04, 0.95)
	lbl.shaded = false
	lbl.double_sided = true
	lbl.position = pos
	return lbl
