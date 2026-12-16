extends RefCounted
## Bake shallow scale relief into the existing mesh, in part-local space.
## No shader dependency or detached scale objects.
static var height_image: Image

static func apply(item: MeshInstance3D, depth_factor: float = 1.0, texture_factor: float = 1.0) -> void:
	if height_image == null:
		var tex := load("res://textures/creature/5_height.png") as Texture2D
		if tex == null:
			return
		height_image = tex.get_image()
		if height_image.is_compressed():
			if height_image.decompress() != OK:
				height_image = null
				return
	var size: Vector3 = item.scale.abs()
	var bounds: Vector3 = item.mesh.get_aabb().size * size
	var smallest: float = minf(bounds.x, minf(bounds.y, bounds.z))
	if smallest < 0.075:
		return
	var depth: float = minf(0.012, smallest * 0.035) * depth_factor
	var result := ArrayMesh.new()
	for s in range(item.mesh.get_surface_count()):
		var a: Array = item.mesh.surface_get_arrays(s)
		var v: Array = Array(a[Mesh.ARRAY_VERTEX])
		var n: Array = Array(a[Mesh.ARRAY_NORMAL])
		if n.size() != v.size():
			return
		var ix := PackedInt32Array()
		if a[Mesh.ARRAY_INDEX] != null:
			ix = a[Mesh.ARRAY_INDEX]
		if ix.is_empty():
			for i in range(v.size()):
				ix.append(i)
		if ix.size() % 3 != 0:
			return
		# Bound subdivision cost per body part; preserve the original topology.
		for level in range(2):
			if ix.size() * 4 > 120000:
				break
			var edges: Dictionary = {}
			var next := PackedInt32Array()
			for i in range(0, ix.size(), 3):
				var p: int = ix[i]
				var q: int = ix[i + 1]
				var r: int = ix[i + 2]
				var pq: int = _midpoint(p, q, v, n, edges)
				var qr: int = _midpoint(q, r, v, n, edges)
				var rp: int = _midpoint(r, p, v, n, edges)
				next.append_array(PackedInt32Array([p, pq, rp, pq, q, qr, rp, qr, r, pq, qr, rp]))
			ix = next
		for i in range(v.size()):
			var normal: Vector3 = n[i].normalized()
			var w: Vector3 = normal.abs()
			w = w * w
			w /= maxf(w.x + w.y + w.z, 0.001)
			var pos: Vector3 = v[i] * 1.5 * texture_factor
			var h: float = _sample(Vector2(pos.z, pos.y)) * w.x + _sample(Vector2(pos.x, pos.z)) * w.y + _sample(Vector2(pos.x, pos.y)) * w.z
			var physical_normal: Vector3 = (normal / size).normalized()
			v[i] += physical_normal * (h - 0.35) * depth / size
		# Keep original smooth normals to avoid seams between UV splits and caps.
		# The existing normal map supplies fine-scale lighting detail.
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array(v)
		arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array(n)
		arrays[Mesh.ARRAY_INDEX] = ix
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	item.mesh = result

static func _midpoint(a: int, b: int, v: Array, n: Array, edges: Dictionary) -> int:
	var key := Vector2i(mini(a, b), maxi(a, b))
	if edges.has(key):
		return int(edges[key])
	var index: int = v.size()
	v.append((v[a] + v[b]) * 0.5)
	n.append((n[a] + n[b]).normalized())
	edges[key] = index
	return index

static func _sample(uv: Vector2) -> float:
	var x: float = fposmod(uv.x, 1.0) * height_image.get_width()
	var y: float = fposmod(uv.y, 1.0) * height_image.get_height()
	var ix: int = int(x)
	var iy: int = int(y)
	var nx: int = (ix + 1) % height_image.get_width()
	var ny: int = (iy + 1) % height_image.get_height()
	return lerpf(lerpf(height_image.get_pixel(ix, iy).r, height_image.get_pixel(nx, iy).r, x - ix), lerpf(height_image.get_pixel(ix, ny).r, height_image.get_pixel(nx, ny).r, x - ix), y - iy)
