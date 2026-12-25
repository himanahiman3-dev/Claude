class_name Weapons
extends RefCounted
## Характеристики и 3D-модели оружия (АК-47, M4A1, дробовик, пистолет) с авто-масштабированием и автопоиском PBR-текстур.

const ORDER := ["ak47", "m4", "shotgun", "pistol"]

const CUSTOM_MODELS := {
	"ak47": "res://models/weapons/ak47/AK47.fbx",
	"m4": "res://models/weapons/M4/M4.fbx",
	"shotgun": "res://models/weapons/Shotgun/shotgun.fbx",
	"pistol": "res://models/weapons/pistol/pistol.fbx",
}

const TARGET_LENGTHS := {
	"ak47": 0.88,
	"m4": 0.82,
	"shotgun": 0.95,
	"pistol": 0.22,
}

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


static func _collect_textures_in_dir(dir_path: String, out: Array[String]) -> void:
	var da := DirAccess.open(dir_path)
	if da == null:
		return
	da.list_dir_begin()
	var fn := da.get_next()
	while fn != "":
		if fn != "." and fn != "..":
			var full := dir_path.path_join(fn)
			if da.current_is_dir():
				_collect_textures_in_dir(full, out)
			elif not fn.ends_with(".import"):
				var low := fn.to_lower()
				if low.ends_with(".png") or low.ends_with(".jpg") or low.ends_with(".jpeg") or low.ends_with(".tga") or low.ends_with(".webp"):
					out.append(full)
		fn = da.get_next()
	da.list_dir_end()


static func _build_pbr_from_folder(folder: String, prefix_filter := "") -> StandardMaterial3D:
	var files: Array[String] = []
	_collect_textures_in_dir(folder, files)
	if files.is_empty():
		return null

	var alb_path := ""
	var nrm_path := ""
	var rough_path := ""
	var metal_path := ""
	var ao_path := ""

	for f in files:
		var name_only := f.get_file().get_basename().to_lower()
		if prefix_filter != "" and not (prefix_filter.to_lower() in name_only):
			continue
		if ("albedo" in name_only or "base" in name_only or "diff" in name_only or "color" in name_only) and alb_path == "":
			alb_path = f
		elif ("normal" in name_only or "nor" in name_only or "nrm" in name_only) and nrm_path == "":
			nrm_path = f
		elif ("rough" in name_only) and rough_path == "":
			rough_path = f
		elif ("metal" in name_only) and metal_path == "":
			metal_path = f
		elif ("_ao" in name_only or "ambient" in name_only or "occ" in name_only) and ao_path == "":
			ao_path = f

	if alb_path == "" and prefix_filter != "":
		return _build_pbr_from_folder(folder, "")
	if alb_path == "":
		return null

	var mat := StandardMaterial3D.new()
	if ResourceLoader.exists(alb_path):
		mat.albedo_texture = load(alb_path)
	if nrm_path != "" and ResourceLoader.exists(nrm_path):
		mat.normal_enabled = true
		mat.normal_texture = load(nrm_path)
	if rough_path != "" and ResourceLoader.exists(rough_path):
		mat.roughness_texture = load(rough_path)
		mat.roughness = 1.0
	if metal_path != "" and ResourceLoader.exists(metal_path):
		mat.metallic_texture = load(metal_path)
		mat.metallic = 1.0
	if ao_path != "" and ResourceLoader.exists(ao_path):
		mat.ao_enabled = true
		mat.ao_texture = load(ao_path)
	return mat


static func apply_folder_textures(inst: Node3D, folder: String) -> void:
	var default_mat := _build_pbr_from_folder(folder)
	if default_mat == null:
		return
	for node in inst.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for surf in mi.mesh.get_surface_count():
			var existing := mi.get_active_material(surf)
			if existing is StandardMaterial3D and (existing as StandardMaterial3D).albedo_texture != null:
				continue
			var mat_name := ""
			if existing != null and existing.resource_name != "":
				mat_name = existing.resource_name
			elif mi.mesh.surface_get_name(surf) != "":
				mat_name = mi.mesh.surface_get_name(surf)
			var specific := _build_pbr_from_folder(folder, mat_name) if mat_name != "" else null
			mi.set_surface_override_material(surf, specific if specific != null else default_mat)


static func _get_rel_transform(root: Node3D, target: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur_n: Node = target
	while cur_n != null and cur_n != root:
		if cur_n is Node3D:
			xf = (cur_n as Node3D).transform * xf
		cur_n = cur_n.get_parent()
	return xf


static func _fit_weapon(inst: Node3D, target_len: float) -> void:
	var min_v := Vector3(1e9, 1e9, 1e9)
	var max_v := Vector3(-1e9, -1e9, -1e9)
	var found := false
	for node in inst.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi != null and mi.mesh != null:
			var aabb: AABB = mi.mesh.get_aabb()
			var xf: Transform3D = _get_rel_transform(inst, mi)
			for corner in 8:
				var pt: Vector3 = xf * aabb.get_endpoint(corner)
				min_v = min_v.min(pt)
				max_v = max_v.max(pt)
				found = true
	if not found:
		return
	var extent: Vector3 = max_v - min_v
	var max_dim: float = maxf(extent.x, maxf(extent.y, extent.z))
	if max_dim <= 0.0001:
		return
	var s: float = target_len / max_dim
	inst.scale = Vector3.ONE * s
	var center: Vector3 = (min_v + max_v) * 0.5 * s
	inst.position = -center


static func build(id: String, layer := 1) -> Node3D:
	var w := Node3D.new()
	w.name = "Weapon_" + id

	var path: String = CUSTOM_MODELS.get(id, "")
	if path != "" and ResourceLoader.exists(path):
		var scene: PackedScene = load(path)
		var inst := scene.instantiate()
		inst.name = "Mesh"
		w.add_child(inst)
		var tlen: float = TARGET_LENGTHS.get(id, 0.85)
		_fit_weapon(inst, tlen)
		apply_folder_textures(inst, path.get_base_dir())
		_apply_layer_recursive(inst, layer)

		var mz := Marker3D.new()
		mz.name = "Muzzle"
		mz.position = Vector3(0, 0.02, -tlen * 0.5)
		w.add_child(mz)
		return w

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
			Util.box(w, Vector3(0.025, 0.012, 0.05), Vector3(0, 0.07, -0.05), steel, layer)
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
			muzzle_z = -0.145
			muzzle_y = 0.025
	var mz := Marker3D.new()
	mz.name = "Muzzle"
	mz.position = Vector3(0, muzzle_y, muzzle_z)
	w.add_child(mz)
	return w
