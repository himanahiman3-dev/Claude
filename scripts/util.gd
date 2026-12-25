class_name Util
extends RefCounted
## Вспомогательные функции построения примитивов.

## Базис, у которого локальная ось +Y направлена в y.
static func basis_y(y: Vector3) -> Basis:
	y = y.normalized()
	var ref := Vector3(0, 0, 1)
	if absf(y.dot(ref)) > 0.99:
		ref = Vector3(1, 0, 0)
	var x := y.cross(ref).normalized()
	var z := x.cross(y).normalized()
	return Basis(x, y, z)


static func box(parent: Node, size: Vector3, pos: Vector3, mat: Material, layer := 1) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = size
	mi.mesh = m
	mi.position = pos
	mi.material_override = mat
	mi.layers = layer
	parent.add_child(mi)
	return mi


## Цилиндр вдоль оси Y (или вдоль Z, если along_z).
static func cyl(parent: Node, radius: float, height: float, pos: Vector3, mat: Material, layer := 1, along_z := false, segs := 16) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := CylinderMesh.new()
	m.top_radius = radius
	m.bottom_radius = radius
	m.height = height
	m.radial_segments = segs
	m.rings = 1
	mi.mesh = m
	mi.position = pos
	if along_z:
		mi.rotation_degrees.x = 90.0
	mi.material_override = mat
	mi.layers = layer
	parent.add_child(mi)
	return mi


static func sphere(parent: Node, radius: float, pos: Vector3, mat: Material, layer := 1, hemi := false, segs := 20) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius if hemi else radius * 2.0
	m.is_hemisphere = hemi
	m.radial_segments = segs
	m.rings = segs / 2
	mi.mesh = m
	mi.position = pos
	mi.material_override = mat
	mi.layers = layer
	parent.add_child(mi)
	return mi


static func capsule(parent: Node, radius: float, height: float, pos: Vector3, mat: Material, layer := 1) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := CapsuleMesh.new()
	m.radius = radius
	m.height = height
	m.radial_segments = 14
	m.rings = 4
	mi.mesh = m
	mi.position = pos
	mi.material_override = mat
	mi.layers = layer
	parent.add_child(mi)
	return mi


## Цилиндр между двумя точками (рука, трубка и т.п.)
static func segment(parent: Node, a: Vector3, b: Vector3, radius: float, mat: Material, layer := 1) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := CylinderMesh.new()
	m.top_radius = radius
	m.bottom_radius = radius
	m.height = a.distance_to(b)
	m.radial_segments = 10
	m.rings = 1
	mi.mesh = m
	mi.material_override = mat
	mi.layers = layer
	parent.add_child(mi)
	mi.transform = Transform3D(basis_y(b - a), (a + b) * 0.5)
	return mi
