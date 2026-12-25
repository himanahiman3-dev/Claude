class_name Sfx
extends RefCounted
## Процедурные звуки (никаких внешних файлов).

static var cache := {}
const RATE := 22050


static func _wav(s: PackedFloat32Array) -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	var d := PackedByteArray()
	d.resize(s.size() * 2)
	for i in s.size():
		d.encode_s16(i * 2, int(clampf(s[i], -1.0, 1.0) * 30000.0))
	w.data = d
	return w


static func _shot(len_s: float, decay: float, lp: float, thump_hz: float, thump: float, seed_: int) -> AudioStreamWAV:
	var n := int(len_s * RATE)
	var samples := PackedFloat32Array()
	samples.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var low := 0.0
	var mid := 0.0
	for i in n:
		var t := float(i) / float(RATE)
		var noise := rng.randf() * 2.0 - 1.0
		low += (noise - low) * lp
		mid += (noise - mid) * 0.72
		var body_env := exp(-t * decay)
		var crack_env := exp(-t * 115.0)
		var body := low * 1.05 * body_env
		var crack := (noise - mid * 0.72) * 0.62 * crack_env
		var mechanical := sin(TAU * (thump_hz * 0.43) * t) * exp(-t * 21.0) * thump * 0.28
		var bass := sin(TAU * thump_hz * t) * exp(-t * 34.0) * thump
		var early_reflection := 0.0
		if t > 0.075:
			var rt := t - 0.075
			early_reflection = sin(TAU * (thump_hz * 0.72) * rt) * exp(-rt * 17.0) * 0.12
		samples[i] = body + crack + mechanical + bass + early_reflection
	return _wav(samples)


static func _mechanical(len_s: float, seed_: int, bright := 0.5) -> AudioStreamWAV:
	var n := int(len_s * RATE)
	var samples := PackedFloat32Array()
	samples.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var click_times := PackedFloat32Array()
	for click in 4:
		click_times.append(0.018 + float(click) * 0.047 + rng.randf_range(-0.004, 0.004))
	for i in n:
		var t := float(i) / float(RATE)
		var v := 0.0
		for click in 4:
			var age := t - click_times[click]
			if age >= 0.0:
				var freq := 680.0 + float(click) * 190.0 + bright * 900.0
				v += sin(TAU * freq * age) * exp(-age * (78.0 + bright * 35.0)) * (0.27 - float(click) * 0.035)
				v += (rng.randf() * 2.0 - 1.0) * exp(-age * 115.0) * 0.035
		samples[i] = v
	return _wav(samples)


static func _impact(len_s: float, seed_: int, metallic := false) -> AudioStreamWAV:
	var n := int(len_s * RATE)
	var samples := PackedFloat32Array()
	samples.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var low := 0.0
	for i in n:
		var t := float(i) / float(RATE)
		var noise := rng.randf() * 2.0 - 1.0
		low += (noise - low) * (0.18 if metallic else 0.42)
		var ring := sin(TAU * (1450.0 if metallic else 170.0) * t) * exp(-t * (10.0 if metallic else 48.0))
		samples[i] = (low * 0.42 + ring * (0.42 if metallic else 0.55)) * exp(-t * (5.0 if metallic else 17.0))
	return _wav(samples)


static func _tick(len_s: float, hz: float, decay: float, vol: float) -> AudioStreamWAV:
	var n := int(len_s * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / RATE
		s[i] = sin(TAU * hz * t) * exp(-t * decay) * vol
	return _wav(s)


static func _step(seed_: int = 77) -> AudioStreamWAV:
	var n := int(0.17 * RATE)
	var samples := PackedFloat32Array()
	samples.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var low := 0.0
	for i in n:
		var t := float(i) / float(RATE)
		var noise := rng.randf() * 2.0 - 1.0
		low += (noise - low) * 0.14
		var thud := sin(TAU * 72.0 * t) * exp(-t * 32.0) * 0.38
		var grit := (noise - low) * exp(-t * 36.0) * 0.22
		var cloth := sin(TAU * 310.0 * t) * exp(-t * 54.0) * 0.08
		samples[i] = low * exp(-t * 28.0) * 0.72 + thud + grit + cloth
	return _wav(samples)


static func _wind() -> AudioStreamWAV:
	var duration := 4.0
	var n := int(duration * RATE)
	var samples := PackedFloat32Array()
	samples.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261225
	var phases: Array[float] = []
	for tone in 18:
		phases.append(rng.randf_range(0.0, TAU))
	for i in n:
		var t := float(i) / float(RATE)
		var value := 0.0
		for tone in 18:
			var freq := 21.0 + float(tone) * 17.25
			var amp := 0.016 / (1.0 + float(tone) * 0.16)
			value += sin(TAU * freq * t + phases[tone]) * amp
		var swell := 0.78 + 0.22 * sin(TAU * 0.5 * t + 0.8)
		var distant_low := sin(TAU * 43.0 * t + 0.3) * 0.018 + sin(TAU * 57.0 * t + 1.7) * 0.012
		samples[i] = (value * swell + distant_low) * 0.62
	var wav := _wav(samples)
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = n
	return wav


static func get_sound(kind: String) -> AudioStreamWAV:
	if kind == "step":
		var variant := randi() % 4
		var step_key := "step_%d" % variant
		if not cache.has(step_key):
			cache[step_key] = _step(77 + variant * 53)
		return cache[step_key]
	if cache.has(kind):
		return cache[kind]
	var w: AudioStreamWAV
	match kind:
		"rifle":
			w = _shot(0.62, 8.5, 0.28, 78.0, 1.0, 1)
		"m4":
			w = _shot(0.54, 10.5, 0.38, 105.0, 0.84, 2)
		"shotgun":
			w = _shot(0.82, 6.2, 0.19, 62.0, 1.28, 3)
		"pistol":
			w = _shot(0.38, 15.0, 0.51, 132.0, 0.64, 4)
		"reload_start":
			w = _mechanical(0.25, 15, 0.28)
		"reload_finish":
			w = _mechanical(0.21, 29, 0.78)
		"hit":
			w = _impact(0.12, 41, false)
		"headshot":
			w = _impact(0.20, 56, false)
		"concrete_impact":
			w = _impact(0.31, 71, false)
		"metal_impact":
			w = _impact(0.48, 87, true)
		"flesh_impact":
			w = _impact(0.16, 98, false)
		"click":
			w = _mechanical(0.085, 103, 0.85)
		"radio":
			w = _tick(0.12, 1450.0, 26.0, 0.24)
		"wind":
			w = _wind()
		_:
			w = _tick(0.05, 1000.0, 80.0, 0.4)
	cache[kind] = w
	return w


static func play3d(parent: Node, kind: String, pos: Vector3, vol_db := 0.0, max_dist := 160.0, unit := 14.0) -> void:
	var p := AudioStreamPlayer3D.new()
	p.stream = get_sound(kind)
	p.volume_db = vol_db
	p.max_distance = max_dist
	p.unit_size = unit
	p.pitch_scale = randf_range(0.91, 1.09)
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	p.finished.connect(p.queue_free)
	parent.add_child(p)
	p.global_position = pos
	p.play()


static func start_ambient(parent: Node, kind: String = "wind", vol_db: float = -34.0) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = "ProceduralAmbient_" + kind
	player.stream = get_sound(kind)
	player.volume_db = vol_db
	parent.add_child(player)
	player.play()
	return player


static func play2d(parent: Node, kind: String, vol_db := 0.0) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = get_sound(kind)
	p.volume_db = vol_db
	p.pitch_scale = randf_range(0.97, 1.03)
	p.finished.connect(p.queue_free)
	parent.add_child(p)
	p.play()
