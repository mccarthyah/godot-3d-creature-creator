extends RefCounted

# One combined relief mesh per body part; no changes to the source mesh.
static func attach(item: MeshInstance3D, style: int, _tint: Color) -> void:
	var scale_abs: Vector3 = item.scale.abs()
	if minf(scale_abs.x, minf(scale_abs.y, scale_abs.z)) < 0.001:
		return
	var bounds: Vector3 = item.mesh.get_aabb().size * scale_abs
	if minf(bounds.x, minf(bounds.y, bounds.z)) < 0.075:
		return
	var spacing: float = 0.105 if style == 4 else (0.115 if style == 5 else 0.17)
	spacing = minf(spacing, maxf(0.045, bounds.length() * 0.18))
	var rng := RandomNumberGenerator.new()
	rng.seed = 137 + style
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var points: Array[Vector3] = []
	var budget: int = 180
	for surface in range(item.mesh.get_surface_count()):
		var arrays: Array = item.mesh.surface_get_arrays(surface)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] if arrays[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var count: int = indices.size() if not indices.is_empty() else verts.size()
		var triangles: Array[Vector3i] = []
		var cumulative: Array[float] = []
		var area: float = 0.0
		for i in range(0, count - 2, 3):
			var a: int = indices[i] if not indices.is_empty() else i
			var b: int = indices[i + 1] if not indices.is_empty() else i + 1
			var c: int = indices[i + 2] if not indices.is_empty() else i + 2
			var weight: float = ((verts[b] - verts[a]) * scale_abs).cross((verts[c] - verts[a]) * scale_abs).length() * 0.5
			if weight < 0.00000001:
				continue
			area += weight
			triangles.append(Vector3i(a, b, c))
			cumulative.append(area)
		if area <= 0.0:
			continue
		var target: int = mini(budget, maxi(1, int(area / (spacing * spacing))))
		var accepted: int = 0
		for attempt in range(target * 12):
			if accepted >= target or points.size() >= budget:
				break
			var idx: int = mini(cumulative.bsearch(rng.randf() * area), triangles.size() - 1)
			var tri: Vector3i = triangles[idx]
			var u: float = sqrt(rng.randf())
			var v: float = rng.randf()
			var weights := Vector3(1.0 - u, u * (1.0 - v), u * v)
			var center: Vector3 = (verts[tri.x] * weights.x + verts[tri.y] * weights.y + verts[tri.z] * weights.z) * scale_abs
			var close: bool = false
			for other in points:
				if center.distance_squared_to(other) < spacing * spacing * 0.48:
					close = true
					break
			if close:
				continue
			var normal: Vector3
			if normals.size() == verts.size():
				normal = ((normals[tri.x] * weights.x + normals[tri.y] * weights.y + normals[tri.z] * weights.z) / scale_abs).normalized()
			else:
				normal = ((verts[tri.z] - verts[tri.x]) * scale_abs).cross((verts[tri.y] - verts[tri.x]) * scale_abs).normalized()
			if normal.length_squared() < 0.5:
				continue
			points.append(center)
			accepted += 1
			var flow: Vector3 = Vector3.BACK - normal * normal.dot(Vector3.BACK)
			if flow.length_squared() < 0.01:
				flow = Vector3.DOWN - normal * normal.dot(Vector3.DOWN)
			flow = flow.normalized()
			var across: Vector3 = flow.cross(normal).normalized()
			var radius: float = spacing * rng.randf_range(0.40, 0.53)
			_emit_detail(st, center, normal, across, flow, radius, style, scale_abs)
	if points.is_empty():
		return
	st.index()
	st.generate_normals()
	var relief := MeshInstance3D.new()
	relief.name = "SurfaceRelief"
	relief.mesh = st.commit()
	# Share the original material and local coordinate system so triplanar
	# colour, roughness and texture scale match the body underneath.
	relief.material_override = item.material_override
	item.add_child(relief)

static func _emit_detail(st: SurfaceTool, center: Vector3, n: Vector3, x: Vector3, y: Vector3, r: float, style: int, scale_abs: Vector3) -> void:
	# Low relief, with buried edges and a broad rounded crown, not spikes.
	var sides: int = 12 if style == 4 else (10 if style == 5 else 6)
	var width: float = 0.48 if style == 4 else 0.95
	var length: float = 1.65 if style == 4 else (1.12 if style == 5 else 0.95)
	var height: float = 0.14 if style == 4 else (0.13 if style == 5 else 0.19)
	var rings: Array[PackedVector3Array] = []
	for row in range(3):
		var fraction: float = [1.0, 0.72, 0.34][row]
		var lift: float = [-0.20, height * 0.55, height][row]
		var ring := PackedVector3Array()
		for i in range(sides):
			var angle: float = TAU * float(i) / float(sides)
			var along: float = sin(angle) * length * fraction
			var taper: float = 1.0 - 0.35 * sin(angle) if style == 4 else 1.0
			var drift: float = (1.0 - fraction) * 0.35 if style == 4 else 0.0
			ring.append(center + x * cos(angle) * r * width * fraction * taper + y * r * (along + drift) + n * r * lift)
		rings.append(ring)
	for row in range(2):
		for i in range(sides):
			var j: int = (i + 1) % sides
			_triangle(st, rings[row][i], rings[row][j], rings[row + 1][j], n, scale_abs)
			_triangle(st, rings[row][i], rings[row + 1][j], rings[row + 1][i], n, scale_abs)
	var crown: Vector3 = center + n * r * height + y * r * (0.35 if style == 4 else 0.0)
	for i in range(sides):
		_triangle(st, rings[2][i], rings[2][(i + 1) % sides], crown, n, scale_abs)

static func _triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward: Vector3, scale_abs: Vector3) -> void:
	if (b - a).cross(c - a).dot(outward) > 0.0:
		var swap: Vector3 = b
		b = c
		c = swap
	for point in [a, b, c]:
		st.add_vertex(point / scale_abs)
