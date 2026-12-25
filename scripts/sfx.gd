class_name Sfx
extends RefCounted
## Процедурный саунд-дизайн. Все звуки синтезируются в памяти, внешние WAV/OGG не нужны.

static var cache := {}
const RATE := 24000


static func _wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.stereo = false
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		var v := clampf(samples[i], -1.0, 1.0)
		bytes.encode_s16(i * 2, int(v * 30000.0))
	stream.data = bytes
	return stream


static func _shot(length: float, decay: float, low_pass: float, boom_hz: float, boom: float, seed_value: int) -> AudioStreamWAV:
	var count := int(length * RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var low := 0.0
	var mid := 0.0
	for i in count:
		var t := float(i) / float(RATE)
		var noise := rng.randf_range(-1.0, 1.0)
		low += (noise - low) * low_pass
		mid += (noise - mid) * minf(0.9, low_pass * 2.8)
		var crack := noise * exp(-t * decay * 5.5) * 0.48
		var body := low * exp(-t * decay) * 1.15
		var mid_body := (mid - low) * exp(-t * decay * 1.8) * 0.36
		var sub := sin(TAU * boom_hz * t) * exp(-t * 27.0) * boom
		var metal_tone := sin(TAU * (boom_hz * 7.4) * t) * exp(-t * 52.0) * 0.055
		# Два коротких отражения формируют плотный корпусной звук без внешнего реверб-файла.
		var echo := 0.0
		if t > 0.065:
			echo += (rng.randf_range(-1.0, 1.0) * 0.075) * exp(-(t - 0.065) * 13.0)
		if t > 0.13:
			echo += (rng.randf_range(-1.0, 1.0) * 0.035) * exp(-(t - 0.13) * 18.0)
		var value := crack + body + mid_body + sub + metal_tone + echo
		var driven := value * 1.35
		samples[i] = driven / sqrt(1.0 + driven * driven) * 0.92
	return _wav(samples)


static func _mechanical(length: float, pitch: float, decay: float, noise_mix: float, seed_value: int) -> AudioStreamWAV:
	var count := int(length * RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var low := 0.0
	for i in count:
		var t := float(i) / float(RATE)
		var env := exp(-t * decay)
		var noise := rng.randf_range(-1.0, 1.0)
		low += (noise - low) * 0.32
		var click := sin(TAU * pitch * t) * exp(-t * decay * 1.7)
		var scrape := (noise * 0.65 + low * 0.45) * env * noise_mix
		var transient := sin(TAU * pitch * 2.1 * t) * exp(-t * 75.0) * 0.18
		var driven := (click * 0.55 + scrape + transient) * 1.6
		samples[i] = driven / sqrt(1.0 + driven * driven) * 0.8
	return _wav(samples)


static func _step(seed_value: int, low_hz: float, duration: float, grit: float) -> AudioStreamWAV:
	var count := int(duration * RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var low := 0.0
	for i in count:
		var t := float(i) / float(RATE)
		var env := exp(-t * 29.0) * (1.0 - exp(-t * 220.0))
		var noise := rng.randf_range(-1.0, 1.0)
		low += (noise - low) * 0.12
		var thud := sin(TAU * low_hz * t) * exp(-t * 34.0)
		var texture := (noise * 0.55 + low * 0.8) * grit
		samples[i] = (thud * 0.72 + texture) * env
	return _wav(samples)


static func _radio() -> AudioStreamWAV:
	var count := int(0.42 * RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9182
	var phase := 0.0
	for i in count:
		var t := float(i) / float(RATE)
		var noise := rng.randf_range(-1.0, 1.0)
		phase += TAU * (700.0 + 80.0 * sin(TAU * 5.0 * t)) / float(RATE)
		var gate := 0.0
		if t < 0.055 or (t > 0.29 and t < 0.37):
			gate = 0.8
		elif t > 0.075 and t < 0.27:
			gate = 0.18
		samples[i] = (noise * 0.4 + sin(phase) * 0.2) * gate
	return _wav(samples)


static func get_sound(kind: String) -> AudioStreamWAV:
	if cache.has(kind):
		return cache[kind]
	var stream: AudioStreamWAV
	match kind:
		"rifle":
			stream = _shot(0.62, 9.5, 0.34, 74.0, 1.0, 1001)
		"m4":
			stream = _shot(0.52, 12.0, 0.43, 96.0, 0.78, 1002)
		"shotgun":
			stream = _shot(0.82, 6.5, 0.22, 58.0, 1.2, 1003)
		"pistol":
			stream = _shot(0.38, 17.0, 0.57, 128.0, 0.56, 1004)
		"hit":
			stream = _mechanical(0.085, 1650.0, 52.0, 0.12, 2001)
		"headshot":
			stream = _mechanical(0.14, 2380.0, 36.0, 0.09, 2002)
		"click", "reload_out":
			stream = _mechanical(0.12, 780.0, 44.0, 0.34, 2003)
		"reload_in":
			stream = _mechanical(0.17, 1120.0, 35.0, 0.28, 2004)
		"dry_fire":
			stream = _mechanical(0.075, 470.0, 62.0, 0.22, 2005)
		"gear":
			stream = _mechanical(0.22, 340.0, 22.0, 0.52, 2006)
		"impact_metal":
			stream = _mechanical(0.26, 520.0, 18.0, 0.46, 2007)
		"step":
			stream = _step(3001, 86.0, 0.14, 0.52)
		"step_heavy":
			stream = _step(3002, 62.0, 0.18, 0.36)
		"step_soft":
			stream = _step(3003, 118.0, 0.12, 0.72)
		"radio":
			stream = _radio()
		_:
			stream = _mechanical(0.06, 950.0, 65.0, 0.18, 9999)
	cache[kind] = stream
	return stream


static func play3d(parent: Node, kind: String, pos: Vector3, vol_db := 0.0, max_dist := 160.0, unit := 14.0) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var player := AudioStreamPlayer3D.new()
	player.stream = get_sound(kind)
	player.volume_db = vol_db
	player.max_distance = max_dist
	player.unit_size = unit
	player.pitch_scale = randf_range(0.94, 1.06)
	player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	parent.add_child(player)
	player.global_position = pos
	player.finished.connect(player.queue_free)
	player.play()


static func play2d(parent: Node, kind: String, vol_db := 0.0) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var player := AudioStreamPlayer.new()
	player.stream = get_sound(kind)
	player.volume_db = vol_db
	player.pitch_scale = randf_range(0.97, 1.03)
	parent.add_child(player)
	player.finished.connect(player.queue_free)
	player.play()
