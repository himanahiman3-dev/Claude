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
	var s := PackedFloat32Array()
	s.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var low := 0.0
	for i in n:
		var t := float(i) / RATE
		var noise := rng.randf() * 2.0 - 1.0
		low += (noise - low) * lp
		var env := exp(-t * decay)
		var v := (low * 1.2 + noise * 0.35 * exp(-t * decay * 4.0)) * env
		v += sin(TAU * thump_hz * t) * exp(-t * 35.0) * thump
		s[i] = v
	return _wav(s)


static func _tick(len_s: float, hz: float, decay: float, vol: float) -> AudioStreamWAV:
	var n := int(len_s * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / RATE
		s[i] = sin(TAU * hz * t) * exp(-t * decay) * vol
	return _wav(s)


static func _step() -> AudioStreamWAV:
	var n := int(0.12 * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var low := 0.0
	for i in n:
		var t := float(i) / RATE
		low += ((rng.randf() * 2.0 - 1.0) - low) * 0.18
		s[i] = low * exp(-t * 40.0) * 0.9
	return _wav(s)


static func get_sound(kind: String) -> AudioStreamWAV:
	if cache.has(kind):
		return cache[kind]
	var w: AudioStreamWAV
	match kind:
		"rifle":
			w = _shot(0.45, 11.0, 0.35, 90.0, 0.9, 1)
		"m4":
			w = _shot(0.4, 13.0, 0.45, 110.0, 0.8, 2)
		"shotgun":
			w = _shot(0.7, 7.0, 0.22, 70.0, 1.2, 3)
		"pistol":
			w = _shot(0.3, 18.0, 0.55, 140.0, 0.6, 4)
		"hit":
			w = _tick(0.07, 1900.0, 60.0, 0.6)
		"headshot":
			w = _tick(0.12, 2600.0, 40.0, 0.7)
		"click":
			w = _tick(0.04, 900.0, 120.0, 0.5)
		"step":
			w = _step()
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
	p.pitch_scale = randf_range(0.93, 1.07)
	p.finished.connect(p.queue_free)
	parent.add_child(p)
	p.global_position = pos
	p.play()


static func play2d(parent: Node, kind: String, vol_db := 0.0) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = get_sound(kind)
	p.volume_db = vol_db
	p.pitch_scale = randf_range(0.97, 1.03)
	p.finished.connect(p.queue_free)
	parent.add_child(p)
	p.play()
