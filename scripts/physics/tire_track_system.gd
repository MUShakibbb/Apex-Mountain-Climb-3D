class_name TireTrackSystem
extends MeshInstance3D

# Ultra-lightweight 60+ FPS ring-buffered tire track ribbon system.

const MAX_QUADS := 110

var vehicle: OffroadVehicle

var _quad_verts: Array[PackedVector3Array] = []
var _quad_normals: Array[Vector3] = []
var _quad_colors: Array[Color] = []
var _write_idx: int = 0
var _dirty: bool = false

var _last_wheel_pos: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _has_prev: Array[bool] = [false, false, false, false]
var _rebuild_accum: float = 0.0
var _track_mesh: ArrayMesh
var _enabled_by_quality: bool = true


func _ready() -> void:
	_track_mesh = ArrayMesh.new()
	mesh = _track_mesh
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material_override = mat

	_check_quality()
	if GameState != null:
		GameState.settings_changed.connect(_check_quality)


func _check_quality() -> void:
	if GameState != null:
		_enabled_by_quality = (String(GameState.settings.get("graphics_quality", "medium")) != "low")
		visible = _enabled_by_quality


func clear_tracks() -> void:
	_quad_verts.clear()
	_quad_normals.clear()
	_quad_colors.clear()
	_write_idx = 0
	_has_prev = [false, false, false, false]
	if _track_mesh != null:
		_track_mesh.clear_surfaces()


func _physics_process(delta: float) -> void:
	if not _enabled_by_quality or vehicle == null or vehicle.wheels.size() < 4:
		return

	var w_radius := float(vehicle.spec.get("wheel_radius", 0.48))
	var half_width := float(vehicle.spec.get("wheel_width", 0.36)) * 0.45
	var up_vec := vehicle.global_transform.basis.y.normalized()
	var right_vec := vehicle.global_transform.basis.x.normalized()

	for i in range(4):
		var w := vehicle.wheels[i]
		if not w.is_in_contact() or vehicle.wheel_water_depths[i] > 0.08:
			_has_prev[i] = false
			continue

		var contact := w.global_position - up_vec * (w_radius - 0.03)
		if not _has_prev[i]:
			_last_wheel_pos[i] = contact
			_has_prev[i] = true
			continue

		var seg := contact - _last_wheel_pos[i]
		var dist := seg.length()
		if dist > 2.8:
			_last_wheel_pos[i] = contact
			continue
		if dist < 0.65:
			continue

		var surf := vehicle.wheel_surfaces[i]
		var slip := vehicle.wheel_slip_ratios[i]
		var col := Color(0.18, 0.14, 0.09, 0.30 + slip * 0.25)
		if surf == OffroadVehicle.SurfaceType.MUD:
			col = Color(0.10, 0.07, 0.04, 0.55 + slip * 0.25)

		var side := seg.cross(up_vec).normalized()
		if side.length_squared() < 0.1:
			side = right_vec
		side *= half_width

		_push_quad(PackedVector3Array([
			_last_wheel_pos[i] - side,
			_last_wheel_pos[i] + side,
			contact + side,
			contact - side
		]), up_vec, col)
		_last_wheel_pos[i] = contact

	_rebuild_accum += delta
	if _dirty and _rebuild_accum >= 0.16:
		_rebuild_accum = 0.0
		_dirty = false
		_rebuild_mesh()


func _push_quad(q: PackedVector3Array, n: Vector3, c: Color) -> void:
	if _quad_verts.size() < MAX_QUADS:
		_quad_verts.append(q)
		_quad_normals.append(n)
		_quad_colors.append(c)
	else:
		_quad_verts[_write_idx] = q
		_quad_normals[_write_idx] = n
		_quad_colors[_write_idx] = c
		_write_idx = (_write_idx + 1) % MAX_QUADS
	_dirty = true


func _rebuild_mesh() -> void:
	_track_mesh.clear_surfaces()
	var total := _quad_verts.size()
	if total == 0:
		return

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for idx in range(total):
		var q := _quad_verts[idx]
		st.set_color(_quad_colors[idx])
		st.add_vertex(q[0])
		st.add_vertex(q[1])
		st.add_vertex(q[2])
		st.add_vertex(q[0])
		st.add_vertex(q[2])
		st.add_vertex(q[3])
	st.commit(_track_mesh)
