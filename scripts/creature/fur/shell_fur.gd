extends RefCounted

const ShellShader = preload("res://scripts/creature/fur/shell.gdshader")

static func attach(item: MeshInstance3D, tint: Color, length_factor: float = 1.0, density_factor: float = 1.0) -> void:
	var scale_abs: Vector3 = item.scale.abs()
	if minf(scale_abs.x, minf(scale_abs.y, scale_abs.z)) < 0.001:
		return
	var bounds: Vector3 = item.mesh.get_aabb().size * scale_abs
	var shortest: float = minf(bounds.x, minf(bounds.y, bounds.z))
	if shortest < 0.075:
		return
	var base := item.material_override as StandardMaterial3D
	if base == null or base.albedo_texture == null:
		return
	var length: float = clampf(shortest * 0.13, 0.012, 0.065) * length_factor
	for layer in range(1, 13):
		var shell := MeshInstance3D.new()
		shell.name = "FurShell_%02d" % layer
		shell.set_meta("creature_fur_shell", true)
		shell.mesh = item.mesh
		shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shell.extra_cull_margin = length / minf(scale_abs.x, minf(scale_abs.y, scale_abs.z))
		var mat := ShaderMaterial.new()
		mat.shader = ShellShader
		mat.set_shader_parameter("density", 110.0 * density_factor)
		mat.set_shader_parameter("texture_scale", base.uv1_scale.x)
		mat.set_shader_parameter("h", float(layer) / 13.0)
		mat.set_shader_parameter("fur_length", length)
		mat.set_shader_parameter("part_scale", scale_abs)
		mat.set_shader_parameter("color", tint)
		mat.set_shader_parameter("use_vertex_tint", base.vertex_color_use_as_albedo)
		mat.set_shader_parameter("albedo_texture", base.albedo_texture)
		shell.material_override = mat
		item.add_child(shell)
		if item.skin != null:
			var skeleton := item.get_node_or_null(item.skeleton)
			if skeleton != null:
				shell.skeleton = shell.get_path_to(skeleton)
				shell.skin = item.skin
