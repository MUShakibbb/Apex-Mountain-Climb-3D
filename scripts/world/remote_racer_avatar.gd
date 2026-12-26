class_name RemoteRacerAvatar
extends Node3D

# Smooth 60+ FPS dead-reckoned 3D multiplayer opponent vehicle avatar.
# Renders the friend's exact chosen car (e.g. NASRULLAH, MAHIR, SAKIB), animates
# spinning & steering knobby wheels, whitewater river splash spray, and overhead nameplate!

var peer_uid: String = ""
var player_name: String = "Friend"
var vehicle_id: String = "nasrullah"

var _target_pos: Vector3 = Vector3.ZERO
var _target_rot: Vector3 = Vector3.ZERO
var _target_vel: Vector3 = Vector3.ZERO
var _target_steer: float = 0.0
var _fwd_speed: float = 0.0
var _in_water: bool = false
var _time_since_pkt: float = 0.0
var _has_received_pkt: bool = false

var _wheel_nodes: Array[Node3D] = []
var _wheel_radius: float = 0.50
var _water_spray: CPUParticles3D
var _name_label: Label3D


func setup(uid: String, pname: String, vid: String, initial_xf: Transform3D) -> void:
	peer_uid = uid
	player_name = pname
	vehicle_id = vid
	global_transform = initial_xf
	_target_pos = initial_xf.origin
	_target_rot = initial_xf.basis.get_euler()

	for c in get_children():
		c.queue_free()
	_wheel_nodes.clear()

	var spec := VehicleCatalog.get_vehicle_by_id(vehicle_id)
	_wheel_radius = float(spec.get("wheel_radius", 0.50))
	var w_width := float(spec.get("wheel_width", 0.38))
	var mount_y := float(spec.get("wheel_mount_y", -0.21))
	var rest_len := float(spec.get("wheel_rest_length", 0.29)) * 0.72
	var half_track := float(spec.get("track_width", 1.95)) * 0.5
	var half_wb := float(spec.get("wheelbase", 2.88)) * 0.5

	var body_bundle := VehicleMeshFactory.build_vehicle_body(spec)
	add_child(body_bundle["root"])

	var hub_y := mount_y - rest_len
	var offsets := [
		Vector3(half_track, hub_y, half_wb),
		Vector3(-half_track, hub_y, half_wb),
		Vector3(half_track, hub_y, -half_wb),
		Vector3(-half_track, hub_y, -half_wb),
	]
	for i in range(4):
		var pivot := Node3D.new()
		pivot.position = offsets[i]
		var wm := VehicleMeshFactory.build_wheel_mesh(_wheel_radius, w_width, spec.get("rim_color", Color.GOLD), i % 2 == 0)
		pivot.add_child(wm)
		add_child(pivot)
		_wheel_nodes.append(pivot)

		var strut := VehicleMeshFactory.build_suspension_strut(spec.get("accent_color", Color.ORANGE))
		var top_a := Vector3(offsets[i].x * 0.76, mount_y + 0.34, offsets[i].z)
		strut.position = (top_a + offsets[i]) * 0.5
		add_child(strut)

	# Bold floating 3D friend nameplate visible across the mountain!
	var p_up := player_name.to_upper()
	var c_up := String(spec.get("name", "")).to_upper()
	_name_label = Label3D.new()
	_name_label.text = ("▼ %s" % p_up) if p_up == c_up else ("▼ %s • %s" % [p_up, c_up])
	_name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_name_label.font_size = 64
	_name_label.pixel_size = 0.0095
	_name_label.modulate = Color(0.25, 0.95, 1.0)
	_name_label.outline_size = 16
	_name_label.outline_modulate = Color(0.02, 0.04, 0.08, 0.96)
	_name_label.position = Vector3(0.0, 2.45, 0.0)
	add_child(_name_label)

	# Lightweight river splash emitter for remote friend's car
	_water_spray = CPUParticles3D.new()
	_water_spray.emitting = false
	_water_spray.amount = 14
	_water_spray.lifetime = 0.45
	var sm := BoxMesh.new(); sm.size = Vector3(0.20, 0.20, 0.20)
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.84, 0.96, 1.0, 0.75)
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.material = smat
	_water_spray.mesh = sm
	_water_spray.position = Vector3(0.0, -0.2, 0.0)
	_water_spray.direction = Vector3(0.0, 1.0, -0.6).normalized()
	_water_spray.spread = 55.0
	_water_spray.initial_velocity_min = 3.5
	_water_spray.initial_velocity_max = 7.0
	add_child(_water_spray)


func apply_network_state(pkt: Dictionary) -> void:
	_target_pos = Vector3(float(pkt.get("px", 0.0)), float(pkt.get("py", 0.0)), float(pkt.get("pz", 0.0)))
	_target_rot = Vector3(float(pkt.get("rx", 0.0)), float(pkt.get("ry", 0.0)), float(pkt.get("rz", 0.0)))
	_target_vel = Vector3(float(pkt.get("vx", 0.0)), float(pkt.get("vy", 0.0)), float(pkt.get("vz", 0.0)))
	_target_steer = float(pkt.get("st", 0.0))
	_fwd_speed = float(pkt.get("spd", 0.0))
	_in_water = (int(pkt.get("wt", 0)) == 1)
	_time_since_pkt = 0.0

	if not _has_received_pkt:
		_has_received_pkt = true
		global_position = _target_pos
		global_rotation = _target_rot


func _process(delta: float) -> void:
	if _has_received_pkt:
		_time_since_pkt = minf(0.28, _time_since_pkt + delta)
		# Velocity dead-reckoning prediction keeps remote friends' cars silky-smooth at 60-120 FPS!
		var predicted_pos := _target_pos + _target_vel * _time_since_pkt
		if global_position.distance_to(predicted_pos) > 18.0:
			global_position = predicted_pos
		else:
			global_position = global_position.lerp(predicted_pos, 1.0 - exp(-14.0 * delta))

		var cur_q := Quaternion.from_euler(global_rotation)
		var tgt_q := Quaternion.from_euler(_target_rot)
		global_rotation = cur_q.slerp(tgt_q, 1.0 - exp(-14.0 * delta)).get_euler()

	# Spin & steer visual wheels smoothly
	var angular_vel := (_fwd_speed / maxf(0.25, _wheel_radius)) * delta
	for i in range(_wheel_nodes.size()):
		var pivot := _wheel_nodes[i]
		if i < 2:
			pivot.rotation.y = lerpf(pivot.rotation.y, _target_steer, 1.0 - exp(-14.0 * delta))
		if pivot.get_child_count() > 0:
			(pivot.get_child(0) as Node3D).rotate_x(angular_vel)

	if _water_spray != null:
		_water_spray.emitting = (_in_water and absf(_fwd_speed) > 1.2)
