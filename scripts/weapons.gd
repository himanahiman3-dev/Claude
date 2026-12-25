class_name Weapons
extends RefCounted
## Характеристики и полностью процедурные 3D-модели оружия. Внешние модели и текстуры не загружаются.

const ORDER := ["ak47", "m4", "shotgun", "pistol"]

## Оружие всегда строится процедурно; внешние FBX/GLB не загружаются.


const DATA := {
	"ak47": {
		"name": "AK-47", "dmg": 34.0, "rpm": 600.0, "mag": 30, "reserve": 120, "reload": 2.5,
		"spread": 0.012, "recoil": 0.017, "pellets": 1, "auto": true, "range": 220.0, "fall": 45.0,
		"head": 3.0, "pref": 28.0, "sound": "rifle", "view_kick": 0.05,
		"grip_r": Vector3(0, -0.1, 0.12), "grip_l": Vector3(0, -0.03, -0.27), "wpos": Vector3(0.14, 0.37, -0.14),
		"desc": "Мощный автомат. Высокий урон и сильная отдача."
	},
	"m4": {
		"name": "M4A1 (эмка)", "dmg": 28.0, "rpm": 800.0, "mag": 30, "reserve": 150, "reload": 2.1,
		"spread": 0.008, "recoil": 0.011, "pellets": 1, "auto": true, "range": 240.0, "fall": 55.0,
		"head": 2.6, "pref": 30.0, "sound": "m4", "view_kick": 0.035,
		"grip_r": Vector3(0, -0.1, 0.1), "grip_l": Vector3(0, -0.04, -0.27), "wpos": Vector3(0.14, 0.37, -0.14),
		"desc": "Точный и быстрый. Слабая отдача, отличный контроль."
	},
	"shotgun": {
		"name": "Дробовик", "dmg": 13.0, "rpm": 75.0, "mag": 8, "reserve": 32, "reload": 3.2,
		"spread": 0.055, "recoil": 0.05, "pellets": 9, "auto": false, "range": 70.0, "fall": 12.0,
		"head": 1.6, "pref": 9.0, "sound": "shotgun", "view_kick": 0.12,
		"grip_r": Vector3(0, -0.1, 0.1), "grip_l": Vector3(0, -0.05, -0.38), "wpos": Vector3(0.14, 0.37, -0.12),
		"desc": "Смертелен в ближнем бою, бесполезен вдалеке."
	},
	"pistol": {
		"name": "Пистолет", "dmg": 24.0, "rpm": 380.0, "mag": 15, "reserve": 75, "reload": 1.6,
		"spread": 0.011, "recoil": 0.02, "pellets": 1, "auto": false, "range": 120.0, "fall": 25.0,
		"head": 2.5, "pref": 16.0, "sound": "pistol", "view_kick": 0.04,
		"grip_r": Vector3(0, -0.07, 0.045), "grip_l": Vector3(-0.02, -0.08, 0.02), "wpos": Vector3(0.1, 0.37, -0.3),
		"desc": "Лёгкий и быстрый в обращении. Запасное оружие."
	},
}


static func _apply_layer_recursive(node: Node, layer: int) -> void:
	if node is VisualInstance3D:
		node.layers = layer
	for child in node.get_children():
		_apply_layer_recursive(child, layer)


static func build(id: String, layer := 1) -> Node3D:
	var w := Node3D.new()
	w.name = "Weapon_" + id

	var steel := Mats.flat(Color(0.1, 0.1, 0.11), 0.4, 0.85)
	var black := Mats.flat(Color(0.05, 0.05, 0.055), 0.55, 0.3)
	var wood := Mats.flat(Color(0.38, 0.19, 0.07), 0.55, 0.0)
	var bake := Mats.flat(Color(0.3, 0.1, 0.04), 0.5, 0.0)
	var muzzle_z := -0.9
	var muzzle_y := 0.02
	match id:
		"ak47":
			Util.box(w, Vector3(0.05, 0.085, 0.42), Vector3(0, 0, -0.02), steel, layer)
			Util.box(w, Vector3(0.046, 0.022, 0.42), Vector3(0, 0.052, -0.02), steel, layer)
			Util.box(w, Vector3(0.05, 0.11, 0.24), Vector3(0, -0.02, 0.3), wood, layer)
			Util.box(w, Vector3(0.052, 0.13, 0.04), Vector3(0, -0.03, 0.43), black, layer)
			Util.box(w, Vector3(0.056, 0.06, 0.26), Vector3(0, -0.012, -0.36), wood, layer)
			Util.box(w, Vector3(0.05, 0.03, 0.26), Vector3(0, 0.043, -0.36), wood, layer)
			Util.cyl(w, 0.0105, 0.52, Vector3(0, 0.02, -0.67), steel, layer, true)
			Util.cyl(w, 0.009, 0.32, Vector3(0, 0.07, -0.52), steel, layer, true, 8)
			Util.box(w, Vector3(0.012, 0.05, 0.012), Vector3(0, 0.06, -0.89), steel, layer)
			Util.cyl(w, 0.016, 0.07, Vector3(0, 0.02, -0.935), steel, layer, true)
			# Крышка ствольной коробки, окно выброса гильз, затвор и прицельная линия.
			Util.box(w, Vector3(0.025, 0.012, 0.05), Vector3(0, 0.07, -0.05), steel, layer)
			Util.box(w, Vector3(0.008, 0.052, 0.105), Vector3(0.029, 0.025, -0.045), black, layer)
			Util.box(w, Vector3(0.026, 0.012, 0.08), Vector3(0.045, 0.035, -0.065), steel, layer)
			Util.cyl(w, 0.011, 0.085, Vector3(0.042, 0.03, -0.02), steel, layer, true, 12)
			Util.box(w, Vector3(0.045, 0.035, 0.07), Vector3(0, 0.085, 0.02), black, layer)
			Util.box(w, Vector3(0.035, 0.018, 0.028), Vector3(0, 0.095, 0.01), steel, layer)
			Util.box(w, Vector3(0.025, 0.075, 0.018), Vector3(0, 0.09, -0.82), steel, layer)
			Util.box(w, Vector3(0.065, 0.025, 0.045), Vector3(0, 0.025, -0.9), black, layer)
			# Рёбра магазина, вентиляция цевья, заклёпки и основание мушки.
			for rib in 5:
				Util.box(w, Vector3(0.055, 0.012, 0.012), Vector3(0, -0.12 - float(rib) * 0.026, -0.12), bake, layer)
			for slot in 6:
				Util.box(w, Vector3(0.012, 0.012, 0.018), Vector3(0.034, 0.015, -0.27 - float(slot) * 0.035), black, layer)
			for side in [-1.0, 1.0]:
				Util.sphere(w, 0.007, Vector3(float(side) * 0.03, 0.025, -0.07), steel, layer, false, 10)
			Util.segment(w, Vector3(-0.02, 0.12, 0.24), Vector3(0.02, 0.12, 0.24), 0.006, steel, layer)
			var m1 := Util.box(w, Vector3(0.04, 0.17, 0.07), Vector3(0, -0.14, -0.1), bake, layer)
			m1.rotation_degrees.x = 8
			var m2 := Util.box(w, Vector3(0.04, 0.1, 0.07), Vector3(0, -0.255, -0.15), bake, layer)
			m2.rotation_degrees.x = 22
			var g := Util.box(w, Vector3(0.035, 0.11, 0.05), Vector3(0, -0.1, 0.12), black, layer)
			g.rotation_degrees.x = -15
			muzzle_z = -0.97
		"m4":
			Util.box(w, Vector3(0.05, 0.09, 0.3), Vector3(0, 0, -0.05), black, layer)
			Util.box(w, Vector3(0.04, 0.022, 0.44), Vector3(0, 0.06, -0.12), steel, layer)
			Util.cyl(w, 0.034, 0.34, Vector3(0, 0.005, -0.4), black, layer, true)
			Util.cyl(w, 0.0095, 0.22, Vector3(0, 0.005, -0.67), steel, layer, true)
			Util.cyl(w, 0.017, 0.07, Vector3(0, 0.005, -0.79), steel, layer, true)
			Util.cyl(w, 0.026, 0.22, Vector3(0, 0.01, 0.24), black, layer, true)
			Util.box(w, Vector3(0.05, 0.11, 0.2), Vector3(0, -0.02, 0.4), black, layer)
			var mm := Util.box(w, Vector3(0.04, 0.18, 0.075), Vector3(0, -0.14, -0.08), black, layer)
			mm.rotation_degrees.x = 6
			var gg := Util.box(w, Vector3(0.035, 0.11, 0.05), Vector3(0, -0.1, 0.1), black, layer)
			gg.rotation_degrees.x = -18
			Util.box(w, Vector3(0.045, 0.055, 0.09), Vector3(0, 0.115, -0.06), black, layer)
			Util.box(w, Vector3(0.036, 0.03, 0.004), Vector3(0, 0.12, -0.108), Mats.flat(Color(1, 0.1, 0.1, 0.6), 0.1, 0.0, true), layer)
			Util.box(w, Vector3(0.03, 0.1, 0.035), Vector3(0, -0.07, -0.42), black, layer)
			# Планки Пикатинни и компактный коллиматор.
			for rail in 8:
				Util.box(w, Vector3(0.012, 0.012, 0.026), Vector3(0, 0.075, -0.18 - float(rail) * 0.055), steel, layer)
			Util.box(w, Vector3(0.045, 0.055, 0.12), Vector3(0, 0.13, -0.12), black, layer)
			Util.box(w, Vector3(0.032, 0.022, 0.045), Vector3(0, 0.17, -0.12), Mats.flat(Color(0.16, 0.12, 0.08), 0.16, 0.25), layer)
			Util.box(w, Vector3(0.008, 0.012, 0.035), Vector3(0, 0.17, -0.14), Mats.flat(Color(0.8, 0.08, 0.035), 0.2, 0.0, true), layer)
			# Перфорация цевья и детали затворной группы.
			for slot in 7:
				Util.box(w, Vector3(0.012, 0.014, 0.024), Vector3(0.026, 0.02, -0.28 - float(slot) * 0.043), black, layer)
			Util.box(w, Vector3(0.011, 0.048, 0.085), Vector3(0.029, 0.018, -0.04), steel, layer)
			Util.cyl(w, 0.012, 0.075, Vector3(0.032, 0.025, 0.02), steel, layer, true, 12)
			Util.box(w, Vector3(0.08, 0.025, 0.08), Vector3(0, -0.01, 0.51), black, layer)
			muzzle_z = -0.83
			muzzle_y = 0.005
		"shotgun":
			Util.box(w, Vector3(0.05, 0.09, 0.3), Vector3(0, 0, -0.05), steel, layer)
			Util.cyl(w, 0.019, 0.8, Vector3(0, 0.03, -0.57), steel, layer, true)
			Util.cyl(w, 0.017, 0.62, Vector3(0, -0.03, -0.5), steel, layer, true)
			Util.box(w, Vector3(0.06, 0.055, 0.22), Vector3(0, -0.03, -0.45), wood, layer)
			Util.box(w, Vector3(0.048, 0.11, 0.32), Vector3(0, -0.02, 0.32), wood, layer)
			Util.box(w, Vector3(0.05, 0.12, 0.03), Vector3(0, -0.02, 0.49), black, layer)
			var sg := Util.box(w, Vector3(0.035, 0.1, 0.05), Vector3(0, -0.09, 0.1), wood, layer)
			sg.rotation_degrees.x = -15
			Util.sphere(w, 0.012, Vector3(0, 0.07, -0.95), steel, layer)
			# Передняя и задняя антабки, насечка на помпе, кольца магазина.
			for rib in 5:
				Util.box(w, Vector3(0.072, 0.012, 0.018), Vector3(0, -0.005, -0.39 + float(rib) * 0.045), black, layer)
			for shell in 4:
				Util.cyl(w, 0.014, 0.065, Vector3(0.045, -0.035, 0.02 + float(shell) * 0.045), bake, layer, true, 12)
			Util.box(w, Vector3(0.065, 0.025, 0.06), Vector3(0, 0.055, 0.18), black, layer)
			Util.segment(w, Vector3(-0.05, -0.02, 0.35), Vector3(0.05, -0.02, 0.35), 0.006, steel, layer)
			muzzle_z = -0.98
			muzzle_y = 0.03
		"pistol":
			Util.box(w, Vector3(0.032, 0.042, 0.2), Vector3(0, 0.025, -0.04), steel, layer)
			Util.box(w, Vector3(0.03, 0.03, 0.17), Vector3(0, -0.005, -0.03), black, layer)
			var pg := Util.box(w, Vector3(0.032, 0.11, 0.055), Vector3(0, -0.07, 0.045), black, layer)
			pg.rotation_degrees.x = -12
			Util.box(w, Vector3(0.006, 0.012, 0.01), Vector3(0, 0.052, -0.13), black, layer)
			Util.box(w, Vector3(0.006, 0.012, 0.01), Vector3(0, 0.052, 0.05), black, layer)
			Util.box(w, Vector3(0.02, 0.012, 0.05), Vector3(0, -0.03, -0.03), black, layer)
			# Насечки затвора, мушка, целик, скоба и фактура рукояти.
			for groove in 6:
				Util.box(w, Vector3(0.036, 0.012, 0.009), Vector3(0, 0.046, -0.105 + float(groove) * 0.014), black, layer)
			Util.box(w, Vector3(0.034, 0.018, 0.014), Vector3(0, 0.055, -0.13), steel, layer)
			Util.box(w, Vector3(0.045, 0.015, 0.02), Vector3(0, 0.055, 0.06), steel, layer)
			Util.segment(w, Vector3(-0.025, -0.02, 0.015), Vector3(0.025, -0.02, 0.015), 0.005, steel, layer)
			Util.segment(w, Vector3(-0.025, -0.02, 0.015), Vector3(-0.025, -0.02, 0.085), 0.005, steel, layer)
			Util.segment(w, Vector3(0.025, -0.02, 0.015), Vector3(0.025, -0.02, 0.085), 0.005, steel, layer)
			for groove in 4:
				Util.box(w, Vector3(0.034, 0.008, 0.012), Vector3(0, -0.055 - float(groove) * 0.018, 0.046), steel, layer)
			muzzle_z = -0.145
			muzzle_y = 0.025
	var mz := Marker3D.new()
	mz.name = "Muzzle"
	mz.position = Vector3(0, muzzle_y, muzzle_z)
	w.add_child(mz)
	return w
