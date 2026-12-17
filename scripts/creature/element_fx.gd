extends Node3D

var pieces: Array[MeshInstance3D] = []
var element: int
var settings: Dictionary
var radius: float
var height: float
var center: Vector3

func setup(p: Dictionary) -> void:
	settings = p.duplicate()
	element = int(p.element)
	radius = 0.55 * float(p.bulk)
	height = 0.85 * float(p.bulk)
	center = Vector3(0, 0.15, 0)
	var colors := [Color.WHITE, Color("ff7b24"), Color("43cfff"), Color("76c83c"), Color("ffe45c"), Color("b5efff"), Color("94704c"), Color("6a3699"), Color("fff2ad"), Color("bc85ff"), Color("92d52b")]
	var tint: Color = colors[element].lerp(p.accent, 0.15)
	var count := clampi(roundi(10.0 * float(p.get("effect_density", 1.0))), 3, 20)
	for i in count:
		var item := MeshInstance3D.new()
		item.set_meta("creature_element_fx", true)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = tint.lerp(Color.WHITE, 0.25 if i % 3 == 0 else 0.0)
		mat.roughness = 0.4
		mat.emission_enabled = element not in [3, 6]
		mat.emission = mat.albedo_color
		mat.emission_energy_multiplier = 1.1
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		item.material_override = mat
		match element:
			1, 7, 10:
				var quad := QuadMesh.new()
				quad.size = Vector2(0.30, 0.48) if element == 1 else Vector2(0.40, 0.40)
				item.mesh = quad
				mat.albedo_texture = _cloud_texture(element)
				mat.albedo_color = Color.WHITE
				mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				mat.emission_enabled = false
				mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			2:
				if i % 3 == 0:
					var ring := TorusMesh.new()
					ring.inner_radius = 0.095
					ring.outer_radius = 0.12
					ring.rings = 24
					ring.ring_segments = 8
					item.mesh = ring
				else:
					var drop := SphereMesh.new()
					drop.radius = 0.035
					drop.height = 0.12
					item.mesh = drop
				mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				mat.albedo_color.a = 0.75
				mat.roughness = 0.12
			4:
				item.mesh = ImmediateMesh.new()
				mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			3:
				item.mesh = _leaf()
			5:
				item.mesh = _snowflake()
			6:
				var rock := SphereMesh.new()
				rock.radial_segments = 5
				rock.rings = 2
				rock.radius = 0.075
				rock.height = 0.11
				item.mesh = rock
			8:
				item.mesh = _spark()
			_:
				item.mesh = _shard(false)
		add_child(item)
		pieces.append(item)

func _leaf() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var a := Vector3(0, -0.10, 0)
	var b := Vector3(0, 0.10, 0)
	var mid := Vector3(0, 0, 0.025)
	for side in [-1.0, 1.0]:
		var edge := Vector3(0.055 * side, 0, 0)
		for v in [a, edge, mid, mid, edge, b]:
			st.add_vertex(v)
	st.generate_normals()
	return st.commit()

func _shard(star: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 8 if star else 5
	for i in n:
		var a := TAU * i / n
		var b := TAU * (i + 1) / n
		var r := 0.035 if not star or i % 2 == 0 else 0.012
		var q := 0.035 if not star or (i + 1) % 2 == 0 else 0.012
		var v1 := Vector3(cos(a)*r, 0, sin(a)*r)
		var v2 := Vector3(cos(b)*q, 0, sin(b)*q)
		for v in [Vector3(0, 0.13, 0), v1, v2, Vector3(0, -0.07, 0), v2, v1]:
			st.add_vertex(v)
	st.generate_normals()
	return st.commit()

var cloud_cache: Dictionary = {}

func _cloud_texture(kind: int) -> ImageTexture:
	if cloud_cache.has(kind):
		return cloud_cache[kind] as ImageTexture
	var img := Image.create(96, 96, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.seed = 391 + kind
	noise.frequency = 0.055
	for y in 96:
		for x in 96:
			var u := (float(x) + 0.5) / 48.0 - 1.0
			var v := (float(y) + 0.5) / 96.0
			var n := noise.get_noise_2d(x, y)
			var alpha: float
			var color: Color
			if kind == 1:
				var width: float = 0.72 * pow(v, 0.8) * sin(PI * v * 0.85)
				var bend := sin(v * 8.0) * 0.16 * (1.0-v)
				var core := absf(u-bend+n*0.12) / maxf(width, 0.025)
				alpha = (1.0-smoothstep(0.45, 1.0, core)) * smoothstep(0.0, 0.15, v) * (1.0-smoothstep(0.82, 1.0, v))
				color = Color("ff3910").lerp(Color("fff4a0"), clampf((1.0-core)*v*1.7, 0.0, 1.0))
			else:
				var d := Vector2(u, v*2.0-1.0).length()
				alpha = (1.0-smoothstep(0.15, 0.98, d)) * clampf(0.55+n*1.4, 0.0, 1.0)
				color = Color("241132").lerp(Color("9b65c8"), clampf(n+0.4, 0.0, 1.0)) if kind == 7 else Color("36651c").lerp(Color("c3ef48"), clampf(n+0.5, 0.0, 1.0))
				alpha *= 0.75 if kind == 7 else 0.55
			color.a = alpha
			img.set_pixel(x, y, color)
	var texture := ImageTexture.create_from_image(img)
	cloud_cache[kind] = texture
	return texture

func _bar(st: SurfaceTool, a: Vector3, b: Vector3, width: float) -> void:
	var w := (b-a).cross(Vector3.BACK).normalized()*width
	for v in [a-w, a+w, b+w, a-w, b+w, b-w]:
		st.add_vertex(v)

func _snowflake() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 6:
		var angle := TAU*float(i)/6.0
		var d := Vector3(cos(angle), sin(angle), 0)
		_bar(st, Vector3.ZERO, d*0.12, 0.006)
		for side in [-1.0, 1.0]:
			var branch: float = angle + PI + float(side)*0.85
			_bar(st, d*0.085, d*0.085+Vector3(cos(branch),sin(branch),0)*0.043, 0.004)
	st.generate_normals()
	return st.commit()

func _spark() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 8:
		var a := TAU*float(i)/8.0
		var b := TAU*float(i+1)/8.0
		var r := 0.12 if i%2 == 0 else 0.023
		var q := 0.12 if i%2 != 0 else 0.023
		for v in [Vector3.ZERO, Vector3(cos(a)*r,sin(a)*r,0), Vector3(cos(b)*q,sin(b)*q,0)]:
			st.add_vertex(v)
	st.generate_normals()
	return st.commit()

func _ribbon(item: MeshInstance3D, phase: float, life: float) -> void:
	var mesh := item.mesh as ImmediateMesh
	mesh.clear_surfaces()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var last := Vector3.ZERO
	for j in range(1, 7):
		var t := float(j)/6.0
		var point := Vector3(sin(float(j)*13.7+floor(phase*4.0))*0.10, t*0.42, cos(float(j)*8.3+floor(phase*4.0))*0.08)
		for axis in [Vector3.RIGHT, Vector3.BACK]:
			var w: Vector3 = axis*0.005
			for v in [last-w,last+w,point+w,last-w,point+w,point-w]:
				mesh.surface_add_vertex(v)
			if j == 2 or j == 4:
				var tip := point + Vector3(0.09*sin(phase+j),0.10,0.07)
				for v in [point-w,point+w,tip+w,point-w,tip+w,tip-w]:
					mesh.surface_add_vertex(v)
		last = point
	mesh.surface_end()

func sample(time: float, clip: String, duration: float) -> void:
	var strength := float(settings.get("effect_strength", 1.0))
	var speed := float(settings.get("effect_speed", 1.0))
	var size := float(settings.get("effect_size", 1.0))
	var mode := int(settings.get("effect_mode", 0))
	var combat := clip in ["Cast", "Attack", "Heavy Attack", "Bite", "Guard"]
	visible = mode != 2 and (mode != 1 or combat)
	var burst := sin(PI*clampf(time/maxf(duration, 0.01), 0.0, 1.0)) if combat else 0.0
	for i in pieces.size():
		var item := pieces[i]
		var phase := time*speed*2.0 + TAU*float(i)/pieces.size()
		var life := fposmod(time*speed*0.65 + float(i)/pieces.size(), 1.0)
		var r := radius * (1.0 + 0.45*burst) * size
		var y := sin(phase*1.5)*height*0.4
		if element in [1, 7, 10]:
			y = (life-0.35)*height
		elif element in [2, 5]:
			y = (0.7-life)*height
		item.position = center + Vector3(cos(phase)*r, y, sin(phase)*r)
		item.rotation = Vector3(phase*0.4, -phase, sin(phase)*0.5) if element not in [1, 4, 7, 10] else Vector3(0, phase, 0)
		item.scale = Vector3.ONE * size * strength * (0.65+0.35*sin(PI*life)) * (1.0+0.6*burst)
		if item.mesh is ImmediateMesh:
			_ribbon(item, phase, life)
