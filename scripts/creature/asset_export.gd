extends Node
## Isolated, deterministic creature sprite baker. One sheet per direction/page.
const PortableSurface = preload("res://scripts/creature/portable_surface.gd")
const Builder = preload("res://scripts/creature/quadruped.gd")
const DIRECTIONS := ["s", "se", "e", "ne", "n", "nw", "w", "sw"]
signal progress(message: String)
var cancelled := false

func _bounds(node: Node3D) -> AABB:
	var result := AABB()
	var found := false
	for child in node.find_children("*", "MeshInstance3D", true, false):
		var mesh := child as MeshInstance3D
		if mesh.mesh == null or not mesh.is_visible_in_tree():
			continue
		var bounds: AABB = mesh.global_transform * (mesh.custom_aabb if mesh.custom_aabb.size.length_squared() > 0.0 else mesh.get_aabb())
		result = result.merge(bounds) if found else bounds
		found = true
	return result

func _write(zip: ZIPPacker, name: String, bytes: PackedByteArray) -> Error:
	var err := zip.start_file(name)
	if err != OK:
		return err
	err = zip.write_file(bytes)
	var end := zip.close_file()
	return end if err == OK else err

func bake(values: Dictionary, clips: Array[String], pixels: int, fps: int, directions: int, elevation: float, path: String) -> Error:
	if DisplayServer.get_name() == "headless":
		return ERR_UNAVAILABLE
	if clips.is_empty() or pixels < 32 or pixels > 512 or fps < 1 or directions not in [1, 4, 8]:
		return ERR_INVALID_PARAMETER
	if FileAccess.file_exists(path):
		return ERR_ALREADY_EXISTS
	cancelled = false
	var view := SubViewport.new()
	view.size = Vector2i(pixels, pixels)
	view.own_world_3d = true
	view.transparent_bg = true
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(view)
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("e4eaff")
	env.ambient_light_energy = 0.75
	world.environment = env
	view.add_child(world)
	for angles in [Vector3(-45, -35, 0), Vector3(-30, 145, 0)]:
		var light := DirectionalLight3D.new()
		light.rotation_degrees = angles
		light.light_energy = 1.1
		view.add_child(light)
	var model := Builder.new()
	view.add_child(model)
	model.set_process(false)
	model.rebuild(values)
	for particle in model.find_children("*", "CPUParticles3D", true, false):
		particle.emitting = false
		particle.visible = false
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	view.add_child(cam)
	cam.current = true
	var plan: Dictionary = {}
	var bounds := AABB()
	var first := true
	for clip in clips:
		var duration: float = model.export_duration(clip)
		var count := maxi(2, ceili(duration * fps))
		var looped: bool = clip in ["Idle", "Walk"]
		plan[clip] = {"duration": duration, "frames": count, "loop": looped, "fps": float(count if looped else count - 1) / duration, "files": []}
		for frame in count:
			model.sample_export_pose(clip, duration * frame / float(count if looped else count - 1))
			var box := _bounds(model)
			bounds = box if first else bounds.merge(box)
			first = false
		if cancelled:
			view.queue_free()
			return ERR_SKIP
		await get_tree().process_frame
	var center := bounds.get_center()
	# Bounding sphere encloses every sampled pose at every camera angle.
	var radius := maxf(0.5, bounds.size.length() * 0.5)
	cam.size = radius * 2.25
	var zip := ZIPPacker.new()
	var err := zip.open(path)
	if err != OK:
		view.queue_free()
		return err
	var columns := mini(8, floori(4096.0 / pixels))
	var page_capacity := columns * mini(8, floori(4096.0 / pixels))
	var names: Array[String] = []
	var pitch := deg_to_rad(elevation)
	for d in directions:
		var index := floori(float(d * 8) / directions)
		var direction: String = DIRECTIONS[index]
		names.append(direction)
		var angle := TAU * d / directions
		cam.position = center + Vector3(sin(angle) * cos(pitch), sin(pitch), cos(angle) * cos(pitch)) * (radius * 4.0 + 2.0)
		cam.look_at(center)
		for clip in clips:
			var info: Dictionary = plan[clip]
			var count: int = info.frames
			for start in range(0, count, page_capacity):
				var length := mini(page_capacity, count - start)
				var cols := mini(columns, length)
				var rows := ceili(float(length) / cols)
				var sheet := Image.create(cols * pixels, rows * pixels, false, Image.FORMAT_RGBA8)
				for offset in length:
					if cancelled:
						err = ERR_SKIP
						break
					var frame := start + offset
					model.sample_export_pose(clip, float(info.duration) * frame / float(count if info.loop else count - 1))
					view.render_target_update_mode = SubViewport.UPDATE_ONCE
					await RenderingServer.frame_post_draw
					var img := view.get_texture().get_image()
					if img == null or img.is_empty():
						err = ERR_CANT_ACQUIRE_RESOURCE
						break
					img.convert(Image.FORMAT_RGBA8)
					img.fix_alpha_edges()
					sheet.blit_rect(img, Rect2i(0, 0, pixels, pixels), Vector2i(offset % cols, floori(float(offset) / cols)) * pixels)
				if err != OK:
					break
				var filename := "%s/%s_%03d.png" % [clip.to_lower(), direction, start]
				err = _write(zip, filename, sheet.save_png_to_buffer())
				info.files.append({"file": filename, "direction": direction, "first_frame": start, "frames": length, "columns": cols})
				progress.emit("%s / %s / %d of %d" % [clip, direction, start + length, count])
				if err != OK:
					break
			if err != OK:
				break
		if err != OK:
			break
	if err == OK:
		err = _write(zip, "metadata.json", JSON.stringify({"frame_size": pixels, "anchor": [pixels / 2, pixels / 2], "world_center": [center.x, center.y, center.z], "orthographic_size": cam.size, "directions": names, "elevation": elevation, "animations": plan}, "\t").to_utf8_buffer())
	var close_err := zip.close()
	view.queue_free()
	if err == OK:
		err = close_err
	if err != OK:
		DirAccess.remove_absolute(path)
	return err

## Static neutral-pose GLB. Procedural preview animations are not glTF tracks.
func export_model(values: Dictionary, path: String, clips: Array[String] = [], fps: int = 24) -> Error:
	if FileAccess.file_exists(path):
		return ERR_ALREADY_EXISTS
	var model := Builder.new()
	add_child(model)
	model.set_process(false)
	model.rebuild(values)
	model.sample_export_pose("Idle", 0.0)
	for particle in model.find_children("*", "CPUParticles3D", true, false):
		particle.free()
	# Shell shaders cannot be represented by standard glTF materials.
	for child in model.find_children("*", "MeshInstance3D", true, false):
		if child.has_meta("creature_fur_shell") or child.has_meta("creature_element_fx"):
			child.free()
	for child in model.find_children("*", "Node3D", true, false):
		if child.has_meta("creature_element_root"):
			child.free()
	# Bake per-instance overrides into independent mesh resources for glTF.
	for child in model.find_children("*", "MeshInstance3D", true, false):
		var instance := child as MeshInstance3D
		if instance.mesh == null or instance.material_override == null:
			continue
		PortableSurface.bake(instance)
		var mesh := instance.mesh.duplicate() as Mesh
		for surface in mesh.get_surface_count():
			mesh.surface_set_material(surface, instance.material_override)
		instance.mesh = mesh
		instance.material_override = null
	if not clips.is_empty():
		var player := AnimationPlayer.new()
		player.name = "CreatureAnimations"
		model.add_child(player)
		var library := AnimationLibrary.new()
		var nodes := model.find_children("*", "Node3D", true, false)
		for i in nodes.size():
			if not nodes[i] is Skeleton3D:
				nodes[i].name = "Part_%04d" % i
		var skeletons := model.find_children("*", "Skeleton3D", true, false)
		for clip in clips:
			var animation := Animation.new()
			animation.length = model.export_duration(clip)
			animation.loop_mode = Animation.LOOP_LINEAR if clip in ["Idle", "Walk"] else Animation.LOOP_NONE
			var tracks: Array[int] = []
			for node in nodes:
				for type in [Animation.TYPE_POSITION_3D, Animation.TYPE_ROTATION_3D, Animation.TYPE_SCALE_3D]:
					var track := animation.add_track(type)
					animation.track_set_path(track, model.get_path_to(node))
					tracks.append(track)
			var bone_tracks: Array[Dictionary] = []
			for node in skeletons:
				var skeleton := node as Skeleton3D
				for bone in skeleton.get_bone_count():
					var bundle := {"rig": skeleton, "bone": bone, "tracks": []}
					for type in [Animation.TYPE_POSITION_3D, Animation.TYPE_ROTATION_3D, Animation.TYPE_SCALE_3D]:
						var track := animation.add_track(type)
						animation.track_set_path(track, NodePath(str(model.get_path_to(skeleton))+":"+str(skeleton.get_bone_name(bone))))
						bundle.tracks.append(track)
					bone_tracks.append(bundle)
			var steps := maxi(1, ceili(animation.length * fps))
			for frame in range(steps + 1):
				var time := animation.length * float(frame) / steps
				model.sample_export_pose(clip, 0.0 if frame == steps and animation.loop_mode == Animation.LOOP_LINEAR else time)
				for i in nodes.size():
					var node := nodes[i] as Node3D
					animation.position_track_insert_key(tracks[i * 3], time, node.position)
					animation.rotation_track_insert_key(tracks[i * 3 + 1], time, node.quaternion)
					animation.scale_track_insert_key(tracks[i * 3 + 2], time, node.scale)
				for bundle in bone_tracks:
					var skeleton: Skeleton3D = bundle.rig
					var bone: int = bundle.bone
					animation.position_track_insert_key(bundle.tracks[0],time,skeleton.get_bone_pose_position(bone))
					animation.rotation_track_insert_key(bundle.tracks[1],time,skeleton.get_bone_pose_rotation(bone))
					animation.scale_track_insert_key(bundle.tracks[2],time,skeleton.get_bone_pose_scale(bone))
			library.add_animation(clip, animation)
		player.add_animation_library("", library)
		model.sample_export_pose("Idle", 0.0)
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_scene(model, state)
	if err == OK:
		err = doc.write_to_filesystem(state, path)
	model.queue_free()
	return err
