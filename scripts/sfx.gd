extends Node
# Autoloaded as "Sfx". All sounds are synthesized at startup (no audio files):
# short sine sweeps and noise bursts baked into AudioStreamWAVs, played
# through a small round-robin pool of AudioStreamPlayers.

const SAMPLE_RATE := 22050
const POOL_SIZE := 8

var sounds := {}
var players: Array = []
var next_player := 0


func _ready() -> void:
	_install_limiter()
	for i in POOL_SIZE:
		var p := AudioStreamPlayer.new()
		add_child(p)
		players.append(p)

	sounds["click"] = _to_wav(_sweep(900.0, 600.0, 0.07, 0.3, 6.0))
	sounds["tick"] = _to_wav(_sweep(1400.0, 1050.0, 0.035, 0.22, 9.0))
	sounds["buy"] = _to_wav(_concat([
		_sweep(523.0, 523.0, 0.07, 0.28, 5.0),
		_sweep(784.0, 784.0, 0.1, 0.28, 5.0),
	]))
	sounds["ignite"] = _to_wav(_mix(
		_sweep(80.0, 700.0, 0.6, 0.4, 2.5),
		_noise_burst(0.6, 0.15, 3.0)
	))
	sounds["feed"] = _to_wav(_sweep(140.0, 60.0, 0.2, 0.5, 6.0))
	sounds["upgrade"] = _to_wav(_concat([
		_sweep(880.0, 880.0, 0.06, 0.22, 4.0),
		_sweep(1175.0, 1175.0, 0.06, 0.22, 4.0),
		_sweep(1568.0, 1568.0, 0.12, 0.22, 4.0),
	]))
	sounds["comet"] = _to_wav(_concat([
		_sweep(1568.0, 1568.0, 0.07, 0.25, 4.0),
		_sweep(1975.0, 1975.0, 0.07, 0.25, 4.0),
		_sweep(2349.0, 1175.0, 0.18, 0.25, 4.0),
	]))
	sounds["blackhole"] = _to_wav(_mix(
		_sweep(180.0, 18.0, 1.7, 0.5, 1.8),
		_noise_burst(1.7, 0.2, 2.2)
	))
	sounds["collapse"] = _to_wav(_mix(
		_sweep(320.0, 35.0, 0.9, 0.45, 2.5),
		_noise_burst(0.9, 0.12, 3.5)
	))
	sounds["fuse"] = _to_wav(_mix(
		_sweep(1300.0, 350.0, 0.14, 0.25, 5.0),
		_sweep(650.0, 175.0, 0.14, 0.15, 5.0)
	))
	sounds["nova"] = _to_wav(_mix(
		_noise_burst(1.4, 0.5, 3.0),
		_sweep(70.0, 25.0, 1.4, 0.5, 2.0)
	))


func _install_limiter() -> void:
	# Music crossfades plus a burst of effects can sum past full scale,
	# which distorts harshly. A limiter on the master bus guarantees they
	# never do.
	var bus := AudioServer.get_bus_index("Master")
	if AudioServer.get_bus_effect_count(bus) > 0:
		return
	var fx: AudioEffect = null
	if ClassDB.class_exists("AudioEffectHardLimiter"):
		fx = ClassDB.instantiate("AudioEffectHardLimiter")
	elif ClassDB.class_exists("AudioEffectLimiter"):
		fx = ClassDB.instantiate("AudioEffectLimiter")
	if fx != null:
		AudioServer.add_bus_effect(bus, fx)


func play(sound_name: String, volume_db := -6.0) -> void:
	if not sounds.has(sound_name):
		return
	var p: AudioStreamPlayer = players[next_player]
	next_player = (next_player + 1) % players.size()
	p.stream = sounds[sound_name]
	p.volume_db = volume_db
	# Slight pitch drift keeps rapid repeated sounds from feeling robotic.
	p.pitch_scale = randf_range(0.95, 1.06)
	p.play()


# --- synthesis helpers ---

func _sweep(f0: float, f1: float, dur: float, vol: float, decay: float) -> PackedFloat32Array:
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / float(n)
		var f: float = lerp(f0, f1, t)
		phase += TAU * f / SAMPLE_RATE
		out[i] = sin(phase) * vol * exp(-decay * t)
	return out


func _noise_burst(dur: float, vol: float, decay: float) -> PackedFloat32Array:
	var n := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	var last := 0.0
	for i in n:
		var t := float(i) / float(n)
		# Cheap lowpass: blend each sample with the previous for a deeper rumble.
		last = lerp(last, rng.randf_range(-1.0, 1.0), 0.35)
		out[i] = last * vol * exp(-decay * t)
	return out


func _concat(parts: Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for part in parts:
		out.append_array(part)
	return out


func _mix(a: PackedFloat32Array, b: PackedFloat32Array) -> PackedFloat32Array:
	var n: int = max(a.size(), b.size())
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var v := 0.0
		if i < a.size():
			v += a[i]
		if i < b.size():
			v += b[i]
		out[i] = v
	return out


func _to_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clamp(samples[i], -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.data = bytes
	return wav
