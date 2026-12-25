class_name Soldier
extends CharacterBody3D
## Базовый класс бойца: 3D-модель с отсечением гигантских вспомогательных мешей (камер/сцен), авто-масштабом и анимациями Mixamo.

signal died(victim: Soldier, killer: Soldier, weapon: String, head: bool)

const GRAV := 22.0
const CROUCH_DROP := 0.37

const SOLDIER_DIRS := ["res://models/soldiers/team0", "res://models/soldiers/team1"]
const ANIM_DIR := "res://models/soldiers/anims"
const ANIM_FILES := {
	"walk": "Walking.fbx",
	"walk_back": "Walking Backwards.fbx",
	"run": "Run Forward.fbx",
	"die": "Dying.fbx",
	"hit_head": "Hit Reaction.fbx",
}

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

var custom_mesh: Node3D
var anim_player: AnimationPlayer
var hand_attach: BoneAttachment3D
var head_hit_lock_t := 0.0
var cur_anim := ""
var has_valid_anims := false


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


static func _apply_folder_textures(inst: Node3D, folder: String) -> void:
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


func _clean_and_fit_soldier(root: Node3D, target_h: float) -> void:
	# 1. Считаем размер каждого меша отдельно и прячем фоновые плоскости/подставки, если они в 5+ раз больше самого персонажа
	var meshes: Array[MeshInstance3D] = []
	var heights: Array[float] = []
	var min_char_h := 1e9

	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi != null and mi.mesh != null:
			var aabb: AABB = mi.mesh.get_aabb()
			var xf: Transform3D = _get_rel_transform(root, mi)
			var min_v := Vector3(1e9, 1e9, 1e9)
			var max_v := Vector3(-1e9, -1e9, -1e9)
			for corner in 8:
				var pt: Vector3 = xf * aabb.get_endpoint(corner)
				min_v = min_v.min(pt)
				max_v = max_v.max(pt)
			var ext := max_v - min_v
			var h := maxf(ext.y, maxf(ext.x, ext.z))
			if h > 0.0001:
				meshes.append(mi)
				heights.append(h)
				# Ищем высоту меша со скелетом (самого персонажа)
				if mi.skin != null or mi.get_parent() is Skeleton3D:
					min_char_h = minf(min_char_h, h)

	if min_char_h >= 1e8 and heights.size() > 0:
		for h in heights:
			min_char_h = minf(min_char_h, h)

	for i in meshes.size():
		if heights[i] > min_char_h * 3.5:
			meshes[i].visible = false

	# 2. Заново считаем габариты только по видимым мешам персонажа
	var total_min := Vector3(1e9, 1e9, 1e9)
	var total_max := Vector3(-1e9, -1e9, -1e9)
	var found := false
	for mi in meshes:
		if not mi.visible:
			continue
		var aabb: AABB = mi.mesh.get_aabb()
		var xf: Transform3D = _get_rel_transform(root, mi)
		for corner in 8:
			var pt: Vector3 = xf * aabb.get_endpoint(corner)
			total_min = total_min.min(pt)
			total_max = total_max.max(pt)
			found = true

	if not found:
		return
	var extent := total_max - total_min
	var cur_h := maxf(extent.y, maxf(extent.x, extent.z))
	if cur_h <= 0.0001:
		return
	var s := target_h / cur_h
	root.scale = Vector3.ONE * s
	var cx := (total_min.x + total_max.x) * 0.5 * s
	var cz := (total_min.z + total_max.z) * 0.5 * s
	root.position = Vector3(-cx, -total_min.y * s, -cz)


func _find_first_model_in_dir(dir_path: String) -> String:
	var da := DirAccess.open(dir_path)
	if da == null:
		return ""
	da.list_dir_begin()
	var fn := da.get_next()
	var found := ""
	while fn != "":
		if not da.current_is_dir() and not fn.ends_with(".import"):
			var low := fn.to_lower()
			if low.ends_with(".fbx") or low.ends_with(".glb") or low.ends_with(".gltf"):
				found = dir_path.path_join(fn)
				break
		fn = da.get_next()
	da.list_dir_end()
	return found


func _extract_first_anim(fbx_path: String) -> Animation:
	if not ResourceLoader.exists(fbx_path):
		return null
	var sc: PackedScene = load(fbx_path)
	if sc == null:
		return null
	var inst := sc.instantiate()
	var aps := inst.find_children("*", "AnimationPlayer", true, false)
	var result: Animation = null
	if aps.size() > 0:
		var ap := aps[0] as AnimationPlayer
		for aname in ap.get_animation_list():
			if str(aname) != "RESET":
				result = ap.get_animation(aname).duplicate()
				break
	inst.queue_free()
	return result


func _norm_bone(bname: String) -> String:
	var s := bname.to_lower()
	var colon := s.rfind(":")
	if colon != -1:
		s = s.substr(colon + 1)
	s = s.replace("mixamorig", "").replace("_", "").replace("-", "").replace(".", "").replace(" ", "")
	return s


func _build_bone_map(skel: Skeleton3D) -> Dictionary:
	var map := {}
	if skel == null:
		return map
	for i in skel.get_bone_count():
		var bn := skel.get_bone_name(i)
		map[_norm_bone(bn)] = bn
	return map


func _remap_anim_paths(anim: Animation, target_skel: Skeleton3D, anim_player_root: Node) -> int:
	if anim == null or target_skel == null or anim_player_root == null:
		return 0
	var skel_rel_path := str(anim_player_root.get_path_to(target_skel))
	var bmap := _build_bone_map(target_skel)
	var matched := 0
	for i in range(anim.get_track_count() - 1, -1, -1):
		var tp := anim.track_get_path(i)
		var sub := str(tp.get_concatenated_subnames())
		if sub != "":
			var key := _norm_bone(sub)
			# Удаляем трек масштаба/позиции корневой кости, чтобы анимация не ломала рост 1.8м и не уводила модель
			if anim.track_get_type(i) == Animation.TYPE_SCALE_3D:
				anim.remove_track(i)
				continue
			if bmap.has(key):
				anim.track_set_path(i, NodePath(skel_rel_path + ":" + str(bmap[key])))
				matched += 1
			elif target_skel.find_bone(sub) != -1:
				anim.track_set_path(i, NodePath(skel_rel_path + ":" + sub))
				matched += 1
			else:
				anim.remove_track(i)
		else:
			anim.remove_track(i)
	return matched


func _setup_custom_soldier(base_dir: String) -> bool:
	var model_path := _find_first_model_in_dir(base_dir)
	if model_path == "" or not ResourceLoader.exists(model_path):
		model_path = ANIM_DIR.path_join(ANIM_FILES["walk"])
		if not ResourceLoader.exists(model_path):
			return false

	var sc: PackedScene = load(model_path)
	if sc == null:
		return false
	custom_mesh = sc.instantiate()
	custom_mesh.name = "CustomSoldierMesh"
	custom_mesh.rotation_degrees.y = 180.0
	model.add_child(custom_mesh)
	_clean_and_fit_soldier(custom_mesh, 1.8)
	_apply_folder_textures(custom_mesh, base_dir)
	_apply_layer_recursive(custom_mesh, model_layer)

	var skel: Skeleton3D = null
	var skels := custom_mesh.find_children("*", "Skeleton3D", true, false)
	if skels.size() > 0:
		skel = skels[0] as Skeleton3D
		var bone_name := ""
		for candidate in ["mixamorig:RightHand", "mixamorig_RightHand", "mixamorigRightHand", "RightHand", "hand_r", "Hand_R", "R_Hand"]:
			if skel.find_bone(candidate) != -1:
				bone_name = candidate
				break
		if bone_name == "":
			for bi in skel.get_bone_count():
				var bn := skel.get_bone_name(bi)
				var low := bn.to_lower()
				if ("righthand" in low) or ("hand" in low and ("_r" in low or ".r" in low or "right" in low)):
					bone_name = bn
					break
		if bone_name != "":
			hand_attach = BoneAttachment3D.new()
			hand_attach.name = "RightHandAttach"
			hand_attach.bone_name = bone_name
			skel.add_child(hand_attach)

	var existing_aps := custom_mesh.find_children("*", "AnimationPlayer", true, false)
	if existing_aps.size() > 0:
		anim_player = existing_aps[0] as AnimationPlayer
	else:
		anim_player = AnimationPlayer.new()
		anim_player.name = "SoldierAnimPlayer"
		custom_mesh.add_child(anim_player)

	var ap_root := anim_player.get_node_or_null(anim_player.root_node)
	if ap_root == null:
		ap_root = anim_player.get_parent()

	var lib := AnimationLibrary.new()
	var loaded_any := false
	for key in ANIM_FILES.keys():
		var anim_path := base_dir.path_join(ANIM_FILES[key])
		if not ResourceLoader.exists(anim_path):
			anim_path = ANIM_DIR.path_join(ANIM_FILES[key])
		var anim := _extract_first_anim(anim_path)
		if anim != null:
			var m_count := _remap_anim_paths(anim, skel, ap_root)
			if m_count >= 5:
				if key in ["walk", "walk_back", "run"]:
					anim.loop_mode = Animation.LOOP_LINEAR
				else:
					anim.loop_mode = Animation.LOOP_NONE
				lib.add_animation(key, anim)
				loaded_any = true

	if loaded_any:
		if anim_player.has_animation_library(""):
			anim_player.remove_animation_library("")
		anim_player.add_animation_library("", lib)
		has_valid_anims = true
	elif anim_player.get_animation_list().size() > 0:
		for aname in anim_player.get_animation_list():
			if str(aname) != "RESET":
				anim_player.play(aname)
				has_valid_anims = true
				break

	# Если у модели нет совместимых костей Mixamo и она осталась в Т-позе — сгибаем руки вниз, чтобы не стояла крестом
	if not has_valid_anims and skel != null:
		_relax_tpose(skel)

	return true


func _relax_tpose(skel: Skeleton3D) -> void:
	for bi in skel.get_bone_count():
		var low := _norm_bone(skel.get_bone_name(bi))
		if low in ["leftarm", "upperarml", "lupperarm", "arml"]:
			skel.set_bone_pose_rotation(bi, skel.get_bone_pose_rotation(bi) * Quaternion(Vector3.FORWARD, deg_to_rad(65.0)))
		elif low in ["rightarm", "upperarmr", "rupperarm", "armr"]:
			skel.set_bone_pose_rotation(bi, skel.get_bone_pose_rotation(bi) * Quaternion(Vector3.FORWARD, deg_to_rad(-65.0)))


func build_model() -> void:
	var L := model_layer
	model = Node3D.new()
	model.name = "Model"
	add_child(model)

	var dir_path: String = SOLDIER_DIRS[clampi(team, 0, 1)]
	var has_custom := _setup_custom_soldier(dir_path)

	var uni := Mats.uniform(team)
	var vest_c := Color(0.1, 0.11, 0.12) if team == 0 else Color(0.27, 0.24, 0.17)
	var vest := Mats.flat(vest_c, 0.8, 0.0)
	var plate := Mats.flat(vest_c.lightened(0.08), 0.6, 0.1)
	var black := Mats.flat(Color(0.04, 0.04, 0.045), 0.7, 0.0)
	var skin := Mats.flat(skin_col, 0.65, 0.0)
	var helmet_c := Color(0.08, 0.1, 0.14) if team == 0 else Color(0.3, 0.3, 0.2)
	var helmet := Mats.flat(helmet_c, 0.5, 0.1)
	var boot := Mats.flat(Color(0.07, 0.06, 0.05), 0.8, 0.0)
	var glass := Mats.flat(Color(0.5, 0.35, 0.1, 0.8), 0.05, 0.5)

	var pelvis := _pivot(model, Vector3(0, 0.95, 0), "pelvis")
	Util.box(pelvis, Vector3(0.36, 0.22, 0.22), Vector3.ZERO, uni, L)
	Util.box(pelvis, Vector3(0.38, 0.05, 0.24), Vector3(0, 0.08, 0), black, L)
	Util.box(pelvis, Vector3(0.09, 0.14, 0.06), Vector3(0.2, -0.04, -0.02), black, L)

	var torso := _pivot(pelvis, Vector3(0, 0.12, 0), "torso")
	Util.box(torso, Vector3(0.4, 0.5, 0.24), Vector3(0, 0.27, 0), uni, L)
	Util.box(torso, Vector3(0.45, 0.4, 0.29), Vector3(0, 0.3, 0), vest, L)
	Util.box(torso, Vector3(0.32, 0.3, 0.04), Vector3(0, 0.34, -0.16), plate, L)
	for i in 3:
		Util.box(torso, Vector3(0.09, 0.13, 0.06), Vector3(-0.11 + 0.11 * i, 0.1, -0.17), vest, L)
	Util.box(torso, Vector3(0.34, 0.4, 0.14), Vector3(0, 0.32, 0.21), vest, L)
	Util.box(torso, Vector3(0.1, 0.04, 0.3), Vector3(0.2, 0.5, 0), vest, L)
	Util.box(torso, Vector3(0.1, 0.04, 0.3), Vector3(-0.2, 0.5, 0), vest, L)
	if team == 0:
		Util.box(torso, Vector3(0.14, 0.05, 0.005), Vector3(0, 0.45, -0.185), Mats.flat(Color(0.9, 0.9, 0.9), 0.5), L)
	else:
		Util.box(torso, Vector3(0.1, 0.1, 0.005), Vector3(0.12, 0.42, -0.185), Mats.flat(Color(0.7, 0.1, 0.1), 0.6), L)

	var head := _pivot(torso, Vector3(0, 0.55, 0), "head")
	Util.cyl(head, 0.05, 0.1, Vector3(0, 0.03, 0), skin, L)
	var hs := Util.sphere(head, 0.105, Vector3(0, 0.14, 0), skin, L)
	hs.scale = Vector3(0.9, 1.08, 1.0)
	var hd := Util.sphere(head, 0.135, Vector3(0, 0.165, 0.005), helmet, L, true)
	hd.scale = Vector3(1.0, 1.1, 1.08)
	Util.box(head, Vector3(0.27, 0.025, 0.05), Vector3(0, 0.165, -0.13), helmet, L)
	Util.box(head, Vector3(0.05, 0.05, 0.05), Vector3(0, 0.25, -0.1), black, L)
	Util.box(head, Vector3(0.22, 0.05, 0.05), Vector3(0, 0.135, -0.1), glass, L)
	Util.box(head, Vector3(0.2, 0.085, 0.18), Vector3(0, 0.065, -0.015), black, L)
	Util.box(head, Vector3(0.015, 0.06, 0.1), Vector3(0.125, 0.12, 0.0), black, L)
	Util.box(head, Vector3(0.015, 0.06, 0.1), Vector3(-0.125, 0.12, 0.0), black, L)

	for side in [-1.0, 1.0]:
		var sn := "l" if side < 0 else "r"
		var up := _pivot(torso, Vector3(side * 0.27, 0.46, 0), "up_" + sn)
		Util.capsule(up, 0.065, 0.36, Vector3(0, -0.14, 0), uni, L)
		Util.box(up, Vector3(0.14, 0.1, 0.14), Vector3(0, 0.0, 0), vest, L)
		var fore := _pivot(up, Vector3(0, -0.28, 0), "fore_" + sn)
		Util.capsule(fore, 0.055, 0.32, Vector3(0, -0.13, 0), uni, L)
		Util.box(fore, Vector3(0.1, 0.07, 0.1), Vector3(0, 0.0, 0.0), black, L)
		Util.sphere(fore, 0.058, Vector3(0, -0.29, 0), black, L)
		var th := _pivot(pelvis, Vector3(side * 0.1, -0.08, 0), "thigh_" + sn)
		Util.capsule(th, 0.09, 0.52, Vector3(0, -0.21, 0), uni, L)
		var sh := _pivot(th, Vector3(0, -0.45, 0), "shin_" + sn)
		Util.capsule(sh, 0.07, 0.48, Vector3(0, -0.2, 0), uni, L)
		Util.box(sh, Vector3(0.12, 0.12, 0.1), Vector3(0, 0.0, -0.06), black, L)
		Util.box(sh, Vector3(0.11, 0.12, 0.29), Vector3(0, -0.37, -0.05), boot, L)
		Util.box(sh, Vector3(0.1, 0.15, 0.1), Vector3(0, -0.3, 0.0), boot, L)

	if has_custom and custom_mesh != null:
		for child in model.find_children("*", "MeshInstance3D", true, false):
			if child != custom_mesh and not custom_mesh.is_ancestor_of(child):
				child.visible = false


func equip(i: int) -> void:
	cur = clampi(i, 0, weapons.size() - 1)
	reloading = false
	if weapon_node != null and is_instance_valid(weapon_node):
		weapon_node.queue_free()
	var id := weapons[cur]
	var d: Dictionary = Weapons.DATA[id]
	weapon_node = Weapons.build(id, model_layer)
	if hand_attach != null and custom_mesh != null:
		hand_attach.add_child(weapon_node)
		var inv_s := 1.0 / maxf(0.0001, custom_mesh.scale.x)
		weapon_node.scale = Vector3.ONE * inv_s
		weapon_node.position = Vector3(0.02, 0.08, 0.03) * inv_s
		weapon_node.rotation_degrees = Vector3(-90.0, 180.0, 0.0)
	else:
		var torso: Node3D = parts["torso"]
		torso.add_child(weapon_node)
		weapon_node.position = d["wpos"]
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
	Sfx.play3d(game, "click", global_position + Vector3(0, 1.2, 0), -6.0, 30.0, 5.0)


func _finish_reload() -> void:
	reloading = false
	var id := weapons[cur]
	var need := int(Weapons.DATA[id]["mag"]) - int(ammo[id])
	var take := mini(need, int(reserve[id]))
	ammo[id] += take
	reserve[id] -= take
	Sfx.play3d(game, "click", global_position + Vector3(0, 1.2, 0), -4.0, 30.0, 5.0)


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


func _play_mixamo(aname: String, speed_scale := 1.0, force_restart := false) -> void:
	if anim_player == null or not anim_player.has_animation(aname):
		return
	if cur_anim != aname or force_restart:
		cur_anim = aname
		anim_player.play(aname, 0.15, speed_scale)
	else:
		anim_player.speed_scale = speed_scale


func get_head_hit_duration() -> float:
	if anim_player != null and anim_player.has_animation("hit_head"):
		return anim_player.get_animation("hit_head").length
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

	if anim_player != null and alive and anim_player.has_animation("walk"):
		if head_hit_lock_t > 0.0:
			pass
		elif speed_h > 4.6:
			_play_mixamo("run", clampf(speed_h / 6.2, 0.85, 1.35))
		elif speed_h > 0.25:
			var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
			var move_dir := Vector3(velocity.x, 0.0, velocity.z).normalized()
			if fwd.dot(move_dir) < -0.25:
				_play_mixamo("walk_back", clampf(speed_h / 3.0, 0.75, 1.3))
			else:
				_play_mixamo("walk", clampf(speed_h / 3.5, 0.75, 1.3))
		else:
			if cur_anim != "walk":
				_play_mixamo("walk", 0.0)
			else:
				anim_player.speed_scale = 0.0
	elif custom_mesh != null and not has_valid_anims and alive:
		# Лёгкое покачивание корпуса при ходьбе, если у Sketchfab-модели нет костей Mixamo
		custom_mesh.position.y = absf(sin(phase)) * 0.03 * amp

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


func on_fired(_d: Dictionary) -> void:
	pass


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
		_play_mixamo("hit_head", 1.0, true)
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
	if anim_player != null and anim_player.has_animation("die"):
		_play_mixamo("die", 1.0, true)
	Ragdoll.spawn(self, impulse, head)
	weapon_node = null
	muzzle = null
	flash_root = null
	on_died_local()
	died.emit(self, killer, wid, head)


func on_died_local() -> void:
	pass
