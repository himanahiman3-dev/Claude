class_name MapBuilder
extends RefCounted
## Процедурная карта 200x200 м: город, склады, контейнерные площадки, дороги, деревья.

const HALF := 100.0
const WALL_H := 3.4
const T := 0.3

var root: Node3D
var rng := RandomNumberGenerator.new()
var pois: Array[Vector3] = []
var occupied: Array[Rect2] = []
var blue_spawns: Array[Vector3] = []
var red_spawns: Array[Vector3] = []


func build(parent: Node3D) -> void:
	root = parent
	rng.seed = 20240601
	_ground()
	_roads()
	_perimeter()
	_bases()
	_plaza()
	var xs := [-60.0, -20.0, 20.0, 60.0]
	var zs := [-55.0, -22.0, 22.0, 55.0]
	var idx := 0
	for x in xs:
		for z in zs:
			idx += 1
			if absf(x) < 25 and absf(z) < 25 and idx == 6:
				continue
			var kind := rng.randi() % 10
			var cx: float = x + rng.randf_range(-4, 4)
			var cz: float = z + rng.randf_range(-3, 3)
			if kind < 7:
				var w := rng.randf_range(11, 18)
				var d := rng.randf_range(9, 13)
				_house(cx, cz, w, d)
			elif kind < 9:
				_yard(cx, cz)
			else:
				_warehouse(cx, cz)
	_scatter()
	_trees()


# ------------------------------------------------------------ примитивы
func _solid(size: Vector3, pos: Vector3, mat: Material, collide := true, shadow := true) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = 1
	b.collision_mask = 0
	b.position = pos
	var mi := MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = size
	mi.mesh = m
	mi.material_override = mat
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b.add_child(mi)
	if collide:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = size
		cs.shape = bs
		b.add_child(cs)
	root.add_child(b)
	return b


func _free_mesh(size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = size
	mi.mesh = m
	mi.position = pos
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)


func _occupy(cx: float, cz: float, w: float, d: float, margin := 1.5) -> void:
	occupied.append(Rect2(cx - w * 0.5 - margin, cz - d * 0.5 - margin, w + margin * 2.0, d + margin * 2.0))


func _is_free(cx: float, cz: float, w: float, d: float) -> bool:
	var r := Rect2(cx - w * 0.5, cz - d * 0.5, w, d)
	for o in occupied:
		if o.intersects(r):
			return false
	return true


# ------------------------------------------------------------ земля и дороги
func _ground() -> void:
	_solid(Vector3(HALF * 2 + 40, 4, HALF * 2 + 40), Vector3(0, -2, 0), Mats.env("ground"), true, false)


func _roads() -> void:
	var asp := Mats.env("asphalt")
	var line := Mats.flat(Color(0.85, 0.82, 0.6), 0.8)
	# главные дороги
	_free_mesh(Vector3(9, 0.04, HALF * 2), Vector3(0, 0.02, 0), asp)
	_free_mesh(Vector3(HALF * 2, 0.04, 9), Vector3(0, 0.025, 0), asp)
	_free_mesh(Vector3(7, 0.04, HALF * 2), Vector3(-40, 0.02, 0), asp)
	_free_mesh(Vector3(7, 0.04, HALF * 2), Vector3(40, 0.02, 0), asp)
	_free_mesh(Vector3(HALF * 2, 0.04, 7), Vector3(0, 0.022, -38.5), asp)
	_free_mesh(Vector3(HALF * 2, 0.04, 7), Vector3(0, 0.022, 38.5), asp)
	for i in range(-48, 49, 4):
		_free_mesh(Vector3(0.2, 0.01, 2.0), Vector3(0, 0.05, i * 2.0 if absf(i * 2.0) < 98 else 0), line)
	for i in range(-24, 25):
		var xx := i * 4.0
		if absf(xx) > 5.0:
			_free_mesh(Vector3(2.0, 0.01, 0.2), Vector3(xx, 0.055, 0), line)


func _perimeter() -> void:
	var c := Mats.env("concrete", Color(0.7, 0.7, 0.68))
	var h := 5.0
	_solid(Vector3(HALF * 2 + 4, h, 2), Vector3(0, h / 2, HALF + 1), c)
	_solid(Vector3(HALF * 2 + 4, h, 2), Vector3(0, h / 2, -HALF - 1), c)
	_solid(Vector3(2, h, HALF * 2 + 4), Vector3(HALF + 1, h / 2, 0), c)
	_solid(Vector3(2, h, HALF * 2 + 4), Vector3(-HALF - 1, h / 2, 0), c)
	# невидимый потолок, чтобы не вылетать
	var lid := StaticBody3D.new()
	lid.collision_layer = 1
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(HALF * 2 + 4, 1, HALF * 2 + 4)
	cs.shape = bs
	lid.add_child(cs)
	lid.position = Vector3(0, 40, 0)
	root.add_child(lid)


# ------------------------------------------------------------ стены с проёмами
## Стена вдоль оси. axis: 0 = вдоль X, 1 = вдоль Z. start — координата начала вдоль оси, fixed — по другой оси.
## openings: [центр_вдоль_стены, ширина, "door"|"window"]
func _wall(axis: int, start: float, length: float, fixed: float, openings: Array, mat: Material, h := WALL_H, th := T) -> void:
	openings.sort_custom(func(a, b): return a[0] < b[0])
	var cursor := 0.0
	for o in openings:
		var c: float = o[0]
		var w: float = o[1]
		var kind: String = o[2]
		var a := c - w * 0.5
		var b := c + w * 0.5
		if a > cursor:
			_wpiece(axis, start, cursor, a, 0.0, h, fixed, mat, th)
		if kind == "door":
			_wpiece(axis, start, a, b, 2.4, h, fixed, mat, th)
		else:
			_wpiece(axis, start, a, b, 0.0, 0.95, fixed, mat, th)
			_wpiece(axis, start, a, b, 2.3, h, fixed, mat, th)
		cursor = b
	if cursor < length:
		_wpiece(axis, start, cursor, length, 0.0, h, fixed, mat, th)


func _wpiece(axis: int, start: float, s0: float, s1: float, y0: float, y1: float, fixed: float, mat: Material, th: float) -> void:
	if s1 - s0 < 0.02 or y1 - y0 < 0.02:
		return
	var mid := start + (s0 + s1) * 0.5
	var ln := s1 - s0
	var hh := y1 - y0
	if axis == 0:
		_solid(Vector3(ln, hh, th), Vector3(mid, y0 + hh * 0.5, fixed), mat)
	else:
		_solid(Vector3(th, hh, ln), Vector3(fixed, y0 + hh * 0.5, mid), mat)


func _wall_mat() -> Material:
	var r := rng.randi() % 5
	match r:
		0, 1:
			return Mats.env("brick")
		2:
			return Mats.env("brick", Color(1.0, 0.85, 0.7))
		3:
			return Mats.env("concrete", Color(0.95, 0.88, 0.7))
		_:
			return Mats.env("concrete", Color(0.8, 0.85, 0.8))


func _openings(length: float, doors: int, windows: int, margin := 1.6) -> Array:
	var res: Array = []
	var slots := int(length / 3.4)
	if slots <= 0:
		return res
	var used: Array[int] = []
	var want := doors + windows
	var tries := 0
	while res.size() < want and tries < 40:
		tries += 1
		var s := rng.randi_range(0, maxi(slots - 1, 0))
		if s in used:
			continue
		used.append(s)
		var c := margin + (length - margin * 2.0) * (float(s) + 0.5) / float(slots)
		var is_door := res.filter(func(o): return o[2] == "door").size() < doors
		res.append([c, 2.2 if is_door else 1.7, "door" if is_door else "window"])
	return res


func _house(cx: float, cz: float, w: float, d: float) -> void:
	if not _is_free(cx, cz, w, d):
		return
	_occupy(cx, cz, w, d)
	var mat := _wall_mat()
	var x0 := cx - w * 0.5
	var z0 := cz - d * 0.5
	_wall(0, x0, w, z0, _openings(w, 1, 2), mat)          # север
	_wall(0, x0, w, z0 + d, _openings(w, 1, 2), mat)      # юг
	_wall(1, z0, d, x0, _openings(d, rng.randi() % 2, 2), mat)  # запад
	_wall(1, z0, d, x0 + w, _openings(d, rng.randi() % 2, 2), mat)  # восток
	# внутренние перегородки
	var inner := Mats.env("concrete", Color(0.9, 0.88, 0.82))
	if w > 12.5:
		var px := rng.randf_range(w * 0.35, w * 0.65)
		_wall(1, z0, d, x0 + px, [[d * rng.randf_range(0.3, 0.7), 1.8, "door"]], inner, WALL_H, 0.2)
	if d > 10.5 and rng.randf() < 0.6:
		var pz := rng.randf_range(d * 0.4, d * 0.6)
		_wall(0, x0, w * 0.5, z0 + pz, [[w * 0.25, 1.8, "door"]], inner, WALL_H, 0.2)
	# крыша
	var roof := Mats.env("concrete", Color(0.35, 0.33, 0.32))
	_solid(Vector3(w + 0.8, 0.3, d + 0.8), Vector3(cx, WALL_H + 0.15, cz), roof)
	_solid(Vector3(w + 0.8, 0.5, 0.2), Vector3(cx, WALL_H + 0.55, z0 - 0.3), roof, false)
	_solid(Vector3(w + 0.8, 0.5, 0.2), Vector3(cx, WALL_H + 0.55, z0 + d + 0.3), roof, false)
	# свет и мебель
	_light(Vector3(cx - w * 0.25, WALL_H - 0.4, cz), 11.0, 1.4)
	_light(Vector3(cx + w * 0.25, WALL_H - 0.4, cz), 11.0, 1.4)
	var wood := Mats.env("wood")
	for i in rng.randi_range(2, 4):
		var fx := cx + rng.randf_range(-w * 0.35, w * 0.35)
		var fz := cz + rng.randf_range(-d * 0.3, d * 0.3)
		if rng.randf() < 0.5:
			_solid(Vector3(1.6, 0.8, 0.9), Vector3(fx, 0.4, fz), wood)
		else:
			_solid(Vector3(1.0, 1.0, 1.0), Vector3(fx, 0.5, fz), wood)
	pois.append(Vector3(cx, 0.2, z0 - 3.0))
	pois.append(Vector3(cx, 0.2, z0 + d + 3.0))
	pois.append(Vector3(cx, 0.2, cz))


func _light(pos: Vector3, rng_m: float, energy: float) -> void:
	var l := OmniLight3D.new()
	l.position = pos
	l.omni_range = rng_m
	l.light_energy = energy
	l.light_color = Color(1.0, 0.9, 0.72)
	l.shadow_enabled = false
	root.add_child(l)
	var lamp := Mats.flat(Color(1, 0.92, 0.75), 0.4, 0.0, true)
	_free_mesh(Vector3(0.7, 0.06, 0.25), pos + Vector3(0, 0.35, 0), lamp)


func _warehouse(cx: float, cz: float) -> void:
	var w := 26.0
	var d := 16.0
	if not _is_free(cx, cz, w, d):
		return
	_occupy(cx, cz, w, d)
	var mat := Mats.env("metal", Color(0.55, 0.6, 0.62))
	var x0 := cx - w * 0.5
	var z0 := cz - d * 0.5
	var h := 5.5
	_wall(0, x0, w, z0, [[w * 0.3, 4.5, "door"], [w * 0.75, 4.5, "door"]], mat, h)
	_wall(0, x0, w, z0 + d, [[w * 0.5, 4.5, "door"]], mat, h)
	_wall(1, z0, d, x0, [[d * 0.5, 3.0, "door"]], mat, h)
	_wall(1, z0, d, x0 + w, [[d * 0.4, 3.0, "door"], [d * 0.8, 1.8, "window"]], mat, h)
	_solid(Vector3(w + 0.6, 0.3, d + 0.6), Vector3(cx, h + 0.15, cz), Mats.env("metal", Color(0.3, 0.32, 0.34)))
	for i in 3:
		_light(Vector3(cx - w * 0.3 + i * w * 0.3, h - 0.5, cz), 13.0, 1.6)
	var crate := Mats.env("wood", Color(0.9, 0.8, 0.7))
	for i in rng.randi_range(6, 10):
		var s := rng.randf_range(1.0, 1.9)
		_solid(Vector3(s, s, s), Vector3(cx + rng.randf_range(-w * 0.4, w * 0.4), s * 0.5, cz + rng.randf_range(-d * 0.35, d * 0.35)), crate)
	for i in 2:
		var sh := _solid(Vector3(0.6, 2.2, 5.0), Vector3(cx - 6.0 + i * 12.0, 1.1, cz + 2.0), Mats.env("metal", Color(0.3, 0.38, 0.55)))
		sh.rotation.y = 0.0
	pois.append(Vector3(cx, 0.2, z0 - 3.5))
	pois.append(Vector3(cx, 0.2, cz))


func _yard(cx: float, cz: float) -> void:
	if not _is_free(cx, cz, 20, 20):
		return
	_occupy(cx, cz, 20, 20)
	var cols := [Color(0.7, 0.15, 0.1), Color(0.1, 0.3, 0.6), Color(0.15, 0.45, 0.25), Color(0.75, 0.55, 0.1), Color(0.5, 0.5, 0.5)]
	for i in rng.randi_range(4, 7):
		var px := cx + rng.randf_range(-7, 7)
		var pz := cz + rng.randf_range(-7, 7)
		var c: Color = cols[rng.randi() % cols.size()]
		var rot := rng.randi() % 2 == 0
		var dim := Vector3(6.0, 2.6, 2.4) if rot else Vector3(2.4, 2.6, 6.0)
		_solid(dim, Vector3(px, 1.3, pz), Mats.env("metal", c))
		if rng.randf() < 0.3:
			_solid(Vector3(dim.x, 2.6, dim.z), Vector3(px, 3.9, pz), Mats.env("metal", cols[rng.randi() % cols.size()]))
		for k in 5:
			var off := (-dim.z * 0.4 + k * dim.z * 0.2) if not rot else (-dim.x * 0.4 + k * dim.x * 0.2)
			if rot:
				_free_mesh(Vector3(0.08, 2.6, dim.z + 0.1), Vector3(px + off, 1.3, pz), Mats.flat(Color(0, 0, 0, 1), 0.9))
	pois.append(Vector3(cx, 0.2, cz + 10.5))
	pois.append(Vector3(cx + 10.5, 0.2, cz))


func _plaza() -> void:
	# центральная площадь: монумент и укрытия
	var c := Mats.env("concrete", Color(0.75, 0.75, 0.72))
	_solid(Vector3(8, 0.4, 8), Vector3(0, 0.2, 0), c)
	_solid(Vector3(3, 6, 3), Vector3(0, 3.0, 0), Mats.env("brick", Color(0.9, 0.8, 0.75)))
	_solid(Vector3(4, 0.5, 4), Vector3(0, 6.25, 0), c)
	_occupy(0, 0, 14, 14, 2.0)
	for a in 8:
		var ang := a * TAU / 8.0
		var p := Vector3(cos(ang) * 11.0, 0, sin(ang) * 11.0)
		var barrier := _solid(Vector3(3.2, 1.1, 0.6), p + Vector3(0, 0.55, 0), c)
		barrier.rotation.y = -ang + PI * 0.5
	pois.append(Vector3(0, 0.2, 14))
	pois.append(Vector3(0, 0.2, -14))
	pois.append(Vector3(14, 0.2, 0))
	pois.append(Vector3(-14, 0.2, 0))


func _bases() -> void:
	# базы команд: стены-мешки и контейнеры, пустые для спауна
	for team in 2:
		var sz := 1.0 if team == 0 else -1.0
		var zb := 88.0 * sz
		var c := Mats.env("concrete", Color(0.65, 0.68, 0.65))
		for i in 6:
			var x := -24.0 + i * 9.6
			_solid(Vector3(4.0, 1.2, 0.7), Vector3(x, 0.6, zb - 7.0 * sz), c)
		_solid(Vector3(14, 3.0, 0.5), Vector3(-24, 1.5, zb + 8.0 * sz), c)
		_solid(Vector3(14, 3.0, 0.5), Vector3(24, 1.5, zb + 8.0 * sz), c)
		for i in 4:
			var cont_c := Color(0.2, 0.3, 0.5) if team == 0 else Color(0.5, 0.2, 0.15)
			var px := -32.0 + i * 21.0
			_solid(Vector3(6.0, 2.6, 2.4), Vector3(px, 1.3, zb + 3.0 * sz), Mats.env("metal", cont_c))
		_occupy(0, zb, 80, 22, 0.5)
		for i in 5:
			var sp := Vector3(-8.0 + i * 4.0, 0.15, zb - 2.0 * sz)
			if team == 0:
				blue_spawns.append(sp)
			else:
				red_spawns.append(sp)
		pois.append(Vector3(0, 0.2, 62.0 * sz))


# ------------------------------------------------------------ укрытия и декор
func _scatter() -> void:
	var cols := [Color(0.75, 0.75, 0.8), Color(0.6, 0.12, 0.1), Color(0.15, 0.25, 0.5), Color(0.8, 0.8, 0.75), Color(0.15, 0.15, 0.17), Color(0.3, 0.45, 0.3)]
	var made := 0
	var tries := 0
	while made < 90 and tries < 800:
		tries += 1
		var x := rng.randf_range(-92, 92)
		var z := rng.randf_range(-92, 92)
		var kind := rng.randi() % 4
		var dims := Vector2(5.0, 2.4) if kind == 0 else Vector2(2.0, 2.0)
		if absf(z) > 80 and absf(x) < 30:
			continue
		if not _is_free(x, z, dims.x + 2, dims.y + 2):
			continue
		if kind == 0:
			_car(x, z, cols[rng.randi() % cols.size()], rng.randf() * TAU)
		elif kind == 1:
			var s := rng.randf_range(1.0, 1.6)
			_solid(Vector3(s, s, s), Vector3(x, s * 0.5, z), Mats.env("wood", Color(0.95, 0.85, 0.7)))
			if rng.randf() < 0.5:
				_solid(Vector3(s, s, s), Vector3(x + s + 0.05, s * 0.5, z), Mats.env("wood", Color(0.95, 0.85, 0.7)))
		elif kind == 2:
			var br := _solid(Vector3(3.0, 1.0, 0.7), Vector3(x, 0.5, z), Mats.env("concrete", Color(0.85, 0.85, 0.82)))
			br.rotation.y = rng.randf() * PI
		else:
			var barrel := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.4
			cm.bottom_radius = 0.4
			cm.height = 1.0
			barrel.mesh = cm
			barrel.material_override = Mats.flat(cols[rng.randi() % cols.size()], 0.45, 0.6)
			var sb := StaticBody3D.new()
			sb.collision_layer = 1
			sb.position = Vector3(x, 0.5, z)
			sb.add_child(barrel)
			var cs := CollisionShape3D.new()
			var sh := CylinderShape3D.new()
			sh.radius = 0.4
			sh.height = 1.0
			cs.shape = sh
			sb.add_child(cs)
			root.add_child(sb)
		occupied.append(Rect2(x - dims.x * 0.5 - 0.5, z - dims.y * 0.5 - 0.5, dims.x + 1.0, dims.y + 1.0))
		made += 1
		if made % 6 == 0:
			pois.append(Vector3(x, 0.2, z))


func _car(x: float, z: float, col: Color, rot: float) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.position = Vector3(x, 0, z)
	body.rotation.y = rot
	var paint := Mats.flat(col, 0.3, 0.6)
	var glass := Mats.flat(Color(0.05, 0.08, 0.1), 0.05, 0.8)
	var tire := Mats.flat(Color(0.03, 0.03, 0.03), 0.9)
	Util.box(body, Vector3(4.4, 0.7, 1.9), Vector3(0, 0.65, 0), paint)
	Util.box(body, Vector3(2.4, 0.65, 1.7), Vector3(-0.2, 1.3, 0), glass)
	Util.box(body, Vector3(2.2, 0.08, 1.75), Vector3(-0.2, 1.65, 0), paint)
	for sx in [-1.4, 1.4]:
		for sz in [-0.9, 0.9]:
			var wh := Util.cyl(body, 0.35, 0.25, Vector3(sx, 0.35, sz), tire, 1, false, 14)
			wh.rotation_degrees.x = 90
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(4.4, 1.6, 1.9)
	cs.shape = bs
	cs.position.y = 0.8
	body.add_child(cs)
	root.add_child(body)


func _trees() -> void:
	var trunk := Mats.flat(Color(0.22, 0.14, 0.08), 0.95)
	var leaf_a := Mats.flat(Color(0.12, 0.3, 0.1), 0.9)
	var leaf_b := Mats.flat(Color(0.2, 0.36, 0.12), 0.9)
	var made := 0
	var tries := 0
	while made < 70 and tries < 600:
		tries += 1
		var x := rng.randf_range(-96, 96)
		var z := rng.randf_range(-96, 96)
		if absf(z) > 78 and absf(x) < 34:
			continue
		if absf(x) < 5.5 or absf(z) < 5.5 or absf(absf(x) - 40) < 4.5 or absf(absf(z) - 38.5) < 4.5:
			continue
		if not _is_free(x, z, 3, 3):
			continue
		var h := rng.randf_range(4.0, 6.5)
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		sb.position = Vector3(x, 0, z)
		Util.cyl(sb, 0.22, h, Vector3(0, h * 0.5, 0), trunk, 1, false, 8)
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = 0.25
		sh.height = h
		cs.shape = sh
		cs.position.y = h * 0.5
		sb.add_child(cs)
		for k in 3:
			var r := rng.randf_range(1.6, 2.4) - k * 0.3
			var mi := Util.sphere(sb, r, Vector3(rng.randf_range(-0.6, 0.6), h + 0.2 + k * 1.0, rng.randf_range(-0.6, 0.6)), leaf_a if k % 2 == 0 else leaf_b, 1, false, 12)
			mi.scale = Vector3(1, 0.85, 1)
		root.add_child(sb)
		occupied.append(Rect2(x - 2, z - 2, 4, 4))
		made += 1
