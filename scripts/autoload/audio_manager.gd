extends Node

# Procedural real-time audio synthesizer for V8/V10/V12 engine RPM, Nitrous jet turbine boost,
# tire slip, and synthesized PCM sound effects (zero external audio file dependencies!).

const MIX_RATE := 22050.0

var _engine_player: AudioStreamPlayer
var _engine_playback: AudioStreamGeneratorPlayback
var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_streams: Dictionary = {}

var _engine_active: bool = false
var _target_rpm: float = 950.0
var _current_rpm: float = 950.0
var _target_throttle: float = 0.0
var _current_throttle: float = 0.0
var _target_slip: float = 0.0
var _current_slip: float = 0.0
var _in_mud: bool = false
var _nitro_active: bool = false
var _current_nitro: float = 0.0
var _phase_fund: float = 0.0
var _phase_sub: float = 0.0
var _phase_harm: float = 0.0
var _phase_turbine: float = 0.0
var _noise_seed: int = 1234567


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_sfx_bank()
	_setup_players()
	if GameState != null:
		GameState.settings_changed.connect(_apply_volume)
	_apply_volume()


func _setup_players() -> void:
	_engine_player = AudioStreamPlayer.new()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = MIX_RATE
	gen.buffer_length = 0.08
	_engine_player.stream = gen
	_engine_player.volume_db = -9.0
	add_child(_engine_player)

	for i in range(6):
		var p := AudioStreamPlayer.new()
		add_child(p)
		_sfx_players.append(p)


func _apply_volume() -> void:
	if GameState == null:
		return
	var muted: bool = bool(GameState.settings.get("mute_audio", false))
	var vol: float = clampf(float(GameState.settings.get("master_volume", 0.84)), 0.0, 1.0)
	var bus_idx := AudioServer.get_bus_index("Master")
	if bus_idx >= 0:
		AudioServer.set_bus_mute(bus_idx, muted or vol <= 0.001)
		if vol > 0.001:
			AudioServer.set_bus_volume_db(bus_idx, linear_to_db(vol))


func set_engine_running(active: bool) -> void:
	_engine_active = active
	if _engine_player == null:
		return
	if active:
		if not _engine_player.playing:
			_engine_player.play()
			_engine_playback = _engine_player.get_stream_playback() as AudioStreamGeneratorPlayback
	else:
		if _engine_player.playing:
			_engine_player.stop()
		_engine_playback = null


func update_vehicle_audio(rpm: float, throttle: float, slip_intensity: float, in_mud: bool, nitro_on: bool = false) -> void:
	_target_rpm = clampf(rpm, 650.0, 8800.0)
	_target_throttle = clampf(throttle, 0.0, 1.0)
	_target_slip = clampf(slip_intensity, 0.0, 1.0)
	_in_mud = in_mud
	_nitro_active = nitro_on


func _process(delta: float) -> void:
	if not _engine_active or _engine_player == null or not _engine_player.playing:
		return
	if _engine_playback == null:
		_engine_playback = _engine_player.get_stream_playback() as AudioStreamGeneratorPlayback
		if _engine_playback == null:
			return

	_current_rpm = lerpf(_current_rpm, _target_rpm, minf(1.0, delta * 14.0))
	_current_throttle = lerpf(_current_throttle, _target_throttle, minf(1.0, delta * 12.0))
	_current_slip = lerpf(_current_slip, _target_slip, minf(1.0, delta * 10.0))
	_current_nitro = lerpf(_current_nitro, 1.0 if _nitro_active else 0.0, minf(1.0, delta * 12.0))

	var frames_avail := _engine_playback.get_frames_available()
	if frames_avail <= 0:
		return
	frames_avail = mini(frames_avail, 1024)

	var firing_hz := (_current_rpm / 60.0) * 2.85
	var inc_fund := TAU * firing_hz / MIX_RATE
	var inc_sub := inc_fund * 0.5
	var inc_harm := inc_fund * 2.0
	var inc_turb := TAU * (780.0 + _current_rpm * 0.16) / MIX_RATE
	var load_gain := 0.16 + 0.14 * _current_throttle + 0.08 * _current_nitro
	var slip_gain := _current_slip * 0.10

	for i in range(frames_avail):
		_phase_fund = fmod(_phase_fund + inc_fund, TAU)
		_phase_sub = fmod(_phase_sub + inc_sub, TAU)
		_phase_harm = fmod(_phase_harm + inc_harm, TAU)
		_phase_turbine = fmod(_phase_turbine + inc_turb, TAU)

		var raw := sin(_phase_fund) * 0.55 + sin(_phase_sub) * 0.30 + sin(_phase_harm) * (0.20 + 0.22 * _current_throttle)
		var shaped := tanh(raw * (1.3 + 1.4 * _current_throttle)) * load_gain

		if _current_nitro > 0.02:
			_noise_seed = (_noise_seed * 1103515245 + 12345) & 0x7fffffff
			var jet_n := (float(_noise_seed % 65536) / 32768.0) - 1.0
			shaped += (sin(_phase_turbine) * 0.055 + jet_n * 0.095) * _current_nitro

		if slip_gain > 0.004:
			_noise_seed = (_noise_seed * 1103515245 + 12345) & 0x7fffffff
			var wn := (float(_noise_seed % 65536) / 32768.0) - 1.0
			if _in_mud:
				shaped += wn * slip_gain * (0.55 + 0.45 * sin(_phase_sub * 0.35))
			else:
				shaped += wn * slip_gain * 0.75

		_engine_playback.push_frame(Vector2(shaped, shaped))


func play_sfx(name: String, pitch_scale: float = 1.0, volume_db: float = -4.0) -> void:
	if not _sfx_streams.has(name):
		return
	for p in _sfx_players:
		if not p.playing:
			p.stream = _sfx_streams[name]
			p.pitch_scale = clampf(pitch_scale, 0.5, 2.0)
			p.volume_db = volume_db
			p.play()
			return
	if _sfx_players.size() > 0:
		var p0 := _sfx_players[0]
		p0.stream = _sfx_streams[name]
		p0.pitch_scale = clampf(pitch_scale, 0.5, 2.0)
		p0.volume_db = volume_db
		p0.play()


func _build_sfx_bank() -> void:
	_sfx_streams["click"] = _make_tone_wav(0.055, 720.0, 460.0, 0.34, 0.04)
	_sfx_streams["coin"] = _make_dual_chime_wav(0.22, 987.77, 1318.51, 0.40)
	_sfx_streams["checkpoint"] = _make_arpeggio_wav(0.42, [523.25, 659.25, 783.99, 1046.5], 0.42)
	_sfx_streams["victory"] = _make_arpeggio_wav(0.85, [523.25, 659.25, 783.99, 1046.5, 1318.51], 0.48)
	_sfx_streams["shift"] = _make_tone_wav(0.075, 185.0, 95.0, 0.28, 0.35)
	_sfx_streams["impact"] = _make_tone_wav(0.20, 135.0, 42.0, 0.52, 0.55)
	_sfx_streams["recover"] = _make_dual_chime_wav(0.26, 440.0, 660.0, 0.34)
	_sfx_streams["splash"] = _make_tone_wav(0.38, 340.0, 110.0, 0.46, 0.88)
	_sfx_streams["thunder"] = _make_tone_wav(0.75, 92.0, 28.0, 0.55, 0.82)
	_sfx_streams["countdown"] = _make_tone_wav(0.14, 587.33, 587.33, 0.38, 0.02)
	_sfx_streams["go"] = _make_dual_chime_wav(0.32, 783.99, 1174.66, 0.45)
	_sfx_streams["nitro"] = _make_tone_wav(0.36, 420.0, 1280.0, 0.48, 0.62)


func _make_tone_wav(duration: float, freq_start: float, freq_end: float, amp: float, noise_mix: float) -> AudioStreamWAV:
	var count := int(MIX_RATE * duration)
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	var phase := 0.0
	var rng_state: int = 98765
	for i in range(count):
		var t := float(i) / float(maxi(1, count - 1))
		var env := pow(1.0 - t, 1.6)
		var freq := lerpf(freq_start, freq_end, t)
		phase += TAU * freq / MIX_RATE
		rng_state = (rng_state * 1103515245 + 12345) & 0x7fffffff
		var noise := (float(rng_state % 65536) / 32768.0) - 1.0
		var sample := (sin(phase) * (1.0 - noise_mix) + noise * noise_mix) * amp * env
		var s16 := clampi(int(sample * 32767.0), -32768, 32767)
		bytes.encode_s16(i * 2, s16)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = int(MIX_RATE)
	wav.stereo = false
	wav.data = bytes
	return wav


func _make_dual_chime_wav(duration: float, f1: float, f2: float, amp: float) -> AudioStreamWAV:
	var count := int(MIX_RATE * duration)
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	var phase := 0.0
	for i in range(count):
		var t := float(i) / float(maxi(1, count - 1))
		var freq := f1 if t < 0.38 else f2
		var local_t := (t / 0.38) if t < 0.38 else ((t - 0.38) / 0.62)
		var env := pow(1.0 - local_t, 1.35)
		phase += TAU * freq / MIX_RATE
		var sample := (sin(phase) * 0.78 + sin(phase * 2.0) * 0.22) * amp * env
		var s16 := clampi(int(sample * 32767.0), -32768, 32767)
		bytes.encode_s16(i * 2, s16)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = int(MIX_RATE)
	wav.stereo = false
	wav.data = bytes
	return wav


func _make_arpeggio_wav(duration: float, freqs: Array, amp: float) -> AudioStreamWAV:
	var count := int(MIX_RATE * duration)
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	var phase := 0.0
	var n := maxi(1, freqs.size())
	for i in range(count):
		var t := float(i) / float(maxi(1, count - 1))
		var idx := mini(n - 1, int(t * float(n)))
		var seg_len := 1.0 / float(n)
		var local_t := (t - float(idx) * seg_len) / seg_len
		var env := pow(1.0 - local_t * 0.75, 1.2) * (1.0 - t * 0.25)
		var freq := float(freqs[idx])
		phase += TAU * freq / MIX_RATE
		var sample := (sin(phase) * 0.72 + sin(phase * 2.0) * 0.18 + sin(phase * 3.0) * 0.10) * amp * env
		var s16 := clampi(int(sample * 32767.0), -32768, 32767)
		bytes.encode_s16(i * 2, s16)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = int(MIX_RATE)
	wav.stereo = false
	wav.data = bytes
	return wav
