extends RefCounted
## Portable GLB fallback: bake triplanar albedo into vertex colours.
## Normal/roughness/AO maps need a separate UV-atlas baker.
static func bake(item: MeshInstance3D) -> void:
	var mat := item.material_override as StandardMaterial3D
	if mat == null or not mat.uv1_triplanar or mat.albedo_texture == null:
		return
	var img := mat.albedo_texture.get_image()
	if img.is_compressed() and img.decompress() != OK:
		return
	var result := ArrayMesh.new()
	for surface in item.mesh.get_surface_count():
		var arrays: Array = item.mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		if arrays[Mesh.ARRAY_NORMAL] == null:
			return
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var colors := PackedColorArray()
		for i in vertices.size():
			var p: Vector3 = vertices[i] * mat.uv1_scale
			var w := normals[i].abs()
			w /= maxf(0.0001, w.x + w.y + w.z)
			var tint := mat.albedo_color
			if mat.vertex_color_use_as_albedo and arrays[Mesh.ARRAY_COLOR] != null:
				tint *= arrays[Mesh.ARRAY_COLOR][i]
			var c := _sample(img, Vector2(p.z, p.y)) * w.x + _sample(img, Vector2(p.x, p.z)) * w.y + _sample(img, Vector2(p.x, p.y)) * w.z
			c.a = 1.0
			colors.append(c * tint)
		arrays[Mesh.ARRAY_COLOR] = colors
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var portable := mat.duplicate() as StandardMaterial3D
	portable.albedo_color = Color.WHITE
	portable.albedo_texture = null
	portable.vertex_color_use_as_albedo = true
	portable.uv1_triplanar = false
	portable.normal_enabled = false
	portable.normal_texture = null
	portable.roughness_texture = null
	portable.ao_enabled = false
	portable.ao_texture = null
	portable.metallic_texture = null
	portable.roughness = 0.65
	item.mesh = result
	item.material_override = portable

static func _sample(img: Image, uv: Vector2) -> Color:
	return img.get_pixel(int(fposmod(uv.x, 1.0) * img.get_width()), int(fposmod(uv.y, 1.0) * img.get_height()))
