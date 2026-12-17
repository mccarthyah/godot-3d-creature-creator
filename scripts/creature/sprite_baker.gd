extends Node
## Capture a single point in time from all eight angles in one render pass.
## The export rig is isolated from the creator's controls, lights and stage.
signal progress(completed: int, total: int, clip: String)

const DIRECTIONS := ["s", "se", "e", "ne", "n", "nw", "w", "sw"]
const DIRECTIONS_16 := ["s", "sse", "se", "ese", "e", "ene", "ne", "nne", "n", "nnw", "nw", "wnw", "w", "wsw", "sw", "ssw"]
var direction_count := 8
var grid := Vector2i(4, 2)
const MAX_SIDE := 4096
const MIN_PIXELS := 16
const MAX_PIXELS := 512
const GRID := Vector2i(4, 2)
const Builder = preload("res://scripts/creature/quadruped.gd")
var cancelled := false
var _models: Array[Node3D] = []
var _view: SubViewport
var _zip: ZIPPacker


static func layout(clip: String, pixels: int, fps: int, directions: int = 8) -> Dictionary:
	var duration: float = TAU if clip == "Idle" else float(Builder.CLIP_LENGTHS.get(clip, 2.0))
	var count := maxi(2, roundi(duration * fps))
	# Keep all eight directions together on each page. Split long clips in
	# time so neither dimension ever exceeds the texture limit.
	var across := floori(float(MAX_SIDE) / pixels)
	var per_page := mini(count, across * maxi(1, floori(float(across) / directions)))
	var rows := ceili(float(per_page) / across)
	var columns := ceili(float(per_page) / rows)
	var files := PackedStringArray()
	for start in range(0, count, per_page):
		files.append(clip.to_lower().replace(" ", "_") + ".png" if start == 0 else "%s_%d.png" % [clip.to_lower().replace(" ", "_"), files.size() + 1])
	return {"file": files[0], "files": files, "frames_per_sheet": per_page,
		"frames": count, "columns": columns,
		"rows_per_direction": rows, "duration": duration, "fps": count / duration,
		"loop": clip in ["Idle", "Walk"]}


static func frame_rect(info: Dictionary, pixels: int, direction: int, frame: int) -> Rect2i:
	frame %= int(info.frames_per_sheet)
	var row := direction * int(info.rows_per_direction) + floori(float(frame) / info.columns)
	return Rect2i((frame % int(info.columns)) * pixels, row * pixels, pixels, pixels)


static func sample_time(info: Dictionary, frame: int) -> float:
	# Only one-shots include the final pose. Loops wrap straight to frame zero.
	return info.duration * frame / (info.frames if info.loop else info.frames - 1)


func bake(values: Dictionary, clips: Array, pixels: int, fps: int, pitch: int, path: String, directions: int = 8) -> Error:
	if directions not in [8, 16] or (directions == 16 and pixels > 256):
		return ERR_INVALID_PARAMETER
	direction_count = directions
	grid = Vector2i(4, directions >> 2)
	if clips.is_empty() or pixels < MIN_PIXELS or pixels > MAX_PIXELS or fps not in [12, 16, 24, 30]:
		return ERR_INVALID_PARAMETER
	if DisplayServer.get_name() == "headless":
		return ERR_UNAVAILABLE
	if FileAccess.file_exists(path):
		return ERR_ALREADY_EXISTS
	var plan := {}
	var total := 0
	for clip: String in clips:
		if (clip != "Idle" and not Builder.CLIP_LENGTHS.has(clip)) or plan.has(clip):
			return ERR_INVALID_PARAMETER
		var info := layout(clip, pixels, fps, directions)
		plan[clip] = info
		total += info.frames
	var anchor := Vector2i(roundi(pixels * 0.5), roundi(pixels * 0.5))
	var meta := {"frame_size": pixels, "anchor": [anchor.x, anchor.y],
		"directions": DIRECTIONS_16 if directions == 16 else DIRECTIONS, "view_degrees": pitch, "animations": plan}
	_zip = ZIPPacker.new()
	var error := _zip.open(path)
	if error != OK:
		return error
	await _setup(values, clips, pixels, pitch, anchor)
	var done := 0
	for clip: String in plan:
		var info: Dictionary = plan[clip]
		var sheet := Image.create(info.columns * pixels, info.rows_per_direction * direction_count * pixels,
			false, Image.FORMAT_RGBA8)
		var page := 0
		for frame in info.frames:
			progress.emit(done, total, clip)
			for model in _models:
				model.sample_export_pose(clip, sample_time(info, frame))
			_view.render_target_update_mode = SubViewport.UPDATE_ONCE
			await RenderingServer.frame_post_draw
			if cancelled:
				error = ERR_SKIP
				break
			var image := _view.get_texture().get_image()
			if image == null or image.is_empty():
				error = ERR_CANT_ACQUIRE_RESOURCE
				break
			image.convert(Image.FORMAT_RGBA8)
			# Smooth silhouette edges while retaining straight alpha for PNG.
			image.fix_alpha_edges()
			if image.get_size() != grid * pixels:
				image.resize(grid.x * pixels, grid.y * pixels, Image.INTERPOLATE_BILINEAR)
			for d in direction_count:
				var source := Vector2i(d % grid.x, d >> 2) * pixels
				var dest := frame_rect(info, pixels, d, frame)
				sheet.blit_rect(image, Rect2i(source, dest.size), dest.position)
			done += 1
			if (frame + 1) % int(info.frames_per_sheet) == 0 or frame + 1 == info.frames:
				error = _write(info.files[page], sheet.save_png_to_buffer())
				if error != OK:
					break
				page += 1
				if page < info.files.size():
					sheet.fill(Color.TRANSPARENT)
		if error != OK:
			break
	_models.clear()
	_view.queue_free()
	if error == OK:
		progress.emit(total, total, "packaging")
		error = _write("animations.json", JSON.stringify(meta, "\t").to_utf8_buffer())
	if error == OK:
		error = _write("frames.tres", frames_resource(plan, pixels, direction_count).to_utf8_buffer())
	if error == OK:
		var first: String = "Walk" if plan.has("Walk") else clips[0]
		error = _write("creature.tscn", scene_text(first, anchor).to_utf8_buffer())
	var close_error := _zip.close()
	if error == OK:
		error = close_error
	if error != OK:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	return error


func _write(filename: String, data: PackedByteArray) -> Error:
	if data.is_empty():
		return ERR_FILE_CORRUPT
	var error := _zip.start_file(filename)
	if error != OK:
		return error
	error = _zip.write_file(data)
	var end_error := _zip.close_file()
	return error if error != OK else end_error


func _setup(values: Dictionary, clips: Array, pixels: int, pitch: int, anchor: Vector2i) -> void:
	_view = SubViewport.new()
	_view.size = grid * (pixels * 2 if pixels <= 256 else pixels)
	_view.own_world_3d = true
	_view.transparent_bg = true
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_view)
	var probe := Builder.new()
	_view.add_child(probe)
	probe.set_process(false)
	probe.rebuild(values)
	var bounds := AABB()
	var first := true
	for clip: String in clips:
		for i in range(33):
			probe.sample_export_pose(clip, probe.export_duration(clip) * i / 32.0)
			for child in probe.find_children("*", "MeshInstance3D", true, false):
				var item := child as MeshInstance3D
				if item.mesh == null or not item.is_visible_in_tree():
					continue
				var box: AABB = item.global_transform * (item.custom_aabb if item.custom_aabb.size.length_squared() > 0.0 else item.get_aabb())
				bounds = box if first else bounds.merge(box)
				first = false
		await get_tree().process_frame
	probe.free()
	var center := bounds.get_center()
	var span := maxf(1.0, bounds.size.length() * 1.18)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = span * grid.y
	camera.position.z = span * 5.0
	camera.far = span * 12.0
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("edefff")
	env.ambient_light_energy = 0.54
	camera.environment = env
	_view.add_child(camera)
	camera.current = true
	_light(Vector3(-3, 5, 4), Color("fff2dd"), 1.15)
	_light(Vector3(4, 1, 3), Color("d5e5ff"), 0.52)
	_light(Vector3(1, 3, -4), Color("fff0db"), 1.4)
	var tilt := Basis(Vector3.RIGHT, deg_to_rad(pitch))
	for d in direction_count:
		var model := Builder.new()
		_view.add_child(model)
		model.set_process(false)
		model.rebuild(values)
		model.basis = tilt * Basis(Vector3.UP, d * TAU / direction_count)
		model.position = Vector3((d % grid.x) - 1.5, (grid.y - 1) * 0.5 - (d >> 2), 0) * span - model.basis * center
		_models.append(model)


func _light(direction: Vector3, tint: Color, energy: float) -> void:
	var light := DirectionalLight3D.new()
	light.light_color = tint
	light.light_energy = energy
	_view.add_child(light)
	light.look_at(-direction, Vector3.UP)


## Relative paths keep each unpacked set portable between Godot projects.
static func frames_resource(plan: Dictionary, pixels: int, directions: int = 8) -> String:
	var names: Array = DIRECTIONS_16 if directions == 16 else DIRECTIONS
	var lines := PackedStringArray(['[gd_resource type="SpriteFrames" format=3]', ""])
	var animations := PackedStringArray()
	for clip: String in plan:
		for file: String in plan[clip].files:
			lines.append('[ext_resource type="Texture2D" path="%s" id="%s"]' % [file, file.get_basename()])
	for clip: String in plan:
		var info: Dictionary = plan[clip]
		for d in names.size():
			var name_2d := "%s_%s" % [clip.to_lower().replace(" ", "_"), names[d]]
			var frames := PackedStringArray()
			for f in info.frames:
				var rect := frame_rect(info, pixels, d, f)
				var id := "%s_%d" % [name_2d, f]
				lines.append('\n[sub_resource type="AtlasTexture" id="%s"]' % id)
				var file: String = info.files[floori(float(f) / info.frames_per_sheet)]
				lines.append('atlas = ExtResource("%s")' % file.get_basename())
				lines.append("region = Rect2(%d, %d, %d, %d)" % [rect.position.x, rect.position.y, pixels, pixels])
				lines.append("filter_clip = true")
				frames.append('{"duration": 1.0, "texture": SubResource("%s")}' % id)
			animations.append('{"frames": [%s], "loop": %s, "name": &"%s", "speed": %.6f}' %
				[", ".join(frames), str(info.loop), name_2d, info.fps])
	lines.append("\n[resource]\nanimations = [\n%s\n]\n" % ",\n".join(animations))
	return "\n".join(lines)


static func scene_text(clip: String, anchor: Vector2i) -> String:
	return """[gd_scene format=3]

[ext_resource type="SpriteFrames" path="frames.tres" id="frames"]

[node name="Creature" type="AnimatedSprite2D"]
sprite_frames = ExtResource("frames")
animation = &"%s_s"
autoplay = "%s_s"
centered = false
offset = Vector2(-%d, -%d)
""" % [clip.to_lower().replace(" ", "_"), clip.to_lower().replace(" ", "_"), anchor.x, anchor.y]
