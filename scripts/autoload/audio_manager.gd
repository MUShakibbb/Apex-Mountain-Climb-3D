extends Node

# v4.0 AAA Multi-Bus Stereo Soundtrack, Environmental Ambience & Vehicle Audio Engine:
# - Dedicated AudioServer "SFX" and "Music" buses routed into "Master"
# - 44.1 kHz Stereo Racing Soundtracks (Asphalt Rush, Midnight Tokyo, Showroom Lounge)
# - Map-Specific Stereo Ambience Loops (Waterfall Rapids, Ocean Surf, Rainstorm, Alpine Wind, City Night)
# - Dedicated Stereo Tire Screech Loop modulated by real tire slip & drift angle
# - Multi-harmonic RPM-synced V8/V10/V12 engine synthesizer + Turbo Blow-Off Gear Shifts & Nitro Sonic Boom

const MIX_RATE := 22050.0

var _engine_player: AudioStreamPlayer
var _engine_playback: AudioStreamGeneratorPlayback
var _screech_player: AudioStreamPlayer
var _music_player: AudioStreamPlayer
var _ambience_player: AudioStreamPlayer
var _sfx_players: Array[AudioStreamPlayer] = []

var _sfx_streams: Dictionary = {}
var _music_streams: Dictionary = {}
var _ambience_streams: Dictionary = {}
var _current_music_id: String = ""
var _current_ambience_id: String = ""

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
var _phase_fifth: float = 0.0
var _phase_turbine: float = 0.0
var _noise_seed: int = 1234567


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_audio_buses()
	_build_audio_banks()
	_setup_players()
	if GameState != null:
		GameState.settings_changed.connect(_apply_volume)
	_apply_volume()


func _ensure_audio_buses() -> void:
	if AudioServer.get_bus_index("SFX") < 0:
		AudioServer.add_bus()
		var idx := AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, "SFX")
		AudioServer.set_bus_send(idx, "Master")
	if AudioServer.get_bus_index("Music") < 0:
		AudioServer.add_bus()
		var idx := AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, "Music")
		AudioServer.set_bus_send(idx, "Master")


func _setup_players() -> void:
	_engine_player = AudioStreamPlayer.new()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = MIX_RATE
	gen.buffer_length = 0.08
	_engine_player.stream = gen
	_engine_player.bus = "SFX"
	_engine_player.volume_db = -8.0
	add_child(_engine_player)

	_screech_player = AudioStreamPlayer.new()
	_screech_player.bus = "SFX"
	_screech_player.volume_db = -45.0
	if _sfx_streams.has("tire_screech_loop"):
		_screech_player.stream = _sfx_streams["tire_screech_loop"]
	add_child(_screech_player)

	_music_player = AudioStreamPlayer.new()
	_music_player.bus = "Music"
	_music_player.volume_db = -6.5
	add_child(_music_player)

	_ambience_player = AudioStreamPlayer.new()
	_ambience_player.bus = "SFX"
	_ambience_player.volume_db = -12.5
	add_child(_ambience_player)

	for i in range(8):
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_sfx_players.append(p)


func _apply_volume() -> void:
	if GameState == null:
		return
	var muted: bool = bool(GameState.settings.get("mute_audio", false))
	var sfx_vol: float = clampf(float(GameState.settings.get("sound_volume", GameState.settings.get("master_volume", 0.86))), 0.0, 1.0)
	var mus_vol: float = clampf(float(GameState.settings.get("music_volume", 0.74)), 0.0, 1.0)

	var master_idx := AudioServer.get_bus_index("Master")
	if master_idx >= 0:
		AudioServer.set_bus_mute(master_idx, muted)
		AudioServer.set_bus_volume_db(master_idx, 0.0)

	var sfx_idx := AudioServer.get_bus_index("SFX")
	if sfx_idx >= 0:
		AudioServer.set_bus_mute(sfx_idx, muted or sfx_vol <= 0.001)
		if sfx_vol > 0.001:
			AudioServer.set_bus_volume_db(sfx_idx, linear_to_db(sfx_vol))

	var mus_idx := AudioServer.get_bus_index("Music")
	if mus_idx >= 0:
		AudioServer.set_bus_mute(mus_idx, muted or mus_vol <= 0.001)
		if mus_vol > 0.001:
			AudioServer.set_bus_volume_db(mus_idx, linear_to_db(mus_vol))


func play_music(track_id: String) -> void:
	if _music_player == null:
		return
	if track_id.is_empty() or not _music_streams.has(track_id):
		if _music_player.playing:
			_music_player.stop()
		_current_music_id = ""
		return
	if _current_music_id == track_id and _music_player.playing:
		return
	_current_music_id = track_id
	_music_player.stream = _music_streams[track_id]
	_music_player.play()


func play_ambience(amb_id: String) -> void:
	if _ambience_player == null:
		return
	if amb_id.is_empty() or not _ambience_streams.has(amb_id):
		if _ambience_player.playing:
			_ambience_player.stop()
		_current_ambience_id = ""
		return
	if _current_ambience_id == amb_id and _ambience_player.playing:
		return
	_current_ambience_id = amb_id
	_ambience_player.stream = _ambience_streams[amb_id]
	_ambience_player.play()


func stop_ambience() -> void:
	if _ambience_player != null and _ambience_player.playing:
		_ambience_player.stop()
	_current_ambience_id = ""


func set_engine_running(active: bool) -> void:
	_engine_active = active
	if _engine_player == null:
		return
	if active:
		if not _engine_player.playing:
			_engine_player.play()
			_engine_playback = _engine_player.get_stream_playback() as AudioStreamGeneratorPlayback
		if _screech_player != null and _screech_player.stream != null and not _screech_player.playing:
			_screech_player.volume_db = -55.0
			_screech_player.play()
	else:
		if _engine_player.playing:
			_engine_player.stop()
		if _screech_player != null and _screech_player.playing:
			_screech_player.stop()
		_engine_playback = null


func update_vehicle_audio(rpm: float, throttle: float, slip_intensity: float, in_mud: bool, nitro_on: bool = false) -> void:
	_target_rpm = clampf(rpm, 650.0, 9000.0)
	_target_throttle = clampf(throttle, 0.0, 1.0)
	_target_slip = clampf(slip_intensity, 0.0, 1.0)
	_in_mud = in_mud
	_nitro_active = nitro_on


func _process(delta: float) -> void:
	# Ensure looping music/ambience stays playing even if WAV stream reaches end without import loop flag
	if _music_player != null and not _current_music_id.is_empty() and not _music_player.playing:
		_music_player.play()
	if _ambience_player != null and not _current_ambience_id.is_empty() and not _ambience_player.playing:
		_ambience_player.play()

	if not _engine_active or _engine_player == null or not _engine_player.playing:
		return
	if _engine_playback == null:
		_engine_playback = _engine_player.get_stream_playback() as AudioStreamGeneratorPlayback
		if _engine_playback == null:
			return

	_current_rpm = lerpf(_current_rpm, _target_rpm, minf(1.0, delta * 15.0))
	_current_throttle = lerpf(_current_throttle, _target_throttle, minf(1.0, delta * 12.0))
	_current_slip = lerpf(_current_slip, _target_slip, minf(1.0, delta * 10.0))
	_current_nitro = lerpf(_current_nitro, 1.0 if _nitro_active else 0.0, minf(1.0, delta * 12.0))

	# Modulate stereo asphalt tire screech loop cleanly with real tire slip!
	if _screech_player != null and _screech_player.stream != null:
		if not _screech_player.playing:
			_screech_player.play()
		var screech_amt := clampf((_current_slip - 0.30) * 2.2, 0.0, 1.0) * (0.25 if _in_mud else 1.0)
		_screech_player.volume_db = lerpf(-52.0, -7.5, screech_amt)
		_screech_player.pitch_scale = lerpf(0.88, 1.18, clampf(_current_slip, 0.0, 1.0))

	var frames_avail := _engine_playback.get_frames_available()
	if frames_avail <= 0:
		return
	frames_avail = mini(frames_avail, 1024)

	var firing_hz := (_current_rpm / 60.0) * 2.95
	var inc_fund := TAU * firing_hz / MIX_RATE
	var inc_sub := inc_fund * 0.5
	var inc_fifth := inc_fund * 1.5
	var inc_harm := inc_fund * 2.0
	var inc_turb := TAU * (820.0 + _current_rpm * 0.20) / MIX_RATE
	var load_gain := 0.17 + 0.16 * _current_throttle + 0.09 * _current_nitro
	var mud_churn := (_current_slip * 0.11) if _in_mud else 0.0

	for i in range(frames_avail):
		_phase_fund = fmod(_phase_fund + inc_fund, TAU)
		_phase_sub = fmod(_phase_sub + inc_sub, TAU)
		_phase_fifth = fmod(_phase_fifth + inc_fifth, TAU)
		_phase_harm = fmod(_phase_harm + inc_harm, TAU)
		_phase_turbine = fmod(_phase_turbine + inc_turb, TAU)

		# Rich V8/V10 growl with 1.5x fifth harmonic & throttle-driven upper bite
		var raw := (
			sin(_phase_fund) * 0.50
			+ sin(_phase_sub) * 0.28
			+ sin(_phase_fifth) * (0.14 + 0.16 * _current_throttle)
			+ sin(_phase_harm) * (0.18 + 0.22 * _current_throttle)
		)
		var shaped := tanh(raw * (1.35 + 1.55 * _current_throttle)) * load_gain

		# Subtle turbocharger spool whistle under high RPM throttle + Nitrous jet turbine roar
		var spool := clampf((_current_rpm - 2800.0) / 5000.0, 0.0, 1.0) * _current_throttle
		shaped += sin(_phase_turbine) * (0.018 * spool + 0.055 * _current_nitro)

		if _current_nitro > 0.02:
			_noise_seed = (_noise_seed * 1103515245 + 12345) & 0x7fffffff
			var jet_n := (float(_noise_seed % 65536) / 32768.0) - 1.0
			shaped += jet_n * 0.095 * _current_nitro

		if mud_churn > 0.004:
			_noise_seed = (_noise_seed * 1103515245 + 12345) & 0x7fffffff
			var wn := (float(_noise_seed % 65536) / 32768.0) - 1.0
			shaped += wn * mud_churn * (0.55 + 0.45 * sin(_phase_sub * 0.35))

		_engine_playback.push_frame(Vector2(shaped, shaped * 0.98))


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


func _load_stream_if_exists(path: String) -> AudioStream:
	if ResourceLoader.exists(path):
		return load(path) as AudioStream
	return null


func _build_audio_banks() -> void:
	# 1. Load 44.1 kHz Stereo Racing Soundtracks
	var m_rush := _load_stream_if_exists("res://assets/audio/music_asphalt_rush.wav")
	var m_tokyo := _load_stream_if_exists("res://assets/audio/music_midnight_tokyo.wav")
	var m_menu := _load_stream_if_exists("res://assets/audio/music_menu_garage.wav")
	if m_rush != null:
		_music_streams["rush"] = m_rush
	if m_tokyo != null:
		_music_streams["tokyo"] = m_tokyo
	if m_menu != null:
		_music_streams["menu"] = m_menu

	# 2. Load 44.1 kHz Stereo Environmental Ambience Loops
	var amb_map := {
		"waterfall": "res://assets/audio/amb_waterfall_river.wav",
		"ocean": "res://assets/audio/amb_ocean_coastal.wav",
		"rain": "res://assets/audio/amb_rain_storm.wav",
		"wind": "res://assets/audio/amb_mountain_wind.wav",
		"city_night": "res://assets/audio/amb_city_night.wav",
	}
	for k in amb_map.keys():
		var s := _load_stream_if_exists(String(amb_map[k]))
		if s != null:
			_ambience_streams[String(k)] = s

	# 3. Synthesized + High-Res Stereo Vehicle SFX Bank
	_sfx_streams["click"] = _make_tone_wav(0.055, 720.0, 460.0, 0.34, 0.04)
	_sfx_streams["coin"] = _make_dual_chime_wav(0.22, 987.77, 1318.51, 0.40)
	_sfx_streams["checkpoint"] = _make_arpeggio_wav(0.42, [523.25, 659.25, 783.99, 1046.5], 0.42)
	_sfx_streams["victory"] = _make_arpeggio_wav(0.85, [523.25, 659.25, 783.99, 1046.5, 1318.51], 0.48)
	_sfx_streams["recover"] = _make_dual_chime_wav(0.26, 440.0, 660.0, 0.34)
	_sfx_streams["splash"] = _make_tone_wav(0.38, 340.0, 110.0, 0.46, 0.88)
	_sfx_streams["thunder"] = _make_tone_wav(0.75, 92.0, 28.0, 0.55, 0.82)
	_sfx_streams["countdown"] = _make_tone_wav(0.14, 587.33, 587.33, 0.38, 0.02)
	_sfx_streams["go"] = _make_dual_chime_wav(0.32, 783.99, 1174.66, 0.45)

	var s_screech := _load_stream_if_exists("res://assets/audio/sfx_tire_screech_loop.wav")
	if s_screech != null:
		_sfx_streams["tire_screech_loop"] = s_screech

	var s_nit := _load_stream_if_exists("res://assets/audio/sfx_nitro_ignite.wav")
	_sfx_streams["nitro"] = s_nit if s_nit != null else _make_tone_wav(0.36, 420.0, 1280.0, 0.48, 0.62)

	var s_crash := _load_stream_if_exists("res://assets/audio/sfx_crash_heavy.wav")
	_sfx_streams["impact"] = s_crash if s_crash != null else _make_tone_wav(0.20, 135.0, 42.0, 0.52, 0.55)

	var s_shift := _load_stream_if_exists("res://assets/audio/sfx_gear_blowoff.wav")
	_sfx_streams["shift"] = s_shift if s_shift != null else _make_tone_wav(0.075, 185.0, 95.0, 0.28, 0.35)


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
