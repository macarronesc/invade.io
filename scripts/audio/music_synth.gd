extends RefCounted
class_name MusicSynth

## MusicSynth: compone y sintetiza bucles de música procedural.
## Cada pista es una progresión de acordes con capas (colchón, bajo, arpegio y percusión).
## Las colas de las notas se escriben de forma circular, así que el bucle no tiene costuras.
## Es puro y determinista: se puede ejecutar en un hilo aparte y probar sin audio.

const MIX_RATE := 22050
const PEAK := 0.8
## Bump when synthesis changes; track specifications are included in the cache key too.
const CACHE_VERSION := 1

## Acordes en notas MIDI. Menú: Cmaj7 - Am7 - Fmaj7 - G (sereno). Batalla: Am - F - C - G (épico).
const TRACKS = {
	"menu": {
		"bpm": 76, "beats_per_chord": 8,
		"chords": [[60, 64, 67, 71], [57, 60, 64, 67], [53, 57, 60, 64], [55, 59, 62, 67]],
		"bass_step": 4.0, "arp_step": 1.0, "drums": false, "seed": 7,
	},
	"battle": {
		"bpm": 104, "beats_per_chord": 8,
		"chords": [[57, 60, 64], [53, 57, 60], [48, 52, 55], [55, 59, 62]],
		"bass_step": 1.0, "arp_step": 0.5, "drums": true, "seed": 11,
	},
}

static func midi_to_freq(note: float) -> float:
	return 440.0 * pow(2.0, (note - 69.0) / 12.0)

static func loop_seconds(spec: Dictionary) -> float:
	return spec["chords"].size() * spec["beats_per_chord"] * 60.0 / spec["bpm"]

static func render_track(track_id: String) -> PackedFloat32Array:
	return render(TRACKS[track_id])

## Pre-rendered loops shipped by the browser demo (see tools/render_web_music.gd). Single-threaded
## web builds cannot synthesize them off the main thread without freezing a phone for seconds.
const BUNDLED_DIRECTORY := "res://assets/audio/music"

## Raw 16-bit mono PCM named after the cache key, so a stale file is never reused.
static func bundled_path(track: String, directory: String = BUNDLED_DIRECTORY) -> String:
	return _cache_path(track, directory).trim_suffix(".wav") + ".pcm"

static func _frames(track: String) -> int:
	return int(loop_seconds(TRACKS[track]) * MIX_RATE)

static func _read_bundled_track(track: String, directory: String) -> AudioStreamWAV:
	var path := bundled_path(track, directory)
	if not FileAccess.file_exists(path):
		return null
	var pcm := FileAccess.get_file_as_bytes(path)
	if pcm.size() != _frames(track) * 2:
		return null
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.data = pcm
	return _looped(wav, _frames(track))

static func save_bundled_track(track: String, directory: String = BUNDLED_DIRECTORY) -> Error:
	var wav := to_wav(render_track(track), true)
	DirAccess.make_dir_recursive_absolute(directory)
	var file := FileAccess.open(bundled_path(track, directory), FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_buffer(wav.data)
	return OK

## The cache is disposable; storage failures must never silence the generated track.
static func load_or_render_track(track: String, directory: String = "user://music_cache", bundled: String = BUNDLED_DIRECTORY) -> AudioStreamWAV:
	var packaged := _read_bundled_track(track, bundled)
	if packaged != null:
		return packaged
	var path := _cache_path(track, directory)
	var frames := _frames(track)
	var cached := _read_cached_track(path, frames)
	if cached != null:
		return cached
	var wav := to_wav(render_track(track), true)
	if DirAccess.make_dir_recursive_absolute(directory) == OK and DirAccess.dir_exists_absolute(directory):
		var temporary := path.trim_suffix(".wav") + ".tmp.wav"
		if wav.save_to_wav(temporary) == OK and DirAccess.rename_absolute(temporary, path) == OK:
			for old in DirAccess.get_files_at(directory):
				if old.begins_with(track + "-") and old.ends_with(".wav") and old != path.get_file():
					DirAccess.remove_absolute(directory.path_join(old))
		if FileAccess.file_exists(temporary):
			DirAccess.remove_absolute(temporary)
	return wav

static func _cache_path(track: String, directory: String) -> String:
	var key := JSON.stringify([CACHE_VERSION, MIX_RATE, PEAK, TRACKS[track]]).sha256_text()
	return directory.path_join("%s-%s.wav" % [track, key])

static func _read_cached_track(path: String, frames: int) -> AudioStreamWAV:
	if not FileAccess.file_exists(path):
		return null
	var file := FileAccess.open(path, FileAccess.READ)
	if not file or file.get_length() < 44 or file.get_length() > frames * 2 + 4096:
		return null
	var header := file.get_buffer(12)
	file.close()
	if header.slice(0, 4).get_string_from_ascii() != "RIFF" or header.slice(8, 12).get_string_from_ascii() != "WAVE":
		return null
	var wav := AudioStreamWAV.load_from_file(path)
	if wav == null or wav.format != AudioStreamWAV.FORMAT_16_BITS or wav.stereo or wav.mix_rate != MIX_RATE or wav.data.size() != frames * 2:
		return null
	return _looped(wav, frames)

static func _looped(wav: AudioStreamWAV, frames: int) -> AudioStreamWAV:
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = frames
	return wav

static func render(spec: Dictionary) -> PackedFloat32Array:
	var buf := PackedFloat32Array()
	buf.resize(int(loop_seconds(spec) * MIX_RATE))
	var rng := RandomNumberGenerator.new()
	rng.seed = spec.get("seed", 1)
	var beat: float = 60.0 / spec["bpm"]
	var chord_len: float = spec["beats_per_chord"] * beat

	var arp_cache: Dictionary = {}
	var bass_step: float = spec["bass_step"] * beat
	var bass_dur := minf(bass_step, 0.6)
	var bass_frames := int(bass_dur * MIX_RATE)
	var arp_step: float = spec["arp_step"] * beat
	var arp_dur := arp_step * 1.6
	var arp_frames := int(arp_dur * MIX_RATE)

	for c in spec["chords"].size():
		var chord: Array = spec["chords"][c]
		var t0: float = c * chord_len
		# 1. Colchón: el acorde sostenido con ataque y cola lentos
		var pad_freqs: Array[float] = []
		pad_freqs.resize(chord.size())
		for i in chord.size():
			pad_freqs[i] = midi_to_freq(chord[i])
		_add_chord_pad(buf, t0, chord_len + 0.9, pad_freqs, 0.055, 0.45, 0.9, 0.3)
		# 2. Bajo: la fundamental dos octavas abajo, pulsada (una muestra por acorde)
		var bass_buf := PackedFloat32Array()
		if bass_frames > 0:
			bass_buf.resize(bass_frames)
			_add_tone(bass_buf, 0.0, bass_dur, midi_to_freq(chord[0] - 24), 0.16, 0.01, 0.15, 3.5, 0.35)
		var t := 0.0
		while t < chord_len - 0.001:
			_mix_buf(buf, bass_buf, t0 + t)
			t += bass_step
		# 3. Arpegio: recorre las notas del acorde una octava arriba, con variaciones deterministas
		var k := 0
		t = 0.0
		while t < chord_len - 0.001:
			var note: int = chord[k % chord.size()] + 12
			if rng.randf() < 0.2:
				note += 12
			if arp_frames > 0:
				var arp_buf: PackedFloat32Array
				if arp_cache.has(note):
					arp_buf = arp_cache[note]
				else:
					arp_buf = PackedFloat32Array()
					arp_buf.resize(arp_frames)
					_add_tone(arp_buf, 0.0, arp_dur, midi_to_freq(note), 0.035, 0.005, 0.1, 7.0, 0.1)
					arp_cache[note] = arp_buf
				_mix_buf(buf, arp_buf, t0 + t)
			k += 1
			t += arp_step
		# 4. Percusión suave: bombo en las partes fuertes y hi-hat en los contratiempos
		if spec.get("drums", false):
			for b in spec["beats_per_chord"]:
				if b % 2 == 0:
					_add_kick(buf, t0 + b * beat)
				_add_hat(buf, t0 + (b + 0.5) * beat, rng)

	_normalize(buf)
	return buf

## Mezcla `src` de forma circular en `dst` a partir de `start` (segundos) sin ramas por muestra.
static func _mix_buf(dst: PackedFloat32Array, src: PackedFloat32Array, start: float) -> void:
	var n := dst.size()
	var total := src.size()
	if n <= 0 or total <= 0:
		return
	var idx := int(start * MIX_RATE) % n
	var pos := 0
	while pos < total:
		var count := mini(total - pos, n - idx)
		for _i in count:
			dst[idx] += src[pos]
			idx += 1
			pos += 1
		if idx >= n:
			idx = 0

## Suma un acorde sostenido (sin `decay`) compartiendo envolvente y acceso al búfer entre voces.
static func _add_chord_pad(buf: PackedFloat32Array, start: float, duration: float, freqs: Array[float],
		volume: float, attack: float, release: float, harmonic: float) -> void:
	var n := buf.size()
	var frames := int(duration * MIX_RATE)
	var voices := freqs.size()
	if n <= 0 or frames <= 0 or voices == 0:
		return
	var attack_frames := maxf(1.0, attack * MIX_RATE)
	var release_frames := maxf(1.0, release * MIX_RATE)
	var attack_end := mini(frames, int(ceil(attack_frames)))
	var release_start := maxi(0, frames - int(floor(release_frames)))
	if attack_end > release_start or (voices != 3 and voices != 4):
		for freq in freqs:
			_add_tone(buf, start, duration, freq, volume, attack, release, 0.0, harmonic)
		return
	var idx := int(start * MIX_RATE) % n
	var h2 := 2.0 * harmonic
	var a_step := volume / attack_frames
	var r_step := volume / release_frames
	var inc0 := TAU * freqs[0] / MIX_RATE
	var inc1 := TAU * freqs[1] / MIX_RATE
	var inc2 := TAU * freqs[2] / MIX_RATE
	var ds0 := sin(inc0)
	var dc0 := cos(inc0)
	var ds1 := sin(inc1)
	var dc1 := cos(inc1)
	var ds2 := sin(inc2)
	var dc2 := cos(inc2)
	var s0 := 0.0
	var c0 := 1.0
	var s1 := 0.0
	var c1 := 1.0
	var s2 := 0.0
	var c2 := 1.0
	var ds3 := 0.0
	var dc3 := 1.0
	var s3 := 0.0
	var c3 := 1.0
	if voices == 4:
		var inc3 := TAU * freqs[3] / MIX_RATE
		ds3 = sin(inc3)
		dc3 = cos(inc3)
	var pos := 0
	for phase in 3:
		var seg_end := attack_end if phase == 0 else (release_start if phase == 1 else frames)
		var env_step := a_step if phase == 0 else (0.0 if phase == 1 else -r_step)
		while pos < seg_end:
			var count := mini(seg_end - pos, n - idx)
			var env := pos * a_step if phase == 0 else (volume if phase == 1 else (frames - pos) * r_step)
			if voices == 3:
				for _i in count:
					buf[idx] += (s0 * (1.0 + h2 * c0) + s1 * (1.0 + h2 * c1) + s2 * (1.0 + h2 * c2)) * env
					env += env_step
					var ns0 := s0 * dc0 + c0 * ds0
					c0 = c0 * dc0 - s0 * ds0
					s0 = ns0
					var ns1 := s1 * dc1 + c1 * ds1
					c1 = c1 * dc1 - s1 * ds1
					s1 = ns1
					var ns2 := s2 * dc2 + c2 * ds2
					c2 = c2 * dc2 - s2 * ds2
					s2 = ns2
					idx += 1
			else:
				for _i in count:
					buf[idx] += (s0 * (1.0 + h2 * c0) + s1 * (1.0 + h2 * c1) + s2 * (1.0 + h2 * c2) + s3 * (1.0 + h2 * c3)) * env
					env += env_step
					var ns0 := s0 * dc0 + c0 * ds0
					c0 = c0 * dc0 - s0 * ds0
					s0 = ns0
					var ns1 := s1 * dc1 + c1 * ds1
					c1 = c1 * dc1 - s1 * ds1
					s1 = ns1
					var ns2 := s2 * dc2 + c2 * ds2
					c2 = c2 * dc2 - s2 * ds2
					s2 = ns2
					var ns3 := s3 * dc3 + c3 * ds3
					c3 = c3 * dc3 - s3 * ds3
					s3 = ns3
					idx += 1
			pos += count
			if idx >= n:
				idx = 0

## Nota sinusoidal con 2º armónico. `decay` > 0 añade caída exponencial (pulsos); 0 = sostenida.
static func _add_tone(buf: PackedFloat32Array, start: float, duration: float, freq: float, volume: float,
		attack: float, release: float, decay: float, harmonic: float) -> void:
	var n := buf.size()
	var frames := int(duration * MIX_RATE)
	if n <= 0 or frames <= 0:
		return
	var idx := int(start * MIX_RATE) % n
	var inc := TAU * freq / MIX_RATE
	# Rotation oscillator eliminates per-sample sin()/cos(); float64 drift stays far below 16-bit PCM precision.
	var ds := sin(inc)
	var dc := cos(inc)
	var s := 0.0
	var c := 1.0
	var h2 := 2.0 * harmonic
	var attack_frames := maxf(1.0, attack * MIX_RATE)
	var release_frames := maxf(1.0, release * MIX_RATE)
	var inv_attack := 1.0 / attack_frames
	var inv_release := 1.0 / release_frames
	var attack_end := mini(frames, int(ceil(attack_frames)))
	var release_start := maxi(0, frames - int(floor(release_frames)))
	var has_decay := decay > 0.0
	var decay_step := exp(-decay / MIX_RATE) if has_decay else 1.0
	var amp := volume
	if attack_end <= release_start and not has_decay:
		var a_step := volume * inv_attack
		var r_step := volume * inv_release
		var env := 0.0
		for i in attack_end:
			buf[idx] += s * (1.0 + h2 * c) * env
			env += a_step
			var next_s := s * dc + c * ds
			c = c * dc - s * ds
			s = next_s
			idx += 1
			if idx >= n:
				idx = 0
		for i in range(attack_end, release_start):
			buf[idx] += s * (1.0 + h2 * c) * volume
			var next_s := s * dc + c * ds
			c = c * dc - s * ds
			s = next_s
			idx += 1
			if idx >= n:
				idx = 0
		env = (frames - release_start) * r_step
		for i in range(release_start, frames):
			buf[idx] += s * (1.0 + h2 * c) * env
			env -= r_step
			var next_s := s * dc + c * ds
			c = c * dc - s * ds
			s = next_s
			idx += 1
			if idx >= n:
				idx = 0
		return
	if attack_end <= release_start:
		var env := 0.0
		for i in attack_end:
			buf[idx] += s * (1.0 + h2 * c) * amp * env
			amp *= decay_step
			env += inv_attack
			var next_s := s * dc + c * ds
			c = c * dc - s * ds
			s = next_s
			idx += 1
			if idx >= n:
				idx = 0
		for i in range(attack_end, release_start):
			buf[idx] += s * (1.0 + h2 * c) * amp
			amp *= decay_step
			var next_s := s * dc + c * ds
			c = c * dc - s * ds
			s = next_s
			idx += 1
			if idx >= n:
				idx = 0
		env = (frames - release_start) * inv_release
		for i in range(release_start, frames):
			buf[idx] += s * (1.0 + h2 * c) * amp * env
			amp *= decay_step
			env -= inv_release
			var next_s := s * dc + c * ds
			c = c * dc - s * ds
			s = next_s
			idx += 1
			if idx >= n:
				idx = 0
		return
	for i in frames:
		var env := minf(1.0, i * inv_attack) * minf(1.0, (frames - i) * inv_release)
		buf[idx] += s * (1.0 + h2 * c) * amp * env
		if has_decay:
			amp *= decay_step
		var next_s := s * dc + c * ds
		c = c * dc - s * ds
		s = next_s
		idx += 1
		if idx >= n:
			idx = 0

static func _add_kick(buf: PackedFloat32Array, start: float) -> void:
	var n := buf.size()
	var frames := int(0.16 * MIX_RATE)
	var first := int(start * MIX_RATE)
	var phase := 0.0
	for i in frames:
		var x := float(i) / frames
		phase += TAU * lerpf(120.0, 42.0, sqrt(x)) / MIX_RATE
		buf[(first + i) % n] += sin(phase) * 0.30 * (1.0 - x) * (1.0 - x)

static func _add_hat(buf: PackedFloat32Array, start: float, rng: RandomNumberGenerator) -> void:
	var n := buf.size()
	var frames := int(0.035 * MIX_RATE)
	var first := int(start * MIX_RATE)
	var prev := 0.0
	for i in frames:
		var noise := rng.randf_range(-1.0, 1.0)
		# Diferencia de muestras: filtro paso alto barato para un siseo metálico
		buf[(first + i) % n] += (noise - prev) * 0.025 * (1.0 - float(i) / frames)
		prev = noise

static func _normalize(buf: PackedFloat32Array) -> void:
	var peak := 0.0
	for v in buf:
		peak = maxf(peak, absf(v))
	if peak <= 0.0:
		return
	var gain := PEAK / peak
	for i in buf.size():
		buf[i] *= gain

## Empaqueta muestras como AudioStreamWAV de 16 bits (opcionalmente en bucle sin costuras)
static func to_wav(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = data
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = samples.size()
	return wav
