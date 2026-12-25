class_name Weapons
extends RefCounted
## Характеристики и полностью процедурные модели оружия. Внешние FBX/GLB-файлы не загружаются.

const ORDER := ["ak47", "m4", "shotgun", "pistol"]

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


static func build(id: String, layer := 1) -> Node3D:
	# Модель собирается из MeshInstance3D-примитивов — ни одной внешней модели оружия.
	var w := Node3D.new()
	w.name = "Weapon_" + id
	var steel := Mats.flat(Color(0.105, 0.115, 0.12), 0.42, 0.78)
	var black := Mats.flat(Color(0.025, 0.03, 0.035), 0.68, 0.18)
	var polymer := Mats.flat(Color(0.055, 0.065, 0.07), 0.86, 0.0)
	var wood := Mats.flat(Color(0.31, 0.16, 0.065), 0.78, 0.0)
	var bake := Mats.flat(Color(0.22, 0.085, 0.035), 0.72, 0.0)
	var glass := Mats.flat(Color(0.08, 0.16, 0.18, 0.72), 0.18, 0.42)
	var red := Mats.flat(Color(0.72, 0.08, 0.025), 0.38, 0.0, true)
	var muzzle_z := -0.9
	var muzzle_y := 0.02

	var steel := Mats.flat(Color(0.1, 0.1, 0.11), 0.4, 0.85)
	var black := Mats.flat(Color(0.05, 0.05, 0.055), 0.55, 0.3)
	var wood := Mats.flat(Color(0.38, 0.19, 0.07), 0.55, 0.0)
	var bake := Mats.flat(Color(0.3, 0.1, 0.04), 0.5, 0.0)
	var muzzle_z := -0.9
	var muzzle_y := 0.02
	match id:
		"ak47":
			# Стальная ствольная коробка, крышка, деревянное цевьё и приклад.
			Util.box(w, Vector3(0.05, 0.085, 0.42), Vector3(0, 0, -0.02), steel, layer)
			Util.box(w, Vector3(0.046, 0.022, 0.42), Vector3(0, 0.052, -0.02), steel, layer)
			Util.box(w, Vector3(0.05, 0.11, 0.24), Vector3(0, -0.02, 0.3), wood, layer)
			Util.box(w, Vector3(0.052, 0.13, 0.04), Vector3(0, -0.03, 0.43), black, layer)
			Util.box(w, Vector3(0.056, 0.06, 0.26), Vector3(0, -0.012, -0.36), wood, layer)
			Util.box(w, Vector3(0.05, 0.03, 0.26), Vector3(0, 0.043, -0.36), wood, layer)
			# Газовая трубка, ствол, мушка и компенсатор.
			Util.cyl(w, 0.0105, 0.52, Vector3(0, 0.02, -0.67), steel, layer, true)
			Util.cyl(w, 0.009, 0.32, Vector3(0, 0.07, -0.52), steel, layer, true, 12)
			Util.box(w, Vector3(0.012, 0.05, 0.012), Vector3(0, 0.06, -0.89), steel, layer)
			Util.cyl(w, 0.016, 0.07, Vector3(0, 0.02, -0.935), steel, layer, true)
			Util.box(w, Vector3(0.025, 0.012, 0.05), Vector3(0, 0.07, -0.05), steel, layer)
			# Магазин, рукоять и спусковая скоба.
			var m1 := Util.box(w, Vector3(0.04, 0.17, 0.07), Vector3(0, -0.14, -0.1), bake, layer)
			m1.rotation_degrees.x = 8
			var m2 := Util.box(w, Vector3(0.04, 0.1, 0.07), Vector3(0, -0.255, -0.15), bake, layer)
			m2.rotation_degrees.x = 22
			var g := Util.box(w, Vector3(0.035, 0.11, 0.05), Vector3(0, -0.1, 0.12), black, layer)
			g.rotation_degrees.x = -15
			Util.segment(w, Vector3(-0.025, -0.075, 0.055), Vector3(0.025, -0.075, 0.055), 0.006, steel, layer)
			# Заклёпки, рукоятка затвора, ребра магазина и прицельные элементы.
			for side in [-1.0, 1.0]:
				Util.sphere(w, 0.006, Vector3(float(side) * 0.027, 0.015, 0.08), steel, layer, false, 10)
				Util.box(w, Vector3(0.004, 0.012, 0.07), Vector3(float(side) * 0.023, -0.17, -0.13), black, layer)
			Util.cyl(w, 0.012, 0.04, Vector3(0.04, 0.02, 0.01), steel, layer, false, 12)
			Util.box(w, Vector3(0.025, 0.018, 0.035), Vector3(0, 0.075, 0.02), black, layer)
			Util.box(w, Vector3(0.018, 0.022, 0.035), Vector3(0, 0.07, -0.85), steel, layer)
			muzzle_z = -0.97
		"m4":
			# Верхний ресивер, цевьё, ствольная группа и телескопический приклад.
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
			# Красная точка, закрытый коллиматор и линза.
			Util.box(w, Vector3(0.045, 0.055, 0.09), Vector3(0, 0.115, -0.06), black, layer)
			Util.box(w, Vector3(0.036, 0.03, 0.004), Vector3(0, 0.12, -0.108), glass, layer)
			Util.sphere(w, 0.006, Vector3(0, 0.121, -0.112), red, layer, false, 10)
			Util.box(w, Vector3(0.03, 0.1, 0.035), Vector3(0, -0.07, -0.42), black, layer)
			# Пикатинни-профиль, боковые вентиляционные отверстия, целик и мушка.
			for i in 8:
				Util.box(w, Vector3(0.042, 0.008, 0.018), Vector3(0, 0.074, -0.31 + float(i) * 0.045), steel, layer)
			for side in [-1.0, 1.0]:
				for i in 4:
					Util.box(w, Vector3(0.004, 0.018, 0.026), Vector3(float(side) * 0.027, 0.0, -0.47 + float(i) * 0.075), black, layer)
			Util.box(w, Vector3(0.012, 0.048, 0.018), Vector3(0, 0.11, -0.36), steel, layer)
			Util.box(w, Vector3(0.018, 0.035, 0.018), Vector3(0, 0.09, -0.76), steel, layer)
			# Магазин с рёбрами и защёлкой.
			for i in 4:
				Util.box(w, Vector3(0.043, 0.008, 0.062), Vector3(0, -0.17 - float(i) * 0.033, -0.08), steel, layer)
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
			# Держатель патронов и видимые металлические донца.
			Util.box(w, Vector3(0.025, 0.16, 0.24), Vector3(0.043, -0.015, 0.10), black, layer)
			for i in 4:
				Util.cyl(w, 0.012, 0.035, Vector3(0.059, -0.065 + float(i) * 0.042, 0.025), steel, layer, true, 12)
			Util.box(w, Vector3(0.012, 0.035, 0.035), Vector3(0, 0.09, -0.84), steel, layer)
			Util.box(w, Vector3(0.012, 0.022, 0.045), Vector3(0, 0.075, 0.08), steel, layer)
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
			# Насечки затвора, целик, мушка, спуск и магазин с опорной пяткой.
			for i in 6:
				Util.box(w, Vector3(0.004, 0.018, 0.008), Vector3(float(i - 3) * 0.006, 0.04, 0.035), black, layer)
			Util.box(w, Vector3(0.02, 0.018, 0.022), Vector3(0, 0.055, -0.115), black, layer)
			Util.box(w, Vector3(0.018, 0.018, 0.02), Vector3(0, 0.052, 0.06), black, layer)
			Util.segment(w, Vector3(-0.015, -0.04, 0.005), Vector3(0.015, -0.04, 0.005), 0.004, steel, layer)
			Util.box(w, Vector3(0.036, 0.018, 0.06), Vector3(0, -0.13, 0.055), steel, layer)
			muzzle_z = -0.145
			muzzle_y = 0.025
	var mz := Marker3D.new()
	mz.name = "Muzzle"
	mz.position = Vector3(0, muzzle_y, muzzle_z)
	w.add_child(mz)
	return w
