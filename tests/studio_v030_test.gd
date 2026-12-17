extends SceneTree
const Definition = preload("res://scripts/creature/definition.gd")
const Builder = preload("res://scripts/creature/quadruped.gd")
const Baker = preload("res://scripts/creature/sprite_baker.gd")
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var design := Definition.new()
	design.values.attachments = Definition.sanitize_attachments([{"kind": 2, "angle": 45, "mirror": true}])
	assert(design.save_design("user://v030_test.json") == OK)
	var other := Definition.new()
	assert(other.load_design("user://v030_test.json") == OK)
	assert(other.values.attachments == design.values.attachments)
	var locked: Array[String] = ["primary"]
	var old: Color = design.values.primary
	other.apply_element(2)
	design.crossbreed(other.values, 42, 0.05, locked)
	assert(design.values.primary == old)
	for mode in [0, 1, 2]:
		design.values.construction = mode
		var model := Builder.new()
		root.add_child(model)
		model.set_process(false)
		model.rebuild(design.values)
		assert(not model.find_children("CustomAttachment*", "Node3D", true, false).is_empty())
		model.sample_export_pose("Walk", 0.5)
		model.free()
	for directions in [8, 16]:
		for pixels in [16, 96, 256, 512]:
			if directions == 16 and pixels > 256:
				continue
			var info := Baker.layout("Idle", pixels, 30, directions)
			assert(info.columns * pixels <= 4096)
			assert(info.rows_per_direction * directions * pixels <= 4096)
			var text := Baker.frames_resource({"Idle": info}, pixels, directions)
			assert(text.contains("idle_s"))
			if directions == 16:
				assert(text.contains("idle_sse"))
	DirAccess.remove_absolute("user://v030_test.json")
	print("v0.30 checks passed")
	quit()
