#!/usr/bin/env python3
"""
AAA 44.1 kHz 16-bit Stereo Audio & Racing Soundtrack Generator (v4.0 Overhaul).
Generates genuine multi-track stereo electronic racing music, menu showroom music,
map-specific environmental ambience loops (waterfall, ocean, rainstorm, alpine wind, city night),
and realistic vehicle audio streams (tire screech loop, nitro sonic boom, turbo blow-off, crash).
"""
import array
import math
import os
import random
import wave

OUT_DIR = "/home/antigravity/MountainClimb3D/assets/audio"
SR = 44100


def save_stereo_wav(filename: str, left_samples: array.array, right_samples: array.array) -> None:
    os.makedirs(OUT_DIR, exist_ok=True)
    path = os.path.join(OUT_DIR, filename)
    n = len(left_samples)
    interleaved = array.array("h", [0]) * (n * 2)
    interleaved[0::2] = left_samples
    interleaved[1::2] = right_samples
    with wave.open(path, "wb") as wf:
        wf.setnchannels(2)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(interleaved.tobytes())
    sz_mb = os.path.getsize(path) / (1024.0 * 1024.0)
    print(f"  -> Saved {filename} ({sz_mb:.2f} MB, {n / SR:.1f}s stereo 44.1kHz)")


def midi_to_hz(note: float) -> float:
    return 440.0 * (2.0 ** ((note - 69.0) / 12.0))


def generate_racing_music(filename: str, bpm: float, bars: int, root_notes: list, arp_offsets: list, lead_melody: list, style: str) -> None:
    beat_sec = 60.0 / bpm
    bar_sec = beat_sec * 4.0
    total_sec = bar_sec * bars
    # Snap sample count to exact bar loop boundary for seamless looping!
    total_samples = int(round(total_sec * SR))
    left = array.array("h", [0]) * total_samples
    right = array.array("h", [0]) * total_samples

    # Pre-bake 1 second of white noise table for fast O(1) hi-hats & snare
    rng = random.Random(1337 if style == "rush" else 9001)
    noise_len = 16384
    noise_tbl = [rng.uniform(-1.0, 1.0) for _ in range(noise_len)]

    inv_sr = 1.0 / SR
    tau = math.tau
    sixteenth_sec = beat_sec * 0.25

    phase_bass = 0.0
    phase_arp_l = 0.0
    phase_arp_r = 0.0
    phase_lead = 0.0
    lp_bass = 0.0

    for i in range(total_samples):
        t = i * inv_sr
        bar_idx = int(t / bar_sec)
        t_in_bar = t - bar_idx * bar_sec
        beat_idx = int(t_in_bar / beat_sec)
        t_in_beat = t_in_bar - beat_idx * beat_sec
        step16 = int(t_in_bar / sixteenth_sec)
        t_in_16 = t_in_bar - step16 * sixteenth_sec

        # Section energy (Intro -> Verse -> High-Octane Chorus -> Breakdown -> Final Drop)
        section = (bar_idx // 4) % 6
        has_kick = (section != 4)
        has_lead = (section in (2, 3, 5))
        filter_open = 0.36 + (0.45 if has_lead else 0.14) + 0.15 * math.sin(t * 0.45)

        root_midi = root_notes[bar_idx % len(root_notes)]

        # 1. Punchy Electronic Kick Drum on every beat (4-on-the-floor or breakbeat)
        kick = 0.0
        if has_kick and t_in_beat < 0.22:
            kt = t_in_beat / 0.22
            k_freq = 44.0 + 118.0 * math.exp(-t_in_beat * 34.0)
            kick = math.sin(tau * k_freq * t_in_beat) * (1.0 - kt) * 0.56

        # 2. Stereo Crisp Snare on beats 1 & 3 + off-beat 16th hi-hats
        snare_l = 0.0
        snare_r = 0.0
        if has_kick and (beat_idx == 1 or beat_idx == 3) and t_in_beat < 0.16:
            env_s = math.exp(-t_in_beat * 24.0)
            nv_l = noise_tbl[i & (noise_len - 1)]
            nv_r = noise_tbl[(i + 371) & (noise_len - 1)]
            body = math.sin(tau * 185.0 * t_in_beat) * 0.4
            snare_l = (nv_l * 0.75 + body) * env_s * 0.34
            snare_r = (nv_r * 0.75 + body) * env_s * 0.34

        hat_env = math.exp(-t_in_16 * (55.0 if (step16 % 2 == 0) else 28.0))
        hat_amp = 0.07 if (step16 % 2 == 0) else 0.13
        hat_l = noise_tbl[(i * 3) & (noise_len - 1)] * hat_env * hat_amp
        hat_r = noise_tbl[(i * 3 + 511) & (noise_len - 1)] * hat_env * hat_amp

        # 3. Sidechained Saw/Sub Rolling Bassline
        sidechain = min(1.0, t_in_beat / 0.11) if has_kick else 1.0
        bass_midi = root_midi + (12 if (step16 % 4 == 2) else 0)
        bass_hz = midi_to_hz(bass_midi)
        phase_bass = (phase_bass + bass_hz * inv_sr) % 1.0
        saw_bass = (2.0 * phase_bass - 1.0) * 0.65 + math.sin(tau * phase_bass) * 0.55
        lp_bass += filter_open * (saw_bass - lp_bass)
        bass_sig = lp_bass * 0.32 * sidechain

        # 4. Wide Stereo Detuned Synthwave Arpeggiator
        arp_note = root_midi + 12 + arp_offsets[step16 % len(arp_offsets)]
        arp_hz = midi_to_hz(arp_note)
        phase_arp_l = (phase_arp_l + arp_hz * 0.997 * inv_sr) % 1.0
        phase_arp_r = (phase_arp_r + arp_hz * 1.003 * inv_sr) % 1.0
        arp_env = math.exp(-t_in_16 * 12.0) * (0.20 + 0.10 * filter_open) * (0.55 + 0.45 * sidechain)
        arp_l = ((2.0 * phase_arp_l - 1.0) * 0.5 + math.sin(tau * phase_arp_l) * 0.5) * arp_env
        arp_r = ((2.0 * phase_arp_r - 1.0) * 0.5 + math.sin(tau * phase_arp_r) * 0.5) * arp_env

        # 5. Soaring High-Octane Lead Synth Melody in Chorus/Drop sections
        lead_l = 0.0
        lead_r = 0.0
        if has_lead:
            mel_step = ((bar_idx % 2) * 8) + (step16 // 2)
            lead_offset = lead_melody[mel_step % len(lead_melody)]
            if lead_offset >= 0:
                lead_hz = midi_to_hz(root_midi + 24 + lead_offset)
                phase_lead = (phase_lead + lead_hz * inv_sr) % 1.0
                sq = 0.7 if phase_lead < 0.48 else -0.7
                l_sig = (sq * 0.55 + math.sin(tau * phase_lead) * 0.45) * 0.21 * (0.65 + 0.35 * sidechain)
                pan = 0.5 + 0.22 * math.sin(t * 1.8)
                lead_l = l_sig * (1.2 - pan)
                lead_r = l_sig * (0.2 + pan)

        mix_l = kick + bass_sig + snare_l + hat_l + arp_l * 1.15 + arp_r * 0.25 + lead_l
        mix_r = kick + bass_sig + snare_r + hat_r + arp_r * 1.15 + arp_l * 0.25 + lead_r

        # Soft warmth saturation limiter
        out_l = math.tanh(mix_l * 1.15) * 0.86
        out_r = math.tanh(mix_r * 1.15) * 0.86
        left[i] = int(max(-32767, min(32767, out_l * 32767.0)))
        right[i] = int(max(-32767, min(32767, out_r * 32767.0)))

    save_stereo_wav(filename, left, right)


def generate_showroom_music(filename: str, bpm: float = 110.0, bars: int = 24) -> None:
    beat_sec = 60.0 / bpm
    bar_sec = beat_sec * 4.0
    total_samples = int(round(bar_sec * bars * SR))
    left = array.array("h", [0]) * total_samples
    right = array.array("h", [0]) * total_samples

    chords = [
        [45, 52, 57, 60, 64],  # Am9
        [41, 48, 53, 57, 60],  # Fmaj7
        [48, 55, 60, 64, 67],  # Cmaj7
        [43, 50, 55, 59, 62],  # G6
    ]
    rng = random.Random(404)
    noise_len = 8192
    noise_tbl = [rng.uniform(-1.0, 1.0) for _ in range(noise_len)]
    inv_sr = 1.0 / SR
    tau = math.tau

    for i in range(total_samples):
        t = i * inv_sr
        bar_idx = int(t / bar_sec)
        t_in_bar = t - bar_idx * bar_sec
        t_in_beat = t_in_bar % beat_sec
        chord = chords[bar_idx % len(chords)]

        # Deep warm lounge kick
        kick = 0.0
        if t_in_beat < 0.24:
            kf = 40.0 + 75.0 * math.exp(-t_in_beat * 28.0)
            kick = math.sin(tau * kf * t_in_beat) * math.exp(-t_in_beat * 12.0) * 0.44

        # Lush stereo chorus pad
        pad_l = 0.0
        pad_r = 0.0
        for idx, note in enumerate(chord[1:]):
            hz = midi_to_hz(note)
            pad_l += math.sin(tau * hz * 0.9985 * t + idx) * 0.075
            pad_r += math.sin(tau * hz * 1.0015 * t + idx * 1.4) * 0.075

        # Sub bass
        sub = math.sin(tau * midi_to_hz(chord[0]) * t) * 0.26 * min(1.0, t_in_beat / 0.14)

        # Soft brushed shaker
        t8 = t_in_bar % (beat_sec * 0.5)
        shaker = noise_tbl[i & (noise_len - 1)] * math.exp(-t8 * 42.0) * 0.05

        ml = math.tanh((kick + sub + pad_l + shaker) * 1.05) * 0.80
        mr = math.tanh((kick + sub + pad_r + shaker * 0.9) * 1.05) * 0.80
        left[i] = int(ml * 32767.0)
        right[i] = int(mr * 32767.0)

    save_stereo_wav(filename, left, right)


def generate_ambience_loop(filename: str, duration_sec: float, mode: str) -> None:
    n = int(round(duration_sec * SR))
    left = array.array("h", [0]) * n
    right = array.array("h", [0]) * n
    rng = random.Random(hash(mode) & 0xFFFFFFFF)
    inv_sr = 1.0 / SR
    tau = math.tau

    lp_l = 0.0
    lp_r = 0.0
    bp_l = 0.0
    bp_r = 0.0

    for i in range(n):
        t = i * inv_sr
        # Seamless crossfade envelope angle
        ang = (t / duration_sec) * tau
        nl = rng.uniform(-1.0, 1.0)
        nr = rng.uniform(-1.0, 1.0)

        if mode == "waterfall":
            # Rich cascading whitewater roar + low plunge-pool rumble
            lp_l += 0.045 * (nl - lp_l)
            lp_r += 0.045 * (nr - lp_r)
            bp_l += 0.22 * (nl - bp_l)
            bp_r += 0.22 * (nr - bp_r)
            swell = 0.82 + 0.18 * math.sin(ang * 3.0)
            sl = (lp_l * 1.35 + bp_l * 0.42) * swell
            sr_v = (lp_r * 1.35 + bp_r * 0.42) * swell
        elif mode == "ocean":
            # Rhythmic coastal ocean waves rolling onto shore
            wave_env = 0.30 + 0.70 * (0.5 + 0.5 * math.sin(ang * 2.0)) ** 1.8
            wave_env2 = 0.30 + 0.70 * (0.5 + 0.5 * math.sin(ang * 2.0 + 0.6)) ** 1.8
            lp_l += (0.02 + 0.12 * wave_env) * (nl - lp_l)
            lp_r += (0.02 + 0.12 * wave_env2) * (nr - lp_r)
            sl = lp_l * 0.85 * wave_env
            sr_v = lp_r * 0.85 * wave_env2
        elif mode == "rain":
            # Crisp stereo raindrop patter + distant storm wind
            lp_l += 0.32 * (nl - lp_l)
            lp_r += 0.32 * (nr - lp_r)
            rumble = math.sin(ang * 5.0 + math.sin(ang * 2.0)) * 0.08
            sl = lp_l * 0.42 + rumble
            sr_v = lp_r * 0.42 + rumble
        elif mode == "wind":
            # High-altitude howling mountain pass wind
            gust = 0.45 + 0.55 * (0.5 + 0.5 * math.sin(ang * 2.0 + math.cos(ang)))
            lp_l += (0.015 + 0.035 * gust) * (nl - lp_l)
            lp_r += (0.015 + 0.035 * gust) * (nr - lp_r)
            whistle = math.sin(tau * (290.0 + 45.0 * gust) * t) * 0.025 * gust
            sl = lp_l * 1.4 * gust + whistle
            sr_v = lp_r * 1.4 * gust + whistle * 0.85
        else:  # city_night
            # Deep urban Tokyo/Industrial highway hum & distant neon transformer drone
            lp_l += 0.018 * (nl - lp_l)
            lp_r += 0.018 * (nr - lp_r)
            hum = math.sin(tau * 60.0 * t) * 0.06 + math.sin(tau * 120.0 * t) * 0.03
            passby = math.exp(-((t % 6.0 - 3.0) ** 2) * 1.6) * 0.25
            sl = lp_l * (0.9 + passby) + hum
            sr_v = lp_r * (0.9 + passby) + hum

        left[i] = int(max(-32767, min(32767, sl * 24000.0)))
        right[i] = int(max(-32767, min(32767, sr_v * 24000.0)))

    save_stereo_wav(filename, left, right)


def generate_vehicle_sfx() -> None:
    inv_sr = 1.0 / SR
    tau = math.tau
    rng = random.Random(777)

    # 1. Tire Screech Loop (3.5s seamless stereo asphalt rubber squeal)
    n_screech = int(3.5 * SR)
    sl_arr = array.array("h", [0]) * n_screech
    sr_arr = array.array("h", [0]) * n_screech
    ph1 = 0.0
    ph2 = 0.0
    for i in range(n_screech):
        t = i * inv_sr
        ang = (t / 3.5) * tau
        vib = math.sin(ang * 14.0) * 38.0 + math.cos(ang * 9.0) * 22.0
        f1 = 1080.0 + vib
        f2 = 1620.0 - vib * 0.7
        ph1 = (ph1 + f1 * inv_sr) % 1.0
        ph2 = (ph2 + f2 * inv_sr) % 1.0
        grit = rng.uniform(-0.35, 0.35)
        sig = math.tanh((math.sin(tau * ph1) * 0.55 + math.sin(tau * ph2) * 0.35 + grit) * 1.7) * 0.42
        sl_arr[i] = int(sig * 32767.0)
        sr_arr[i] = int(sig * 0.96 * 32767.0)
    save_stereo_wav("sfx_tire_screech_loop.wav", sl_arr, sr_arr)

    # 2. Nitro Sonic Boom + Afterburner Ignition (1.1s stereo)
    n_nit = int(1.1 * SR)
    nl_arr = array.array("h", [0]) * n_nit
    nr_arr = array.array("h", [0]) * n_nit
    ph = 0.0
    lp = 0.0
    for i in range(n_nit):
        t = i * inv_sr
        boom = math.sin(tau * (95.0 * math.exp(-t * 4.5) + 32.0) * t) * math.exp(-t * 5.0) * 0.75
        jet_f = 380.0 + 1150.0 * min(1.0, t * 1.4)
        ph = (ph + jet_f * inv_sr) % 1.0
        wn = rng.uniform(-1.0, 1.0)
        lp += 0.35 * (wn - lp)
        env = math.exp(-t * 1.8)
        sig_l = math.tanh((boom + (lp * 0.55 + math.sin(tau * ph) * 0.22) * env) * 1.3) * 0.78
        sig_r = math.tanh((boom + (rng.uniform(-0.5, 0.5) * 0.55 + math.sin(tau * ph * 1.01) * 0.22) * env) * 1.3) * 0.78
        nl_arr[i] = int(sig_l * 32767.0)
        nr_arr[i] = int(sig_r * 32767.0)
    save_stereo_wav("sfx_nitro_ignite.wav", nl_arr, nr_arr)

    # 3. Heavy Metallic Vehicle Collision / Barrier Impact (0.75s stereo)
    n_cr = int(0.75 * SR)
    cl_arr = array.array("h", [0]) * n_cr
    cr_arr = array.array("h", [0]) * n_cr
    lp_c = 0.0
    for i in range(n_cr):
        t = i * inv_sr
        thud = math.sin(tau * (120.0 * math.exp(-t * 11.0) + 36.0) * t) * math.exp(-t * 8.5) * 0.8
        clang = (math.sin(tau * 412.0 * t) * 0.25 + math.sin(tau * 689.0 * t) * 0.18) * math.exp(-t * 14.0)
        lp_c += 0.42 * (rng.uniform(-1.0, 1.0) - lp_c)
        crunch = lp_c * math.exp(-t * 9.5) * 0.65
        sig = math.tanh((thud + clang + crunch) * 1.4) * 0.82
        cl_arr[i] = int(sig * 32767.0)
        cr_arr[i] = int(sig * 0.95 * 32767.0)
    save_stereo_wav("sfx_crash_heavy.wav", cl_arr, cr_arr)

    # 4. Turbo Blow-Off Valve Gear Shift (0.32s stereo "psshh-flutter")
    n_sh = int(0.32 * SR)
    sh_l = array.array("h", [0]) * n_sh
    sh_r = array.array("h", [0]) * n_sh
    bp = 0.0
    for i in range(n_sh):
        t = i * inv_sr
        flutter = 0.65 + 0.35 * math.sin(tau * 26.0 * t)
        bp += 0.48 * (rng.uniform(-1.0, 1.0) - bp)
        whistle = math.sin(tau * (2400.0 - t * 3200.0) * t) * 0.22
        env = math.exp(-t * 11.5) * flutter
        sig = (bp * 0.62 + whistle) * env * 0.68
        sh_l[i] = int(max(-32767, min(32767, sig * 32767.0)))
        sh_r[i] = int(max(-32767, min(32767, sig * 0.94 * 32767.0)))
    save_stereo_wav("sfx_gear_blowoff.wav", sh_l, sh_r)


if __name__ == "__main__":
    print("[AAA Audio] Generating 44.1 kHz Stereo Racing Soundtracks, Ambience & Vehicle SFX...")
    generate_racing_music(
        "music_asphalt_rush.wav",
        bpm=128.0,
        bars=40,
        root_notes=[40, 40, 43, 45, 40, 40, 47, 45],  # Em -> G -> A -> B -> A
        arp_offsets=[0, 3, 7, 12, 7, 3, 10, 7],
        lead_melody=[0, -1, 3, 7, 10, 7, 12, 10, 7, -1, 5, 7, 3, 0, 7, -1],
        style="rush",
    )
    generate_racing_music(
        "music_midnight_tokyo.wav",
        bpm=136.0,
        bars=42,
        root_notes=[38, 38, 41, 43, 45, 45, 41, 43],  # Dm -> F -> G -> A -> F -> G
        arp_offsets=[0, 7, 10, 12, 15, 12, 10, 7],
        lead_melody=[12, 10, 7, -1, 5, 7, 10, -1, 12, 15, 14, 12, 10, 7, 5, -1],
        style="tokyo",
    )
    generate_showroom_music("music_menu_garage.wav", bpm=110.0, bars=24)

    generate_ambience_loop("amb_waterfall_river.wav", 18.0, "waterfall")
    generate_ambience_loop("amb_ocean_coastal.wav", 18.0, "ocean")
    generate_ambience_loop("amb_rain_storm.wav", 18.0, "rain")
    generate_ambience_loop("amb_mountain_wind.wav", 16.0, "wind")
    generate_ambience_loop("amb_city_night.wav", 16.0, "city_night")

    generate_vehicle_sfx()
    print("[AAA Audio] All stereo audio streams generated successfully!")
