extends Node3D
## Rest-pose implicit surface + four-weight GPU skin. Existing articulation
## remains the driver; no remeshing is done during animation.
const Fur = preload("res://scripts/creature/fur/shell_fur.gd")
const TETS := [[0, 5, 1, 6], [0, 1, 2, 6], [0, 2, 3, 6], [0, 3, 7, 6], [0, 7, 4, 6], [0, 4, 5, 6]]
const CORNERS := [Vector3i(0,0,0), Vector3i(1,0,0), Vector3i(1,1,0), Vector3i(0,1,0), Vector3i(0,0,1), Vector3i(1,0,1), Vector3i(1,1,1), Vector3i(0,1,1)]
static var cached: Dictionary = {}
static var height_map: Image
var rig: Skeleton3D
var drivers: Array[Node3D] = []
var rest: Array[Transform3D] = []
var bone_boxes: Array[AABB] = []
var skin_items: Array[MeshInstance3D] = []
var shapes: Array[Dictionary] = []
var source_materials: Dictionary = {}
var grid: PackedFloat32Array
var dims: Vector3i
var origin: Vector3
var step: float
var smooth: float
var pts := PackedVector3Array()
var gradients := PackedVector3Array()
var triangles := PackedInt32Array()
var edges: Dictionary = {}

func build(root: Node3D, sources: Array[MeshInstance3D], options: Dictionary) -> bool:
	if sources.size() < 2:
		return false
	name = "OrganicSkin"
	root.add_child(self)
	drivers.append(root)
	rest.append(Transform3D.IDENTITY)
	smooth = 0.072 * float(options.get("body_blend", 1.0))
	if int(options.get("construction", 1)) == 2:
		smooth *= 0.7
	var total := AABB()
	var first := true
	var key_parts: Array = []
	for source in sources:
		var driver := source.get_parent() as Node3D
		if driver == null or source.mesh == null:
			continue
		var bone := drivers.find(driver)
		if bone < 0:
			bone = drivers.size()
			drivers.append(driver)
			rest.append(root.global_transform.affine_inverse() * driver.global_transform)
		var frame := root.global_transform.affine_inverse() * source.global_transform
		var box := source.mesh.get_aabb()
		var style := int(source.get_meta("organic_style", 0))
		var color: Color = source.get_meta("organic_color", Color.WHITE)
		var role: String = source.get_meta("organic_role", "")
		var mat := source.material_override as StandardMaterial3D
		source_materials[style] = mat
		var data := {"frame": frame, "box": box, "style": style, "color": color, "role": role, "bone": bone}
		key_parts.append([frame, box, style, color, role, bone, source.mesh.get_meta("organic_rows", []), source.mesh.get_meta("organic_sweep", [])])
		if source.mesh.has_meta("organic_sweep"):
			var curve: Array = source.mesh.get_meta("organic_sweep").duplicate()
			if role == "tail":
				var radii: Vector4 = curve[4]
				radii.x *= float(options.get("tail_root",1.0))
				curve[4] = radii
			_add_sweep(data, curve)
		else:
			if source.mesh.has_meta("organic_rows"):
				data.rows = source.mesh.get_meta("organic_rows")
			_add_shape(data)
	# Every analytic source has a conservative grid stamp envelope.
	for shape in shapes:
		var box: AABB = shape.stamp
		total = box if first else total.merge(box)
		first = false
	if first:
		return false
	var key: String = var_to_str([key_parts, smooth, options.get("markings",0), options.get("accent",Color.WHITE), options.get("texture_scale",1.0), options.get("relief_depth",1.0), options.get("tail_root",1.0)]).sha256_text()
	var baked: Dictionary
	if cached.has(key):
		baked = cached[key]
	else:
		# Bound worst-case cost for serpents/large tails, while retaining
		# enough resolution to catch smaller extremities.
		step = maxf(0.037, maxf(total.size.x, maxf(total.size.y,total.size.z))/86.0)
		while (total.size.x/step+3)*(total.size.y/step+3)*(total.size.z/step+3) > 235000.0:
			step *= 1.1
		origin = total.position - Vector3.ONE * step * 2.0
		dims = Vector3i((total.size/step).ceil()) + Vector3i(5,5,5)
		_stamp()
		_polygonize()
		if triangles.is_empty():
			return false
		baked = _make_arrays(options)
		if cached.size() >= 3:
			cached.clear()
		cached[key] = baked
	var meshes: Dictionary = baked.meshes
	if meshes.is_empty():
		return false
	bone_boxes.assign(baked.boxes)
	_make_rig()
	for style in meshes:
		var item := MeshInstance3D.new()
		item.name = "Skin_%d" % int(style)
		item.mesh = meshes[style]
		var mat := (source_materials[style] as StandardMaterial3D).duplicate() as StandardMaterial3D
		mat.albedo_color = Color.WHITE
		mat.vertex_color_use_as_albedo = true
		item.material_override = mat
		add_child(item)
		item.skeleton = item.get_path_to(rig)
		item.skin = _skin()
		skin_items.append(item)
		if int(style) == 4:
			Fur.attach(item, Color.WHITE, float(options.get("fur_length",1.0)), float(options.get("fur_density",1.0)))
	# Delete only designated soft parts after a valid replacement exists.
	for source in sources:
		source.free()
	shapes.clear()
	edges.clear()
	grid = PackedFloat32Array()
	pts = PackedVector3Array()
	gradients = PackedVector3Array()
	triangles = PackedInt32Array()
	update_pose()
	return true

func _add_shape(data: Dictionary) -> void:
	var frame: Transform3D = data.frame
	var box: AABB = data.box
	data.inverse = frame.affine_inverse()
	data.min_scale = minf(frame.basis.x.length(),minf(frame.basis.y.length(),frame.basis.z.length()))
	data.stamp = (frame * box).grow(smooth * 2.4 + 0.025)
	shapes.append(data)

func _add_sweep(data: Dictionary, curve: Array) -> void:
	var a: Vector3 = curve[0]
	var b: Vector3 = curve[1]
	var c: Vector3 = curve[2]
	var d: Vector3 = curve[3]
	var radii: Vector4 = curve[4]
	var flatten: float = curve[5]
	var frame: Transform3D = data.frame
	var steps := clampi(ceili((a.distance_to(b)+b.distance_to(c)+c.distance_to(d))/0.09), 5, 18)
	for i in steps:
		var t0 := float(i)/steps
		var t1 := float(i+1)/steps
		var start := a.bezier_interpolate(b,c,d,t0)
		var end := a.bezier_interpolate(b,c,d,t1)
		var axis := (end-start).normalized()
		if axis.length_squared() < 0.1:
			continue
		var sideways := axis.cross(Vector3.BACK)
		if sideways.length_squared() < 0.04:
			sideways = axis.cross(Vector3.UP)
		sideways = sideways.normalized()
		var cross := sideways.cross(axis).normalized()
		var proxy := data.duplicate()
		proxy.frame = frame * Transform3D(Basis(sideways,axis,cross), (start+end)*0.5)
		var r0: float = maxf(0.004,bezier_interpolate(radii.x,radii.y,radii.z,radii.w,t0))
		var r1: float = maxf(0.004,bezier_interpolate(radii.x,radii.y,radii.z,radii.w,t1))
		var half := start.distance_to(end)*0.5
		var widest := maxf(r0,r1)
		var r := Vector3(widest,half+widest,widest*flatten)
		proxy.box = AABB(-r,r*2)
		proxy.sweep_segment = Vector4(half,r0,r1,flatten)
		_add_shape(proxy)

func _distance(shape: Dictionary, p: Vector3) -> float:
	var local: Vector3 = shape.inverse * p
	var box: AABB = shape.box
	if shape.has("sweep_segment"):
		var seg: Vector4 = shape.sweep_segment
		var y := clampf(local.y,-seg.x,seg.x)
		var radius := lerpf(seg.y,seg.z,(y+seg.x)/maxf(seg.x*2,0.00001))
		var radial := Vector3(local.x,local.y-y,local.z/maxf(seg.w,0.05)).length()-radius
		return radial * float(shape.min_scale) * minf(1.0,seg.w)
	if shape.has("rows"):
		var rows: Array = shape.rows
		var lo := 0
		var hi := rows.size()-1
		var y := clampf(local.y, rows[0].y, rows[hi].y)
		while hi-lo > 1:
			var mid := (lo+hi)>>1
			if rows[mid].y <= y:
				lo = mid
			else:
				hi = mid
		var a: Vector4 = rows[lo]
		var b: Vector4 = rows[hi]
		var r := a.lerp(b, clampf((y-a.y)/maxf(b.y-a.y,0.00001),0,1))
		var rx := maxf(r.x,0.001)
		var rz := maxf(r.z,0.001)
		var radial := (Vector2(local.x/rx,(local.z-r.w)/rz).length()-1.0)*minf(rx,rz)
		var cap := absf(local.y-y)
		return (Vector2(maxf(radial,0.0),cap).length() if cap>0 else radial)*float(shape.min_scale)
	var r := box.size*0.5
	r = r.max(Vector3.ONE*0.001)
	var q := local-box.get_center()
	var k0 := (q/r).length()
	var k1 := (q/(r*r)).length()
	return (k0*(k0-1.0)/k1 if k1>0.00001 else -minf(r.x,minf(r.y,r.z))) * float(shape.min_scale)

func _idx(x: int,y: int,z: int) -> int:
	return x+dims.x*(y+dims.y*z)

func _pos(id: int) -> Vector3:
	@warning_ignore("integer_division")
	return origin+Vector3(id%dims.x,(id/dims.x)%dims.y,id/(dims.x*dims.y))*step

func _stamp() -> void:
	grid.resize(dims.x*dims.y*dims.z)
	grid.fill(1.0)
	for shape in shapes:
		var box: AABB = shape.stamp
		var low := Vector3i(((box.position-origin)/step).floor()).max(Vector3i.ZERO)
		var high := Vector3i(((box.end-origin)/step).ceil()).min(dims-Vector3i.ONE)
		var k := smooth
		if shape.role == "muzzle":
			k *= 0.38
		elif shape.role in ["limb","paw","tail","tail_tip","wing","ear"]:
			k *= 0.68
		if shape.has("sweep_segment"):
			k = minf(k,0.025)
		for z in range(low.z,high.z+1):
			for y in range(low.y,high.y+1):
				for x in range(low.x,high.x+1):
					var id := _idx(x,y,z)
					var d := _distance(shape,origin+Vector3(x,y,z)*step)
					var old := grid[id]
					var h := maxf(k-absf(old-d),0.0)/maxf(k,0.0001)
					grid[id] = minf(old,d)-h*h*k*0.25

func _normal(id: int) -> Vector3:
	var yz := dims.x*dims.y
	# Isosurface never touches the padded grid boundary.
	return Vector3(grid[id+1]-grid[id-1],grid[id+dims.x]-grid[id-dims.x],grid[id+yz]-grid[id-yz]).normalized()

func _edge(a: int,b: int) -> int:
	var key := Vector2i(mini(a,b),maxi(a,b))
	if edges.has(key):
		return int(edges[key])
	var t := clampf(grid[a]/(grid[a]-grid[b]),0.0,1.0)
	var id := pts.size()
	pts.append(_pos(a).lerp(_pos(b),t))
	gradients.append(_normal(a).lerp(_normal(b),t).normalized())
	edges[key] = id
	return id

func _triangle(a: int,b: int,c: int) -> void:
	var cross := (pts[b]-pts[a]).cross(pts[c]-pts[a])
	if cross.length_squared()<0.000000000001:
		return
	# Godot front faces are clockwise.
	if cross.dot(gradients[a]+gradients[b]+gradients[c])>0:
		triangles.append_array(PackedInt32Array([a,c,b]))
	else:
		triangles.append_array(PackedInt32Array([a,b,c]))

func _polygonize() -> void:
	var ids := PackedInt32Array()
	ids.resize(8)
	for z in range(1,dims.z-2):
		for y in range(1,dims.y-2):
			for x in range(1,dims.x-2):
				var count := 0
				for i in 8:
					var corner: Vector3i = CORNERS[i]
					ids[i] = _idx(x+corner.x,y+corner.y,z+corner.z)
					if grid[ids[i]]<0:
						count+=1
				if count==0 or count==8:
					continue
				for tet in TETS:
					var inside: Array[int] = []
					var outside: Array[int] = []
					for j in tet:
						var id := ids[j]
						if grid[id]<0:
							inside.append(id)
						else:
							outside.append(id)
					if inside.size()==1:
						_triangle(_edge(inside[0],outside[0]),_edge(inside[0],outside[1]),_edge(inside[0],outside[2]))
					elif inside.size()==3:
						_triangle(_edge(outside[0],inside[0]),_edge(outside[0],inside[1]),_edge(outside[0],inside[2]))
					elif inside.size()==2:
						var a := _edge(inside[0],outside[0])
						var b := _edge(inside[0],outside[1])
						var c := _edge(inside[1],outside[0])
						var d := _edge(inside[1],outside[1])
						_triangle(a,b,c)
						_triangle(b,d,c)

func _make_arrays(options: Dictionary) -> Dictionary:
	var weights := PackedFloat32Array()
	var bones := PackedInt32Array()
	var colors := PackedColorArray()
	var styles := PackedInt32Array()
	var boxes: Array[AABB] = []
	var initialized := PackedByteArray()
	boxes.resize(drivers.size())
	initialized.resize(drivers.size())
	var depth := float(options.get("relief_depth",1.0))
	var tex_scale := float(options.get("texture_scale",1.0))*1.5
	var tex := load("res://textures/creature/5_height.png") as Texture2D
	if height_map == null and tex != null:
		height_map = tex.get_image()
		if height_map.is_compressed() and height_map.decompress()!=OK:
			height_map = null
	for i in pts.size():
		var p: Vector3 = pts[i]
		var normal: Vector3 = gradients[i]
		var nearest: Dictionary = {}
		var best := INF
		var candidates: Array[Dictionary] = []
		for shape in shapes:
			var stamp: AABB = shape.stamp
			if not stamp.has_point(p):
				continue
			var distance := _distance(shape,p)
			if distance<best:
				best = distance
				nearest = shape
			candidates.append({"shape":shape,"distance":distance})
		if nearest.is_empty():
			nearest = shapes[0]
			best = _distance(nearest,p)
			candidates.append({"shape":nearest,"distance":best})
		var influence: Dictionary = {}
		var color := Color(0,0,0,0)
		var total := 0.0
		var relief := 0.0
		var tip_weight := 0.0
		var tip_color := Color.WHITE
		# Use a finite transition zone and keep only the strongest influence
		# per bone (multiple proxy shapes must not bias a long tail).
		var per_bone: Dictionary = {}
		for entry in candidates:
			var shape: Dictionary = entry.shape
			var distance: float = entry.distance
			if shape.role == "tail_tip":
				tip_weight = 1.0-smoothstep(0.025,0.095,distance)
				tip_color = shape.color
			var w := 1.0-smoothstep(0.0,maxf(smooth*1.85,0.06),distance-best)
			if w<=0:
				continue
			var bone: int = shape.bone
			if not per_bone.has(bone) or w>float(per_bone[bone].weight):
				per_bone[bone] = {"weight":w,"shape":shape}
			var tint := _pigment(shape,p,options)
			color += tint*w
			total += w
			relief += _relief(shape,p,normal,tex_scale)*w
		for bone in per_bone:
			influence[bone] = per_bone[bone].weight
		var order: Array = influence.keys()
		order.sort_custom(func(a,b): return float(influence[a])>float(influence[b]))
		if order.size()>4:
			order.resize(4)
		var sum := 0.0
		for bone in order:
			sum += float(influence[bone])
		if total>0:
			color /= total
			p += normal * (relief/total)*depth
		else:
			color = nearest.color
		color = color.lerp(tip_color,tip_weight)
		color.a = 1.0
		pts[i] = p
		colors.append(color)
		styles.append(int(nearest.style))
		for j in 4:
			var bone: int = int(order[j]) if j<order.size() else 0
			var weight: float = float(influence[bone])/maxf(sum,0.00001) if j<order.size() else 0.0
			bones.append(bone)
			weights.append(weight)
			if weight>0:
				boxes[bone] = boxes[bone].expand(p) if initialized[bone] else AABB(p,Vector3.ZERO)
				initialized[bone] = 1
	# Recompute smoothed normals after physical relief. Welded edge vertices
	# share normals even when triangles are assigned separate materials.
	var normals := PackedVector3Array()
	normals.resize(pts.size())
	for i in range(0,triangles.size(),3):
		var a := triangles[i]
		var b := triangles[i+1]
		var c := triangles[i+2]
		var face := (pts[c]-pts[a]).cross(pts[b]-pts[a])
		for j in [a,b,c]:
			normals[j] += face
	for i in normals.size():
		var face_normal := normals[i].normalized() if normals[i].length_squared()>0.000000001 else gradients[i]
		# The field gradient is more stable than triangulation normals for
		# smooth tissue. Preserve actual relief normals for scales/chitin.
		normals[i] = face_normal if styles[i] in [5,7] else gradients[i].lerp(face_normal,0.15).normalized()
	# Average nearby normals once to soften voxel-direction artefacts.
	var averaged := normals.duplicate()
	for i in range(0,triangles.size(),3):
		var a := triangles[i]
		var b := triangles[i+1]
		var c := triangles[i+2]
		if styles[a] not in [5,7]:
			averaged[a] += (normals[b]+normals[c])*0.35
		if styles[b] not in [5,7]:
			averaged[b] += (normals[a]+normals[c])*0.35
		if styles[c] not in [5,7]:
			averaged[c] += (normals[a]+normals[b])*0.35
	for i in normals.size():
		normals[i] = averaged[i].normalized()
	var groups: Dictionary = {}
	for i in range(0,triangles.size(),3):
		var a := triangles[i]
		var b := triangles[i+1]
		var c := triangles[i+2]
		var style := styles[b] if styles[b]==styles[c] else styles[a]
		if not groups.has(style):
			groups[style] = []
		groups[style].append_array([a,b,c])
	var meshes: Dictionary = {}
	for style in groups:
		var remap: Dictionary = {}
		var v := PackedVector3Array()
		var n := PackedVector3Array()
		var col := PackedColorArray()
		var bi := PackedInt32Array()
		var we := PackedFloat32Array()
		var ix := PackedInt32Array()
		for old in groups[style]:
			if not remap.has(old):
				remap[old] = v.size()
				v.append(pts[old])
				n.append(normals[old])
				col.append(colors[old])
				for j in 4:
					bi.append(bones[old*4+j])
					we.append(weights[old*4+j])
			ix.append(remap[old])
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = v
		arrays[Mesh.ARRAY_NORMAL] = n
		arrays[Mesh.ARRAY_COLOR] = col
		arrays[Mesh.ARRAY_BONES] = bi
		arrays[Mesh.ARRAY_WEIGHTS] = we
		arrays[Mesh.ARRAY_INDEX] = ix
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		meshes[style] = mesh
	return {"meshes":meshes,"boxes":boxes}

func _pigment(shape: Dictionary, p: Vector3, options: Dictionary) -> Color:
	var tint: Color = shape.color
	var style := int(options.get("markings",0))
	var role: String = shape.role
	if role not in ["torso","head"] or style in [0,2]:
		return tint
	var box: AABB = shape.box
	var q: Vector3 = (shape.inverse*p-box.get_center())/(box.size*0.5).max(Vector3.ONE*0.001)
	q = (shape.frame as Transform3D).basis.orthonormalized()*q
	var mask := 0.0
	match style:
		1:
			if role=="head":
				mask = (1.0-smoothstep(0.12,0.30,Vector2(absf(q.x)-0.65,q.y+0.12).length()))*smoothstep(0.25,0.65,q.z)
		3:
			if role=="torso":
				mask = (1.0-smoothstep(0.12,0.30,Vector2(q.y-0.05,sin(q.z*8.0)*0.45).length()))*smoothstep(0.45,0.8,absf(q.x))
		4:
			if role=="torso":
				mask = smoothstep(0.25,0.7,q.y)*smoothstep(0.35,0.8,cos(q.z*10))
		5:
			if role=="head":
				mask = (1.0-smoothstep(0.10,0.28,absf(q.x)))*smoothstep(0.05,0.35,q.y)*smoothstep(0.15,0.55,q.z)
		6:
			if role=="torso":
				mask = smoothstep(0.45,0.8,absf(q.x))*smoothstep(0.1,0.8,cos(q.z*13)*cos(q.y*12))
	return tint.lerp(options.get("accent",tint),mask)

func _relief(shape: Dictionary,p: Vector3,n: Vector3,scale: float) -> float:
	var style := int(shape.style)
	if style==5 and height_map!=null:
		var w := n.abs()
		w = w*w
		w /= maxf(w.x+w.y+w.z,0.0001)
		var q := p*scale
		return (_height(Vector2(q.z,q.y))*w.x+_height(Vector2(q.x,q.z))*w.y+_height(Vector2(q.x,q.y))*w.z-0.4)*0.009
	if style==7:
		var box: AABB = shape.box
		var local: Vector3 = shape.inverse*p
		var axis := box.size.max_axis_index()
		var t := clampf((local[axis]-box.position[axis])/maxf(box.size[axis],0.001),0,1)
		var u := fposmod(t*5.0,1.0)
		return smoothstep(0.0,0.2,u)*(1.0-smoothstep(0.76,1.0,u))*smoothstep(0,0.1,t)*(1.0-smoothstep(0.9,1.0,t))*0.012
	return 0.0

func _height(uv: Vector2) -> float:
	return height_map.get_pixel(int(fposmod(uv.x,1.0)*height_map.get_width()),int(fposmod(uv.y,1.0)*height_map.get_height())).r

func _make_rig() -> void:
	rig = Skeleton3D.new()
	rig.name = "SoftTissueRig"
	add_child(rig)
	for i in drivers.size():
		rig.add_bone("Tissue_%02d" % i)
		rig.set_bone_rest(i,rest[i])
		# Flat bones are independent driver transforms relative to the
		# creature root; their rest inverses are explicit Skin binds.
		rig.set_bone_pose_position(i,rest[i].origin)
		rig.set_bone_pose_rotation(i,rest[i].basis.orthonormalized().get_rotation_quaternion())
		rig.set_bone_pose_scale(i,rest[i].basis.get_scale())

func _skin() -> Skin:
	var result := Skin.new()
	for i in rest.size():
		result.add_bind(i,rest[i].affine_inverse())
	return result

func update_pose() -> void:
	if not is_instance_valid(rig):
		return
	var bounds := AABB()
	var first := true
	var root_inverse := global_transform.affine_inverse()
	for i in drivers.size():
		var pose: Transform3D = root_inverse*drivers[i].global_transform
		rig.set_bone_pose_position(i,pose.origin)
		rig.set_bone_pose_rotation(i,pose.basis.orthonormalized().get_rotation_quaternion())
		rig.set_bone_pose_scale(i,pose.basis.get_scale())
		if bone_boxes[i].size.length_squared()>0.0000001:
			var b: AABB = (pose*rest[i].affine_inverse())*bone_boxes[i]
			bounds = b if first else bounds.merge(b)
			first = false
	for item in skin_items:
		item.custom_aabb = bounds.grow(0.08)
		for child in item.get_children():
			if child is MeshInstance3D:
				child.custom_aabb = item.custom_aabb.grow(0.08)
