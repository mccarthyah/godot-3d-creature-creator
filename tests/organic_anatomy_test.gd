extends SceneTree

const Definition = preload("res://scripts/creature/definition.gd")
const Builder = preload("res://scripts/creature/quadruped.gd")
const Exporter = preload("res://scripts/creature/asset_export.gd")

var errors: int = 0
func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL: ",message)
		errors += 1

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var design := Definition.new()
	design.values.construction = 1
	for kind in range(10):
		var start := Time.get_ticks_msec()
		design.apply_preset(0)
		design.values.archetype = kind
		design.values.element = 0
		var model := Builder.new()
		root.add_child(model)
		model.set_process(false)
		model.rebuild(design.values)
		var skin: Node3D = model.organic_skin
		check(is_instance_valid(skin),"Organic mesh exists kind %d"%kind)
		if not is_instance_valid(skin):
			model.free()
			continue
		var count := 0
		for item in skin.skin_items:
			var arrays: Array = item.mesh.surface_get_arrays(0)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			count += vertices.size()
			check(vertices.size()>50 and weights.size()==vertices.size()*4, "mesh weights and geometry")
			check(item.skin.get_bind_count()==skin.rig.get_bone_count(), "skin binds")
			for i in vertices.size():
				var sum := 0.0
				for j in 4:
					sum += weights[i*4+j]
					if bones[i*4+j]<0 or bones[i*4+j]>=skin.rig.get_bone_count():
						check(false,"invalid bone index")
						break
				if not is_finite(sum) or absf(sum-1.0)>0.001 or not vertices[i].is_finite() or not normals[i].is_finite():
					check(false,"invalid vertex/weight")
					break
		for clip in ["Idle","Walk","Bite","Attack","Faint"]:
			model.sample_export_pose(clip,model.export_duration(clip)*0.32)
		check(skin.skin_items[0].custom_aabb.size.length()>0.1,"animated bounds")
		print("Kind ",kind," vertices ",count," bones ",skin.rig.get_bone_count()," ms ",Time.get_ticks_msec()-start)
		model.free()
		await process_frame
	# Legacy designs and opt-in construction persist separately.
	var save_path := "user://organic_test_design.json"
	var legacy_file := FileAccess.open(save_path,FileAccess.WRITE)
	legacy_file.store_string('{"archetype":0,"head_size":1.1}')
	legacy_file.close()
	check(design.load_design(save_path)==OK and design.values.construction==0,"legacy design uses Classic")
	design.apply_preset(0)
	var classic := Builder.new()
	root.add_child(classic)
	classic.set_process(false)
	design.values.mouth = 3
	classic.rebuild(design.values)
	check(not is_instance_valid(classic.organic_skin) and is_instance_valid(classic.jaw_joint),"Classic jaw remains modular")
	for element in range(1,11):
		design.values.element = element
		classic.rebuild(design.values)
		classic.sample_export_pose("Attack",0.2)
		check(is_instance_valid(classic.element_fx) and not classic.element_fx.pieces.is_empty(),"element %d"%element)
	classic.free()
	design.apply_preset(0)
	design.values.construction = 2
	design.values.mouth = 3
	design.values.surface = 4
	design.values.limb_surface = 6
	design.values.head_surface = 8
	design.values.body_blend = 1.3
	design.values.muscularity = 1.5
	check(design.save_design(save_path)==OK,"save Sculpted design")
	check(design.load_design(save_path)==OK and design.values.construction==2 and is_equal_approx(design.values.muscularity,1.5),"saved anatomical controls")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
	var sculpted := Builder.new()
	root.add_child(sculpted)
	sculpted.set_process(false)
	sculpted.rebuild(design.values)
	check(is_instance_valid(sculpted.organic_skin),"Sculpted mesh exists")
	if is_instance_valid(sculpted.organic_skin):
		var skin: Node3D = sculpted.organic_skin
		check(skin.skin_items.size()>=3,"region-specific materials")
		var shell_count := 0
		for item in skin.skin_items:
			for child in item.get_children():
				if child is MeshInstance3D:
					check(child.skin!=null and child.get_node_or_null(child.skeleton)==skin.rig,"animated shell fur")
					shell_count += 1
		check(shell_count>0,"fur shells present")
		sculpted.sample_export_pose("Bite",0.25)
	check(is_instance_valid(sculpted.jaw_joint),"Sculpted tusk jaw remains modular")
	sculpted.free()
	design.values.construction = 1
	# GLB serialization and reimport with real skin/animation.
	design.apply_preset(0)
	var exporter := Exporter.new()
	root.add_child(exporter)
	var path := "user://organic_test.glb"
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var result: Error = exporter.export_model(design.values,path,["Idle","Walk","Bite"],12)
	check(result==OK,"GLB export "+error_string(result))
	if result==OK:
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		var err := doc.append_from_file(path,state)
		check(err==OK,"GLB import "+error_string(err))
		if err==OK:
			var scene := doc.generate_scene(state)
			root.add_child(scene)
			check(not scene.find_children("*","Skeleton3D",true,false).is_empty(),"exported skeleton")
			check(not scene.find_children("*","AnimationPlayer",true,false).is_empty(),"exported animations")
			var skinned := false
			for mesh in scene.find_children("*","MeshInstance3D",true,false):
				if mesh.skin!=null and mesh.get_node_or_null(mesh.skeleton) is Skeleton3D:
					skinned = true
			check(skinned,"exported skin binding")
			var has_bone_tracks := false
			for player in scene.find_children("*","AnimationPlayer",true,false):
				for clip in player.get_animation_list():
					var animation: Animation = player.get_animation(clip)
					for track in animation.get_track_count():
						if str(animation.track_get_path(track)).contains("Tissue_"):
							has_bone_tracks = true
			check(has_bone_tracks,"exported animated bone tracks")
			scene.free()
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	exporter.free()
	print("Organic test errors: ",errors)
	quit(0 if errors==0 else 1)
