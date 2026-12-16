extends RefCounted
## Continuous segmented armour relief, baked into each existing body part.
## No separate plates, extra draw calls, or shader-specific export dependency.
static func apply(item: MeshInstance3D, depth_factor: float = 1.0) -> void:
	var source: Mesh = item.mesh
	var scale_abs: Vector3 = item.scale.abs()
	var box: AABB = source.get_aabb()
	var extent: Vector3 = box.size * scale_abs
	var narrow: float = minf(extent.x, minf(extent.y, extent.z))
	if narrow < 0.075 or source.get_surface_count() != 1:
		return
	var axis: int = 2
	if extent.y > extent.z and extent.y >= extent.x:
		axis = 1
	elif extent.x > extent.z:
		axis = 0
	var span: float = extent[axis]
	var bands: int = clampi(roundi(span / 0.23), 3, 8)
	var depth: float = minf(0.018, narrow * 0.045) * depth_factor
	var arrays: Array = source.surface_get_arrays(0)
	if arrays[Mesh.ARRAY_NORMAL] == null:
		return
	var vertices: Array = Array(arrays[Mesh.ARRAY_VERTEX])
	var normals: Array = Array(arrays[Mesh.ARRAY_NORMAL])
	if vertices.size() != normals.size():
		return
	var indices := PackedInt32Array()
	if arrays[Mesh.ARRAY_INDEX] != null:
		indices = arrays[Mesh.ARRAY_INDEX]
	if indices.is_empty():
		for i in range(vertices.size()):
			indices.append(i)
	if indices.size() % 3 != 0:
		return
	for level in range(2):
		if indices.size() * 4 > 120000:
			break
		var edges: Dictionary = {}
		var next := PackedInt32Array()
		for i in range(0, indices.size(), 3):
			var a: int = indices[i]
			var b: int = indices[i + 1]
			var c: int = indices[i + 2]
			var ab: int = _mid(a, b, vertices, normals, edges)
			var bc: int = _mid(b, c, vertices, normals, edges)
			var ca: int = _mid(c, a, vertices, normals, edges)
			next.append_array(PackedInt32Array([a, ab, ca, ab, b, bc, ca, bc, c, ab, bc, ca]))
		indices = next
	var direction := Vector3.ZERO
	direction[axis] = 1.0
	for i in range(vertices.size()):
		var p: Vector3 = vertices[i]
		var original_normal: Vector3 = normals[i]
		var n: Vector3 = (original_normal / scale_abs).normalized()
		var t: float = clampf((p[axis] - box.position[axis]) / box.size[axis], 0.0, 1.0)
		var h: float = _profile(t, bands)
		var slope: float = (_profile(t + 0.0005, bands) - _profile(t - 0.0005, bands)) * depth / (0.001 * span)
		var tangent: Vector3 = direction - n * direction.dot(n)
		vertices[i] = p + n * (h * depth) / scale_abs
		normals[i] = ((n - tangent * slope) * scale_abs).normalized()
	var output: Array = []
	output.resize(Mesh.ARRAY_MAX)
	output[Mesh.ARRAY_VERTEX] = PackedVector3Array(vertices)
	output[Mesh.ARRAY_NORMAL] = PackedVector3Array(normals)
	output[Mesh.ARRAY_INDEX] = indices
	var shell := ArrayMesh.new()
	shell.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, output)
	item.mesh = shell

static func _profile(t: float, bands: int) -> float:
	# Broad curved plates, narrow recessed seams, smooth ends at joints.
	var u: float = fposmod(t * float(bands), 1.0)
	var crown: float = smoothstep(0.0, 0.19, u) * (1.0 - smoothstep(0.78, 1.0, u))
	var fade: float = smoothstep(0.0, 0.09, t) * (1.0 - smoothstep(0.91, 1.0, t))
	return crown * fade

static func _mid(a: int, b: int, v: Array, n: Array, edges: Dictionary) -> int:
	var key := Vector2i(mini(a, b), maxi(a, b))
	if edges.has(key):
		return int(edges[key])
	var i: int = v.size()
	v.append((v[a] + v[b]) * 0.5)
	n.append((n[a] + n[b]).normalized())
	edges[key] = i
	return i
