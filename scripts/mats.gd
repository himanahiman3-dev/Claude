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


## Автопоиск файлов Poly Haven (_diff_, _nor_, _rough_, _ao_) в папке.
static func _load_pbr_folder(prefix: String, folder: String) -> bool:
	var dir := DirAccess.open(folder)
	if dir == null:
		return false
	var found_diff := false
	dir.list_dir_begin()
	var fn := dir.get_next()
	while fn != "":
		if not dir.current_is_dir() and not fn.ends_with(".import") and not fn.ends_with(".md5"):
			var low := fn.to_lower()
			var full := folder.path_join(fn)
			if ("_diff_" in low or "_col_" in low or "_albedo" in low) and ResourceLoader.exists(full):
				cache[prefix] = load(full)
				found_diff = true
			elif ("_nor_gl_" in low or "_nor_" in low or "_normal" in low) and ResourceLoader.exists(full):
				cache[prefix + "_n"] = load(full)
			elif ("_rough_" in low or "_roughness" in low) and ResourceLoader.exists(full):
				cache[prefix + "_r"] = load(full)
			elif ("_ao_" in low or "_ambient" in low) and ResourceLoader.exists(full):
				cache[prefix + "_ao"] = load(full)
		fn = dir.get_next()
	dir.list_dir_end()
	return found_diff


static func init() -> void:
	if st.inited:
		return
	st.inited = true

	# 1. Пробуем загрузить скачанные фотореалистичные 2K PBR-текстуры из папок
	var has_ground := _load_pbr_folder("t_ground", "res://textures/grass") or _load_pbr_folder("t_ground", "res://textures/soil")
	var has_asphalt := _load_pbr_folder("t_asphalt", "res://textures/asphalt")
	var has_concrete := _load_pbr_folder("t_concrete", "res://textures/concrete") or _load_pbr_folder("t_concrete", "res://textures/walls")
	var has_brick := _load_pbr_folder("t_brick", "res://textures/brick")
	var has_wood := _load_pbr_folder("t_wood", "res://textures/wood")
	var has_metal := _load_pbr_folder("t_metal", "res://textures/metal")

	# 2. Если какой-то папки ещё нет — генерируем процедурную текстуру как запасной вариант
	if not has_ground:
		_noise("t_ground", 3, 0.0035,
			PackedFloat32Array([0.0, 0.35, 0.6, 1.0]),
			PackedColorArray([Color(0.2, 0.26, 0.1), Color(0.3, 0.34, 0.14), Color(0.42, 0.37, 0.2), Color(0.35, 0.28, 0.16)]), false, 5)
		_normal("t_ground_n", 4, 0.02, 5.0)
	if not has_asphalt:
		_noise("t_asphalt", 5, 0.03,
			PackedFloat32Array([0.0, 0.5, 1.0]),
			PackedColorArray([Color(0.1, 0.1, 0.11), Color(0.17, 0.17, 0.18), Color(0.24, 0.24, 0.25)]), false, 5)
	if not has_concrete:
		_noise("t_concrete", 6, 0.006,
			PackedFloat32Array([0.0, 0.5, 1.0]),
			PackedColorArray([Color(0.55, 0.55, 0.53), Color(0.72, 0.72, 0.7), Color(0.85, 0.84, 0.82)]), false, 5)
		_normal("t_concrete_n", 7, 0.03, 3.0)
	if not has_wood:
		_noise("t_wood", 8, 0.004,
			PackedFloat32Array([0.0, 0.5, 1.0]),
			PackedColorArray([Color(0.28, 0.17, 0.08), Color(0.42, 0.27, 0.13), Color(0.5, 0.34, 0.18)]), false, 4)
	if not has_brick:
		_bricks()
	if not has_metal:
		cache["t_metal"] = cache.get("t_concrete")
		cache["t_metal_n"] = cache.get("t_concrete_n")

	_noise("t_camo0", 9, 0.0035,
		PackedFloat32Array([0.0, 0.38, 0.62]),
		PackedColorArray([Color(0.06, 0.08, 0.13), Color(0.13, 0.17, 0.25), Color(0.04, 0.05, 0.08)]), true, 3)
	_noise("t_camo1", 10, 0.0035,
		PackedFloat32Array([0.0, 0.38, 0.62]),
		PackedColorArray([Color(0.36, 0.31, 0.2), Color(0.25, 0.29, 0.17), Color(0.15, 0.14, 0.09)]), true, 3)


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
	m.roughness = 0.95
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
