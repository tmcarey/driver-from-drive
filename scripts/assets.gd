class_name Assets
extends RefCounted
## Static asset cache: car scenes and AABBs, prop mesh parts for MultiMesh, textures, sounds.

static var _scenes := {}
static var _aabbs := {}
static var _parts := {}
static var _tex := {}
static var _sfx := {}


static func car_scene(n: String) -> PackedScene:
	return scene("res://assets/cars/%s.glb" % n)


static func scene(path: String) -> PackedScene:
	if not _scenes.has(path):
		_scenes[path] = load(path)
	return _scenes[path]


static func car_aabb(n: String) -> AABB:
	if not _aabbs.has(n):
		var s: Node3D = car_scene(n).instantiate()
		var ab = AABB()
		var first = true
		for m in s.find_children("*", "MeshInstance3D", true, false):
			var a: AABB = (m as MeshInstance3D).transform * (m as MeshInstance3D).get_aabb()
			if first:
				ab = a
				first = false
			else:
				ab = ab.merge(a)
		s.free()
		_aabbs[n] = ab
	return _aabbs[n]


## Returns [[Mesh, Transform3D], ...] for every MeshInstance3D in a glb, relative to its root.
static func parts(path: String) -> Array:
	if not _parts.has(path):
		var s: Node3D = scene(path).instantiate()
		var out = []
		for m in s.find_children("*", "MeshInstance3D", true, false):
			var mi = m as MeshInstance3D
			var xf = Transform3D.IDENTITY
			var n: Node = mi
			while n != null and n != s:
				xf = (n as Node3D).transform * xf
				n = n.get_parent()
			out.append([mi.mesh, xf])
		s.free()
		_parts[path] = out
	return _parts[path]


static func tex(name: String) -> Texture2D:
	if not _tex.has(name):
		_tex[name] = load("res://assets/fx/%s.png" % name)
	return _tex[name]


static func sfx(name: String) -> AudioStream:
	if not _sfx.has(name):
		_sfx[name] = load("res://assets/sfx/%s.ogg" % name)
	return _sfx[name]
