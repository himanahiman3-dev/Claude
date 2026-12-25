class_name Soldier
extends CharacterBody3D
## Базовый класс бойца: геометрия, форма и экипировка создаются процедурно в GDScript.

signal died(victim: Soldier, killer: Soldier, weapon: String, head: bool)

const GRAV := 22.0
const CROUCH_DROP := 0.37

var game: Node3D
var team := 0
var health := 100.0
var alive := true
var callsign := "BOT"
var is_player := false
var weapons: Array[String] = []
var cur := 0
var ammo := {}
var reserve := {}
var reloading := false
var reload_t := 0.0
var fire_cd := 0.0
var crouch_t := 0.0
var want_crouch := false
var yaw := 0.0
var pitch := 0.0
var kills := 0
var frozen := false
var model: Node3D
var parts := {}
var weapon_node: Node3D
var weapon_rest_position := Vector3.ZERO
var weapon_rest_rotation := Vector3.ZERO
var weapon_kick := 0.0
var weapon_kick_side := 0.0
var muzzle: Node3D
var flash_root: Node3D
var flash_t := 0.0
var model_layer := 1
var phase := 0.0
var speed_h := 0.0
var cap: CollisionShape3D
var cap_shape: CapsuleShape3D
var step_t := 0.0
var shots_fired := 0
var skin_col := Color(0.8, 0.6, 0.45)
var dmg_mul := 1.0        # множитель урона стрелка (у ботов < 1)
var head_cap := 99.0      # потолок множителя хедшота (у ботов ограничен)

var head_hit_lock_t := 0.0


func init_soldier(t: int, wlist: Array, p: bool) -> void:
	team = t
	is_player = p
	for w in wlist:
		var id := str(w)
		weapons.append(id)
		ammo[id] = int(Weapons.DATA[id]["mag"])
		reserve[id] = int(Weapons.DATA[id]["reserve"]) if p else 999
	collision_layer = 2
	collision_mask = 1
	cap_shape = CapsuleShape3D.new()
	cap_shape.radius = 0.35
	cap_shape.height = 1.8
	cap = CollisionShape3D.new()
	cap.shape = cap_shape
	cap.position.y = 0.9
	add_child(cap)
	model_layer = 2 if p else 1
	var skins := [Color(0.85, 0.66, 0.52), Color(0.72, 0.52, 0.38), Color(0.55, 0.38, 0.27), Color(0.9, 0.74, 0.62), Color(0.38, 0.26, 0.19)]
	skin_col = skins[randi() % skins.size()]
	build_model()
	equip(0)


func _pivot(parent: Node3D, pos: Vector3, pname: String = "") -> Node3D:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	if pname != "":
		parts[pname] = n
	return n


func _apply_layer_recursive(node: Node, layer: int) -> void:
	if node is VisualInstance3D:
		node.layers = layer
	for child in node.get_children():
		_apply_layer_recursive(child, layer)


## Все бойцы и их снаряжение создаются непосредственно из GDScript-примитивов.

func _detail_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, layer: int) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	mi.layers = layer
	parent.add_child(mi)
	return mi


func _detail_sphere(parent: Node3D, radius: float, pos: Vector3, scale: Vector3, mat: Material, layer: int, segments: int = 28) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = segments
	mesh.rings = maxi(12, int(segments / 2))
	mi.mesh = mesh
	mi.position = pos
	mi.scale = scale
	mi.material_override = mat
	mi.layers = layer
	parent.add_child(mi)
	return mi


func _detail_capsule(parent: Node3D, radius: float, height: float, pos: Vector3, mat: Material, layer: int) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = maxf(height, radius * 2.0)
	mesh.radial_segments = 24
	mesh.rings = 8
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	mi.layers = layer
	parent.add_child(mi)
	return mi


func _detail_cylinder(parent: Node3D, radius: float, height: float, pos: Vector3, mat: Material, layer: int, along_z: bool = false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 24
	mesh.rings = 2
	mi.mesh = mesh
	mi.position = pos
	if along_z:
		mi.rotation_degrees.x = 90.0
	mi.material_override = mat
	mi.layers = layer
	parent.add_child(mi)
	return mi


func _detail_segment(parent: Node3D, a: Vector3, b: Vector3, radius: float, mat: Material, layer: int) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = maxf(a.distance_to(b), 0.001)
	mesh.radial_segments = 14
	mesh.rings = 2
	mi.mesh = mesh
	mi.material_override = mat
	mi.layers = layer
	mi.transform = Transform3D(Util.basis_y(b - a), (a + b) * 0.5)
	parent.add_child(mi)
	return mi


func _build_head(head: Node3D, layer: int, skin: Material, dark: Material, trim: Material, helmet: Material, lens: Material, scarf: Material, patch: Material) -> void:
	_detail_capsule(head, 0.055, 0.16, Vector3(0, -0.065, 0), skin, layer)
	_detail_sphere(head, 0.105, Vector3(0, 0.105, 0), Vector3(0.91, 1.08, 0.88), skin, layer)
	_detail_sphere(head, 0.026, Vector3(-0.096, 0.105, 0.0), Vector3.ONE, skin, layer, 20)
	_detail_sphere(head, 0.026, Vector3(0.096, 0.105, 0.0), Vector3.ONE, skin, layer, 20)

	if team == 0:
		# Спецназ: баллистический шлем, рельсы, защитные очки и балаклава.
		_detail_sphere(head, 0.145, Vector3(0, 0.225, 0.015), Vector3(1.04, 0.72, 1.08), helmet, layer, 32)
		_detail_box(head, Vector3(0.265, 0.026, 0.07), Vector3(0, 0.185, -0.105), trim, layer)
		_detail_box(head, Vector3(0.205, 0.045, 0.025), Vector3(0, 0.135, -0.103), lens, layer)
		for side in [-1.0, 1.0]:
			var sx := float(side)
			_detail_sphere(head, 0.034, Vector3(sx * 0.069, 0.135, -0.102), Vector3(1.0, 0.82, 0.42), lens, layer, 20)
			_detail_box(head, Vector3(0.018, 0.075, 0.12), Vector3(sx * 0.132, 0.14, 0.005), dark, layer)
			_detail_sphere(head, 0.033, Vector3(sx * 0.12, 0.09, 0.015), Vector3.ONE, dark, layer, 20)
			_detail_box(head, Vector3(0.022, 0.018, 0.12), Vector3(sx * 0.13, 0.20, 0.0), trim, layer)
		_detail_box(head, Vector3(0.065, 0.055, 0.055), Vector3(0, 0.19, -0.16), dark, layer)
		_detail_cylinder(head, 0.014, 0.065, Vector3(0, 0.225, -0.19), trim, layer, true)
		_detail_sphere(head, 0.018, Vector3(0, 0.225, -0.225), Vector3(1.0, 1.0, 0.45), lens, layer, 20)
		_detail_sphere(head, 0.092, Vector3(0, 0.035, -0.055), Vector3(1.02, 0.72, 0.78), dark, layer)
		_detail_box(head, Vector3(0.16, 0.035, 0.028), Vector3(0, 0.095, -0.105), trim, layer)
		_detail_box(head, Vector3(0.08, 0.022, 0.012), Vector3(0, 0.115, -0.124), patch, layer)
	else:
		# Противник: тканевая намотка, шарф-маска и открытая полоса глаз.
		_detail_sphere(head, 0.145, Vector3(0, 0.22, 0.018), Vector3(1.04, 0.82, 1.08), scarf, layer, 32)
		_detail_sphere(head, 0.116, Vector3(0, 0.145, -0.012), Vector3(1.02, 0.58, 0.92), scarf, layer, 28)
		_detail_box(head, Vector3(0.205, 0.032, 0.028), Vector3(0, 0.155, -0.098), trim, layer)
		_detail_sphere(head, 0.088, Vector3(0, 0.045, -0.07), Vector3(1.04, 0.76, 0.7), dark, layer)
		_detail_box(head, Vector3(0.18, 0.052, 0.025), Vector3(0, 0.105, -0.112), scarf, layer)
		_detail_box(head, Vector3(0.18, 0.018, 0.016), Vector3(0, 0.145, -0.116), dark, layer)
		for side in [-1.0, 1.0]:
			var sx := float(side)
			_detail_sphere(head, 0.012, Vector3(sx * 0.035, 0.146, -0.125), Vector3(1.0, 0.8, 0.45), skin, layer, 16)
			_detail_segment(head, Vector3(sx * 0.09, 0.18, 0.02), Vector3(sx * 0.13, 0.075, -0.015), 0.025, scarf, layer)
		_detail_sphere(head, 0.024, Vector3(0.115, 0.2, 0.02), Vector3(1.0, 1.0, 0.7), patch, layer, 18)


func build_model() -> void:
	var layer := model_layer
	model = Node3D.new()
	model.name = "ProceduralSoldier"
	add_child(model)

	var cloth: Material = Mats.uniform(team)
	var skin := Mats.flat(skin_col, 0.78, 0.0)
	var dark: Material
	var vest: Material
	var plate: Material
	var plate_edge: Material
	var pouch: Material
	var pouch_lid: Material
	var strap: Material
	var helmet: Material
	var scarf: Material
	var boot: Material
	var rubber: Material
	var metal: Material
	var lens: Material
	var patch: Material
	var accent: Material

	if team == 0:
		# Спецназ: тёмный камуфляж, бронеплиты, баллистический шлем.
		dark = Mats.flat(Color(0.025, 0.033, 0.043), 0.9)
		vest = Mats.flat(Color(0.055, 0.071, 0.088), 0.82)
		plate = Mats.flat(Color(0.095, 0.12, 0.145), 0.68, 0.08)
		plate_edge = Mats.flat(Color(0.16, 0.19, 0.21), 0.62, 0.12)
		pouch = Mats.flat(Color(0.045, 0.058, 0.07), 0.9)
		pouch_lid = Mats.flat(Color(0.085, 0.105, 0.12), 0.85)
		strap = Mats.flat(Color(0.12, 0.145, 0.16), 0.92)
		helmet = Mats.flat(Color(0.055, 0.075, 0.095), 0.58, 0.08)
		scarf = Mats.flat(Color(0.035, 0.045, 0.052), 0.95)
		boot = Mats.flat(Color(0.025, 0.03, 0.035), 0.82)
		rubber = Mats.flat(Color(0.012, 0.016, 0.02), 0.98)
		metal = Mats.flat(Color(0.17, 0.19, 0.21), 0.38, 0.72)
		lens = Mats.flat(Color(0.025, 0.11, 0.13), 0.18, 0.42)
		patch = Mats.flat(Color(0.08, 0.28, 0.42), 0.76)
		accent = Mats.flat(Color(0.74, 0.78, 0.72), 0.72)
	else:
		# Противник: песочно-оливковая одежда, разгрузка и тканевая намотка.
		dark = Mats.flat(Color(0.075, 0.071, 0.055), 0.94)
		vest = Mats.flat(Color(0.145, 0.14, 0.105), 0.9)
		plate = Mats.flat(Color(0.205, 0.19, 0.14), 0.82)
		plate_edge = Mats.flat(Color(0.29, 0.26, 0.19), 0.78)
		pouch = Mats.flat(Color(0.17, 0.155, 0.11), 0.94)
		pouch_lid = Mats.flat(Color(0.23, 0.205, 0.15), 0.92)
		strap = Mats.flat(Color(0.12, 0.115, 0.083), 0.95)
		helmet = Mats.flat(Color(0.25, 0.22, 0.15), 0.86)
		scarf = Mats.flat(Color(0.34, 0.25, 0.17), 0.96)
		boot = Mats.flat(Color(0.09, 0.075, 0.052), 0.9)
		rubber = Mats.flat(Color(0.035, 0.032, 0.025), 0.98)
		metal = Mats.flat(Color(0.22, 0.2, 0.15), 0.52, 0.55)
		lens = Mats.flat(Color(0.045, 0.065, 0.052), 0.3, 0.22)
		patch = Mats.flat(Color(0.34, 0.12, 0.075), 0.9)
		accent = Mats.flat(Color(0.55, 0.45, 0.3), 0.85)

	# Таз, пояс и подсумки на бёдрах.
	var pelvis := _pivot(model, Vector3(0, 0.95, 0), "pelvis")
	_detail_capsule(pelvis, 0.185, 0.34, Vector3.ZERO, cloth, layer)
	_detail_box(pelvis, Vector3(0.39, 0.075, 0.27), Vector3(0, 0.015, 0), strap, layer)
	_detail_box(pelvis, Vector3(0.075, 0.065, 0.025), Vector3(0, 0.015, -0.145), metal, layer)
	_detail_box(pelvis, Vector3(0.13, 0.075, 0.045), Vector3(-0.18, -0.005, -0.04), pouch, layer)
	_detail_box(pelvis, Vector3(0.13, 0.075, 0.045), Vector3(0.18, -0.005, -0.04), pouch, layer)
	_detail_box(pelvis, Vector3(0.1, 0.13, 0.095), Vector3(-0.22, -0.015, 0.035), pouch, layer)
	_detail_box(pelvis, Vector3(0.1, 0.13, 0.095), Vector3(0.22, -0.015, 0.035), pouch, layer)

	# Корпус с объёмным бронежилетом и фронтальной плитой.
	var torso := _pivot(pelvis, Vector3(0, 0.12, 0), "torso")
	_detail_capsule(torso, 0.215, 0.67, Vector3(0, 0.27, 0), cloth, layer)
	_detail_sphere(torso, 0.205, Vector3(0, 0.29, -0.055), Vector3(1.06, 1.0, 0.78), vest, layer)
	_detail_sphere(torso, 0.175, Vector3(0, 0.3, -0.19), Vector3(1.02, 1.12, 0.31), plate, layer)
	_detail_box(torso, Vector3(0.32, 0.32, 0.025), Vector3(0, 0.31, -0.226), plate_edge, layer)
	_detail_box(torso, Vector3(0.29, 0.29, 0.025), Vector3(0, 0.31, -0.245), plate, layer)
	_detail_segment(torso, Vector3(-0.19, 0.53, -0.11), Vector3(-0.13, 0.43, -0.22), 0.021, strap, layer)
	_detail_segment(torso, Vector3(0.19, 0.53, -0.11), Vector3(0.13, 0.43, -0.22), 0.021, strap, layer)
	for row in 3:
		var y := 0.18 + float(row) * 0.085
		_detail_box(torso, Vector3(0.285, 0.012, 0.012), Vector3(0, y, -0.265), strap, layer)
	for i in 3:
		var x := -0.105 + float(i) * 0.105
		_detail_box(torso, Vector3(0.082, 0.105, 0.052), Vector3(x, 0.17, -0.27), pouch, layer)
		_detail_box(torso, Vector3(0.085, 0.035, 0.057), Vector3(x, 0.225, -0.276), pouch_lid, layer)
		_detail_sphere(torso, 0.009, Vector3(x, 0.226, -0.307), Vector3(1, 1, 0.55), metal, layer, 16)
	_detail_box(torso, Vector3(0.095, 0.13, 0.055), Vector3(-0.145, 0.015, -0.235), pouch_lid, layer)
	_detail_box(torso, Vector3(0.095, 0.13, 0.055), Vector3(0.145, 0.015, -0.235), pouch_lid, layer)
	_detail_box(torso, Vector3(0.12, 0.11, 0.035), Vector3(0, -0.005, -0.27), pouch, layer)

	# Рюкзак, аптечка, радиостанция, антенна и подсумок на спине.
	_detail_box(torso, Vector3(0.27, 0.34, 0.12), Vector3(0, 0.31, 0.205), vest, layer)
	_detail_box(torso, Vector3(0.22, 0.11, 0.13), Vector3(0, 0.49, 0.205), pouch_lid, layer)
	_detail_box(torso, Vector3(0.11, 0.14, 0.07), Vector3(-0.17, 0.36, 0.14), pouch, layer)
	_detail_box(torso, Vector3(0.075, 0.13, 0.07), Vector3(0.205, 0.39, 0.09), dark, layer)
	_detail_segment(torso, Vector3(0.19, 0.47, 0.09), Vector3(0.22, 0.59, 0.08), 0.006, metal, layer)
	_detail_box(torso, Vector3(0.075, 0.03, 0.012), Vector3(-0.17, 0.365, -0.19), accent, layer)

	# Голова с разной экипировкой двух игровых фракций.
	var head := _pivot(torso, Vector3(0, 0.55, 0), "head")
	_build_head(head, layer, skin, dark, strap, helmet, lens, scarf, patch)

	# Руки с отдельными плечами, налокотниками, перчатками и пальцами.
	for side in [-1.0, 1.0]:
		var sx := float(side)
		var sn := "l" if sx < 0.0 else "r"
		var up := _pivot(torso, Vector3(sx * 0.27, 0.46, 0), "up_" + sn)
		_detail_capsule(up, 0.073, 0.39, Vector3(0, -0.14, 0), cloth, layer)
		_detail_sphere(up, 0.092, Vector3(0, -0.025, 0), Vector3(1.12, 0.66, 1.0), vest, layer)
		_detail_sphere(up, 0.068, Vector3(sx * 0.025, -0.17, -0.006), Vector3(1.08, 0.74, 0.78), plate, layer)
		_detail_box(up, Vector3(0.092, 0.073, 0.012), Vector3(sx * 0.055, -0.055, -0.071), patch, layer)
		_detail_box(up, Vector3(0.055, 0.014, 0.014), Vector3(sx * 0.055, -0.055, -0.08), accent, layer)

		var fore := _pivot(up, Vector3(0, -0.28, 0), "fore_" + sn)
		_detail_capsule(fore, 0.058, 0.34, Vector3(0, -0.13, 0), cloth, layer)
		_detail_sphere(fore, 0.067, Vector3(0, -0.16, -0.035), Vector3(1.0, 1.16, 0.68), plate, layer)
		_detail_box(fore, Vector3(0.095, 0.055, 0.035), Vector3(0, -0.045, -0.018), strap, layer)
		_detail_sphere(fore, 0.059, Vector3(0, -0.292, -0.006), Vector3(1.04, 0.9, 0.9), dark, layer)
		for finger in 4:
			var fx := -0.034 + float(finger) * 0.023
			_detail_capsule(fore, 0.009, 0.065, Vector3(fx, -0.335, -0.027), rubber, layer)

	# Ноги в камуфляже: карго-карманы, наколенники, берцы и шнуровка.
	for side in [-1.0, 1.0]:
		var sx := float(side)
		var sn := "l" if sx < 0.0 else "r"
		var thigh := _pivot(pelvis, Vector3(sx * 0.105, -0.08, 0), "thigh_" + sn)
		_detail_capsule(thigh, 0.096, 0.53, Vector3(0, -0.205, 0), cloth, layer)
		_detail_box(thigh, Vector3(0.10, 0.14, 0.08), Vector3(sx * 0.072, -0.16, -0.035), pouch, layer)
		_detail_box(thigh, Vector3(0.105, 0.025, 0.086), Vector3(sx * 0.072, -0.095, -0.08), pouch_lid, layer)
		_detail_sphere(thigh, 0.009, Vector3(sx * 0.072, -0.096, -0.126), Vector3(1, 1, 0.5), metal, layer, 14)
		_detail_sphere(thigh, 0.085, Vector3(0, -0.365, -0.065), Vector3(1.0, 0.7, 0.42), plate_edge, layer)
		_detail_box(thigh, Vector3(0.125, 0.105, 0.035), Vector3(0, -0.36, -0.105), plate, layer)

		var shin := _pivot(thigh, Vector3(0, -0.45, 0), "shin_" + sn)
		_detail_capsule(shin, 0.071, 0.48, Vector3(0, -0.19, 0), cloth, layer)
		_detail_box(shin, Vector3(0.105, 0.14, 0.045), Vector3(0, -0.16, -0.065), plate, layer)
		_detail_box(shin, Vector3(0.11, 0.018, 0.05), Vector3(0, -0.105, -0.087), strap, layer)
		_detail_sphere(shin, 0.075, Vector3(0, -0.345, -0.018), Vector3(1.0, 0.72, 1.15), boot, layer)
		_detail_box(shin, Vector3(0.14, 0.105, 0.29), Vector3(0, -0.375, -0.075), boot, layer)
		_detail_box(shin, Vector3(0.145, 0.025, 0.3), Vector3(0, -0.435, -0.075), rubber, layer)
		_detail_box(shin, Vector3(0.105, 0.035, 0.035), Vector3(0, -0.32, -0.225), plate_edge, layer)
		for lace in 3:
			var ly := -0.345 - float(lace) * 0.018
			_detail_segment(shin, Vector3(-0.036, ly, -0.228), Vector3(0.036, ly - 0.006, -0.228), 0.0045, metal, layer)

	# Несколько вариантов дополнительного снаряжения для силуэтного разнообразия.
	var variant := randi() % 3
	if variant == 0:
		_detail_box(torso, Vector3(0.08, 0.12, 0.07), Vector3(0.205, 0.08, -0.12), pouch, layer)
	elif variant == 1:
		_detail_cylinder(torso, 0.028, 0.12, Vector3(-0.22, 0.18, 0.02), metal, layer)
		_detail_box(torso, Vector3(0.09, 0.055, 0.035), Vector3(-0.19, 0.44, -0.19), accent, layer)
	else:
		_detail_box(torso, Vector3(0.075, 0.13, 0.07), Vector3(0.21, 0.18, 0.12), pouch_lid, layer)
		_detail_sphere(torso, 0.018, Vector3(0.21, 0.25, 0.08), Vector3.ONE, metal, layer, 16)



func equip(i: int) -> void:
	cur = clampi(i, 0, weapons.size() - 1)
	reloading = false
	if weapon_node != null and is_instance_valid(weapon_node):
		weapon_node.queue_free()
	var id := weapons[cur]
	var d: Dictionary = Weapons.DATA[id]
	weapon_node = Weapons.build(id, model_layer)
	var torso: Node3D = parts["torso"]
	torso.add_child(weapon_node)
	weapon_node.position = d["wpos"]
	weapon_rest_position = weapon_node.position
	weapon_rest_rotation = weapon_node.rotation
	weapon_kick = 0.0
	weapon_kick_side = 0.0
	_aim_arms(d)
	muzzle = weapon_node.get_node("Muzzle")
	_make_flash()
	on_equipped()


func on_equipped() -> void:
	pass


func _make_flash() -> void:
	flash_root = Node3D.new()
	muzzle.add_child(flash_root)
	var fm := Mats.flat(Color(1.0, 0.75, 0.3), 0.5, 0.0, true)
	var mi := Util.sphere(flash_root, 0.06, Vector3(0, 0, -0.04), fm, model_layer, false, 8)
	mi.scale = Vector3(1, 1, 2.2)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.7, 0.35)
	l.light_energy = 4.0
	l.omni_range = 9.0
	l.shadow_enabled = false
	flash_root.add_child(l)
	flash_root.visible = false


func _aim_arms(d: Dictionary) -> void:
	var wp: Vector3 = d["wpos"]
	_ik(parts["up_r"], parts["fore_r"], wp + (d["grip_r"] as Vector3), Vector3(0.6, -1, 0.3))
	_ik(parts["up_l"], parts["fore_l"], wp + (d["grip_l"] as Vector3), Vector3(-0.6, -1, 0.3))


func _ik(upper: Node3D, fore: Node3D, target: Vector3, hint: Vector3) -> void:
	var l1 := 0.28
	var l2 := 0.29
	var s := upper.position
	var to := target - s
	var dist := clampf(to.length(), 0.08, l1 + l2 - 0.005)
	var dir := to.normalized()
	var a := acos(clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0))
	var perp := (hint - dir * hint.dot(dir)).normalized()
	var d1 := dir * cos(a) + perp * sin(a)
	var elbow := s + d1 * l1
	var d2 := (s + dir * dist - elbow).normalized()
	var b1 := Util.basis_y(-d1)
	upper.basis = b1
	fore.basis = b1.inverse() * Util.basis_y(-d2)


func forward() -> Vector3:
	return Vector3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))


func eye_pos() -> Vector3:
	return global_position + Vector3(0, 1.62 - CROUCH_DROP * crouch_t, 0)


func chest_pos() -> Vector3:
	return global_position + Vector3(0, 1.2 - CROUCH_DROP * crouch_t, 0)


func head_pos() -> Vector3:
	return global_position + Vector3(0, 1.72 - CROUCH_DROP * crouch_t, 0)


func head_threshold() -> float:
	return 1.52 - CROUCH_DROP * crouch_t


func cur_id() -> String:
	return weapons[cur]


func cur_data() -> Dictionary:
	return Weapons.DATA[weapons[cur]]


func tick(delta: float) -> void:
	if fire_cd > 0.0:
		fire_cd -= delta
	if head_hit_lock_t > 0.0:
		head_hit_lock_t -= delta
	if reloading:
		reload_t -= delta
		if reload_t <= 0.0:
			_finish_reload()
	if flash_t > 0.0:
		flash_t -= delta
		if flash_t <= 0.0 and flash_root != null:
			flash_root.visible = false
	crouch_t = move_toward(crouch_t, 1.0 if want_crouch else 0.0, delta * 5.0)
	cap_shape.height = lerpf(1.8, 1.2, crouch_t)
	cap.position.y = cap_shape.height * 0.5


func start_reload() -> void:
	if reloading or not alive:
		return
	var id := weapons[cur]
	var d: Dictionary = Weapons.DATA[id]
	if ammo[id] >= int(d["mag"]) or reserve[id] <= 0:
		return
	reloading = true
	reload_t = float(d["reload"])
	Sfx.play3d(game, "reload_start", global_position + Vector3(0, 1.2, 0), -7.0, 34.0, 5.0)


func _finish_reload() -> void:
	reloading = false
	var id := weapons[cur]
	var need := int(Weapons.DATA[id]["mag"]) - int(ammo[id])
	var take := mini(need, int(reserve[id]))
	ammo[id] += take
	reserve[id] -= take
	Sfx.play3d(game, "reload_finish", global_position + Vector3(0, 1.2, 0), -5.0, 34.0, 5.0)


func apply_motion(delta: float, wish: Vector3, spd: float, accel := 45.0) -> void:
	var hv := Vector3(velocity.x, 0, velocity.z)
	hv = hv.move_toward(wish * spd, accel * delta)
	velocity.x = hv.x
	velocity.z = hv.z
	if is_on_floor():
		velocity.y = -0.5
	else:
		velocity.y -= GRAV * delta
	move_and_slide()
	speed_h = Vector3(velocity.x, 0, velocity.z).length()


func get_head_hit_duration() -> float:
	return 0.65


func animate(delta: float) -> void:
	if model == null:
		return
	phase += speed_h * delta * 2.3
	var amp := clampf(speed_h / 4.0, 0.0, 1.0) * 0.75
	var s := sin(phase)
	var ct := crouch_t
	(parts["pelvis"] as Node3D).position.y = 0.95 - CROUCH_DROP * ct
	(parts["thigh_l"] as Node3D).rotation.x = lerpf(s * amp, 1.1, ct)
	(parts["thigh_r"] as Node3D).rotation.x = lerpf(-s * amp, 1.1, ct)
	(parts["shin_l"] as Node3D).rotation.x = lerpf(-(0.55 + 0.45 * sin(phase + 1.3)) * amp * 1.2, -1.9, ct)
	(parts["shin_r"] as Node3D).rotation.x = lerpf(-(0.55 + 0.45 * sin(phase + 1.3 + PI)) * amp * 1.2, -1.9, ct)
	(parts["torso"] as Node3D).rotation.x = clampf(pitch, -1.0, 1.0) * 0.8
	(parts["pelvis"] as Node3D).rotation.z = sin(phase) * 0.03 * amp
	# Небольшая инерция оружия при ходьбе и возврат после выстрела.
	if weapon_node != null and is_instance_valid(weapon_node):
		weapon_kick = move_toward(weapon_kick, 0.0, delta * 3.6)
		weapon_kick_side = move_toward(weapon_kick_side, 0.0, delta * 4.5)
		var sway_x := sin(phase * 0.5) * 0.009 * amp
		var sway_y := absf(cos(phase)) * 0.006 * amp
		weapon_node.position = weapon_rest_position + Vector3(sway_x, sway_y, weapon_kick * 0.16)
		weapon_node.rotation = weapon_rest_rotation + Vector3(weapon_kick * 0.32, weapon_kick_side * 0.22, weapon_kick_side * 0.32)

	# Движение персонажа задаётся процедурными pivot-узлами выше.

	if is_on_floor() and speed_h > 1.5:
		step_t -= delta * speed_h
		if step_t <= 0.0:
			step_t = 2.1
			Sfx.play3d(game, "step", global_position, -8.0 if not is_player else -14.0, 25.0, 4.0)


func try_fire(origin: Vector3, dir: Vector3, spread_mul := 1.0) -> bool:
	if not alive or reloading or fire_cd > 0.0 or frozen:
		return false
	var id := weapons[cur]
	if ammo[id] <= 0:
		start_reload()
		return false
	var d: Dictionary = Weapons.DATA[id]
	ammo[id] -= 1
	fire_cd = 60.0 / float(d["rpm"])
	shots_fired += 1
	var right := dir.cross(Vector3.UP).normalized()
	var upv := right.cross(dir).normalized()
	var sp := float(d["spread"]) * spread_mul
	var tracer_every := 1 if int(d["pellets"]) > 1 or not bool(d["auto"]) else 2
	for i in int(d["pellets"]):
		var rr := sqrt(randf()) * sp
		var ang := randf() * TAU
		var dd := (dir + right * cos(ang) * rr + upv * sin(ang) * rr).normalized()
		_hitscan(origin, dd, d, i == 0 and shots_fired % tracer_every == 0 or int(d["pellets"]) > 1 and i < 3)
	if flash_root != null:
		flash_root.visible = true
		flash_t = 0.04
		flash_root.rotation.z = randf() * TAU
	var mpos := muzzle.global_position if muzzle != null else origin
	Sfx.play3d(game, str(d["sound"]), mpos, 0.0 if not is_player else -2.0)
	on_fired(d)
	game.call("notify_shot", self)
	return true


func on_fired(d: Dictionary) -> void:
	weapon_kick = minf(weapon_kick + float(d["view_kick"]) * 2.8 + float(d["recoil"]) * 0.8, 0.32)
	weapon_kick_side = clampf(weapon_kick_side + randf_range(-0.035, 0.035), -0.09, 0.09)


func on_hit_confirm(_victim: Soldier, _head: bool, _killed: bool) -> void:
	pass


func tracer_start() -> Vector3:
	return muzzle.global_position if muzzle != null else eye_pos()


func _hitscan(origin: Vector3, dir: Vector3, d: Dictionary, draw_tracer: bool) -> void:
	var space := get_world_3d().direct_space_state
	var excl: Array[RID] = [get_rid()]
	var end := origin + dir * float(d["range"])
	var hit_pos := end
	var hit_n := Vector3.ZERO
	var flesh := false
	for k in 6:
		var q := PhysicsRayQueryParameters3D.create(origin, end, 3, excl)
		var r := space.intersect_ray(q)
		if r.is_empty():
			break
		var c = r["collider"]
		if c is Soldier:
			var sdr: Soldier = c
			if sdr.team == team or not sdr.alive:
				excl.append(sdr.get_rid())
				continue
			hit_pos = r["position"]
			flesh = true
			var dist := origin.distance_to(hit_pos)
			var fall := clampf(1.0 - maxf(0.0, dist - float(d["fall"])) / float(d["range"]) * 1.6, 0.3, 1.0)
			var rel_y: float = hit_pos.y - sdr.global_position.y
			var head: bool = rel_y > sdr.head_threshold()
			var mult := 1.0
			if head:
				mult = minf(float(d["head"]), head_cap)
			elif rel_y < 0.75:
				mult = 0.75
			var dmg := float(d["dmg"]) * fall * mult * dmg_mul
			var was_alive := sdr.alive
			sdr.take_damage(dmg, self, str(weapons[cur]), head, dir)
			on_hit_confirm(sdr, head, was_alive and not sdr.alive)
			break
		hit_pos = r["position"]
		hit_n = r["normal"]
		break
	if draw_tracer:
		game.call("add_tracer", tracer_start(), hit_pos)
	game.call("add_impact", hit_pos, hit_n, flesh)


func take_damage(dmg: float, attacker: Soldier, wid: String, head: bool, dir: Vector3) -> void:
	if not alive:
		return
	health -= dmg
	if head and health > 0.0:
		var dur := get_head_hit_duration()
		head_hit_lock_t = dur
		on_head_damaged(attacker, dmg, dur)
	on_damaged(attacker, dmg)
	if health <= 0.0:
		health = 0.0
		die(attacker, wid, head, dir * dmg * 0.35)


func on_damaged(_attacker: Soldier, _dmg: float) -> void:
	pass


func on_head_damaged(_attacker: Soldier, _dmg: float, _dur: float) -> void:
	pass


func die(killer: Soldier, wid: String, head: bool, impulse: Vector3) -> void:
	alive = false
	collision_layer = 0
	collision_mask = 0
	if killer != null:
		killer.kills += 1
	# Смерть всегда использует процедурный физический рэгдолл.
	Ragdoll.spawn(self, impulse, head)
	weapon_node = null
	muzzle = null
	flash_root = null
	on_died_local()
	died.emit(self, killer, wid, head)


func on_died_local() -> void:
	pass
