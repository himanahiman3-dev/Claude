class_name Mats
extends RefCounted
## Материалы и реальные 2K PBR-текстуры (Albedo, Normal, Roughness, AO) с резервом на процедурные.

static var cache := {}
static var st := {"total": 0, "done": 0, "inited": false}


static func _track(t: Texture2D) -> void:
	st.total += 1
	var fired := [false]
	t.changed.connect(func():
		if not fired[0]:
			fired[0] = true
			st.done += 1)


static func _noise(key: String, seed_: int, freq: float, offs: PackedFloat32Array, cols: PackedColorArray, constant := false, octaves := 4) -> void:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.seed = seed_
	n.frequency = freq
	n.fractal_octaves = octaves
	n.fractal_gain = 0.56
	n.fractal_lacunarity = 2.08
	n.domain_warp_enabled = true
	n.domain_warp_amplitude = 18.0
	n.domain_warp_frequency = freq * 0.7
	var t := NoiseTexture2D.new()
	t.width = 2048
	t.height = 2048
	t.seamless = true
	t.noise = n
	var g := Gradient.new()
	g.offsets = offs
	g.colors = cols
	if constant:
		g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	t.color_ramp = g
	_track(t)
	cache[key] = t


static func _normal(key: String, seed_: int, freq: float, bump: float, octaves := 5) -> void:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.seed = seed_
	n.frequency = freq
	n.fractal_octaves = octaves
	n.fractal_gain = 0.58
	n.fractal_lacunarity = 2.0
	n.domain_warp_enabled = true
	n.domain_warp_amplitude = 12.0
	n.domain_warp_frequency = freq * 0.8
	var t := NoiseTexture2D.new()
	t.width = 2048
	t.height = 2048
	t.seamless = true
	t.noise = n
	t.as_normal_map = true
	t.bump_strength = bump
	_track(t)
	cache[key] = t


static func _rect_wrap(img: Image, x: int, y: int, w: int, h: int, c: Color) -> void:
	var s := img.get_width()
	if x + w <= s:
		img.fill_rect(Rect2i(x, y, w, h), c)
	else:
		img.fill_rect(Rect2i(x, y, s - x, h), c)
		img.fill_rect(Rect2i(0, y, x + w - s, h), c)


static func _bricks() -> void:
	var S := 2048
	var rows := 64
	var cols := 16
	var bw := S / cols
	var bh := S / rows
	var alb := Image.create(S, S, false, Image.FORMAT_RGB8)
	alb.fill(Color(0.58, 0.56, 0.52))
	var hgt := Image.create(S, S, false, Image.FORMAT_RGB8)
	hgt.fill(Color(0.1, 0.1, 0.1))
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for r in rows:
		var off: int = bw / 2 if r % 2 == 1 else 0
		for c in cols:
			var x := c * bw + off
			var tone := rng.randf_range(0.7, 1.15)
			var col := Color(0.52 * tone, 0.2 * tone, 0.13 * tone)
			col = col.lerp(Color(0.5, 0.35, 0.25), rng.randf() * 0.25)
			var y := r * bh + 3
			_rect_wrap(alb, x + 3, y, bw - 6, bh - 6, col)
			var hv := rng.randf_range(0.65, 0.9)
			_rect_wrap(hgt, x + 3, y, bw - 6, bh - 6, Color(hv, hv, hv))
			for k in 3:
				var cx := x + rng.randi_range(6, bw - 20)
				var cy := y + rng.randi_range(2, bh - 10)
				var cw := rng.randi_range(3, 12)
				var ch := rng.randi_range(2, 5)
				var dark := rng.randf() < 0.6
				var cc := col * (0.65 if dark else 1.25)
				cc.a = 1.0
				_rect_wrap(alb, cx, cy, cw, ch, cc)
				var hh := hv * (0.8 if dark else 1.05)
				_rect_wrap(hgt, cx, cy, cw, ch, Color(hh, hh, hh))
	alb.generate_mipmaps()
	hgt.bump_map_to_normal_map(6.0)
	hgt.generate_mipmaps()
	cache["t_brick"] = ImageTexture.create_from_image(alb)
	cache["t_brick_n"] = ImageTexture.create_from_image(hgt)


## Все PBR-карты создаются процедурно при запуске. Никаких скачанных текстур не требуется.
static func init() -> void:
	if st.inited:
		return
	st.inited = true

	# Земля: крупные пятна травы, сухая почва и микрорельеф.
	_noise("t_ground", 3, 0.0038,
		PackedFloat32Array([0.0, 0.28, 0.52, 0.76, 1.0]),
		PackedColorArray([
			Color(0.13, 0.18, 0.09), Color(0.22, 0.27, 0.12),
			Color(0.34, 0.34, 0.18), Color(0.39, 0.34, 0.23),
			Color(0.24, 0.25, 0.16)
		]), false, 6)
	_normal("t_ground_n", 4, 0.035, 3.8, 6)

	# Асфальт: мелкое зерно и широкие тёмные/светлые участки.
	_noise("t_asphalt", 5, 0.052,
		PackedFloat32Array([0.0, 0.38, 0.58, 1.0]),
		PackedColorArray([
			Color(0.055, 0.06, 0.065), Color(0.105, 0.11, 0.115),
			Color(0.16, 0.165, 0.17), Color(0.22, 0.22, 0.215)
		]), false, 5)
	_normal("t_asphalt_n", 15, 0.12, 2.7, 5)
	_noise("t_asphalt_r", 16, 0.08,
		PackedFloat32Array([0.0, 1.0]),
		PackedColorArray([Color(0.62, 0.62, 0.62), Color(0.98, 0.98, 0.98)]), false, 4)

	# Старый бетон: цветовые потёки, поры и нормали.
	_noise("t_concrete", 6, 0.008,
		PackedFloat32Array([0.0, 0.3, 0.58, 1.0]),
		PackedColorArray([
			Color(0.35, 0.36, 0.35), Color(0.52, 0.53, 0.51),
			Color(0.68, 0.67, 0.64), Color(0.79, 0.78, 0.74)
		]), false, 6)
	_normal("t_concrete_n", 7, 0.045, 3.4, 6)
	_noise("t_concrete_r", 17, 0.018,
		PackedFloat32Array([0.0, 1.0]),
		PackedColorArray([Color(0.72, 0.72, 0.72), Color(0.98, 0.98, 0.98)]), false, 4)

	# Дерево и окрашенный/ржавый металл.
	_noise("t_wood", 8, 0.006,
		PackedFloat32Array([0.0, 0.36, 0.62, 1.0]),
		PackedColorArray([
			Color(0.17, 0.095, 0.045), Color(0.30, 0.17, 0.08),
			Color(0.43, 0.27, 0.13), Color(0.54, 0.38, 0.22)
		]), false, 5)
	_normal("t_wood_n", 18, 0.014, 4.2, 5)
	_noise("t_metal", 19, 0.045,
		PackedFloat32Array([0.0, 0.4, 0.68, 1.0]),
		PackedColorArray([
			Color(0.14, 0.15, 0.15), Color(0.24, 0.25, 0.24),
			Color(0.34, 0.34, 0.32), Color(0.43, 0.41, 0.37)
		]), false, 5)
	_normal("t_metal_n", 20, 0.09, 2.1, 5)

	_bricks()

	# Нерегулярный камуфляж ткани. Цветовые пятна достаточно крупные,
	# а частые октавы добавляют волокнистый шум на близкой дистанции.
	_noise("t_camo0", 9, 0.006,
		PackedFloat32Array([0.0, 0.34, 0.57, 0.78, 1.0]),
		PackedColorArray([
			Color(0.025, 0.035, 0.05), Color(0.08, 0.105, 0.14),
			Color(0.15, 0.18, 0.19), Color(0.07, 0.09, 0.08),
			Color(0.025, 0.035, 0.045)
		]), true, 5)
	_noise("t_camo1", 10, 0.0055,
		PackedFloat32Array([0.0, 0.3, 0.53, 0.78, 1.0]),
		PackedColorArray([
			Color(0.09, 0.085, 0.055), Color(0.22, 0.22, 0.13),
			Color(0.34, 0.31, 0.20), Color(0.43, 0.37, 0.22),
			Color(0.13, 0.15, 0.08)
		]), true, 5)


static func loading_progress() -> float:
	if st.total <= 0:
		return 1.0
	return float(st.done) / float(st.total)


static func is_ready() -> bool:
	return st.inited and st.done >= st.total


static func _tri_pbr(key: String, prefix: String, fallback_nrm: Texture2D, tint: Color, scale: float, rough: float, metal: float) -> StandardMaterial3D:
	if cache.has(key):
		return cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_texture = cache.get(prefix)
	m.albedo_color = tint

	var nrm: Texture2D = cache.get(prefix + "_n", fallback_nrm)
	if nrm != null:
		m.normal_enabled = true
		m.normal_texture = nrm
		m.normal_scale = 1.2

	var rgh: Texture2D = cache.get(prefix + "_r", null)
	if rgh != null:
		m.roughness_texture = rgh
		m.roughness = 1.0
	else:
		m.roughness = rough

	var ao: Texture2D = cache.get(prefix + "_ao", null)
	if ao != null:
		m.ao_enabled = true
		m.ao_texture = ao
		m.ao_light_affect = 0.65

	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3(scale, scale, scale)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.metallic = metal
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	cache[key] = m
	return m


## Материалы окружения с трипланарным наложением 2K PBR-текстур.
static func env(kind: String, tint := Color.WHITE) -> StandardMaterial3D:
	init()
	var key := "env_%s_%s" % [kind, tint.to_html()]
	var def_nrm: Texture2D = cache.get("t_concrete_n", null)
	match kind:
		"ground":
			return _tri_pbr(key, "t_ground", def_nrm, tint, 0.35, 0.95, 0.0)
		"asphalt":
			return _tri_pbr(key, "t_asphalt", def_nrm, tint, 0.35, 0.85, 0.0)
		"brick":
			return _tri_pbr(key, "t_brick", def_nrm, tint, 0.4, 0.85, 0.0)
		"wood":
			return _tri_pbr(key, "t_wood", def_nrm, tint, 0.65, 0.7, 0.0)
		"metal":
			return _tri_pbr(key, "t_metal", def_nrm, tint, 0.45, 0.45, 0.65)
		_:
			return _tri_pbr(key, "t_concrete", def_nrm, tint, 0.4, 0.9, 0.0)


static func uniform(team: int) -> StandardMaterial3D:
	init()
	var key := "uniform_%d" % team
	if cache.has(key):
		return cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_texture = cache["t_camo%d" % team]
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(1.0, 1.0, 1.0)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.roughness = 0.96
	cache[key] = m
	return m


static func flat(c: Color, rough := 0.7, metal := 0.0, emissive := false) -> StandardMaterial3D:
	var key := "flat_%s_%s_%s_%s" % [c.to_html(), rough, metal, emissive]
	if cache.has(key):
		return cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	if c.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if emissive:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = 3.0
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cache[key] = m
	return m
