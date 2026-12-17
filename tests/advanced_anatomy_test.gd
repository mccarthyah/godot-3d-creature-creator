extends SceneTree
const Definition = preload("res://scripts/creature/definition.gd")
const Builder = preload("res://scripts/creature/quadruped.gd")
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var design := Definition.new()
	for kind in range(10):
		design.apply_preset(0)
		design.values.archetype = kind
		design.values.pupil = 2
		design.values.expression = 2
		design.values.paint_pattern = 3
		design.values.personality = 2
		design.values.upper_leg_ratio = 1.2
		var model := Builder.new()
		root.add_child(model)
		model.set_process(false)
		model.rebuild(design.values)
		for clip in ["Idle", "Walk", "Roar", "Look Around", "Dodge", "Headbutt", "Threaten", "Sniff", "Shake Off", "Celebrate", "Stagger", "Sleep", "Wake Up"] + (["Wing Display", "Glide", "Takeoff", "Touchdown", "Fold Wings"] if kind in [4,5,8] else []) + (["Claw Swipe"] if kind in [0,1,4,5,8] else []) + (["Trot", "Creep", "Pounce", "Sprint", "Land", "Sit", "Eat", "Drink"] if kind in [0,1,4,5] else []):
			for fraction in [0.0, 0.25, 0.5, 0.75, 1.0]:
				model.sample_export_pose(clip, model.export_duration(clip)*fraction)
				assert(model.body_root.transform.is_finite())
				for joint in model.joints + model.knees:
					assert(joint.transform.is_finite())
		model.sample_export_pose("Walk", 0.37)
		var expected := model.body_root.transform
		var expected_head := model.head_joint.transform
		model.sample_export_pose("Threaten", 0.9)
		model.sample_export_pose("Walk", 0.37)
		assert(model.body_root.transform.is_equal_approx(expected))
		assert(model.head_joint.transform.is_equal_approx(expected_head))
		model.play_motion("Walk")
		model._process(0.0)
		model.play_motion("Headbutt")
		model._process(0.0)
		model._process(model.export_duration("Headbutt"))
		model._process(0.01)
		assert(model.motion == "Walk")
		model.free()
		await process_frame
	for kind in [0, 1, 4, 5]:
		for structure in [0, 1, 2]:
			design.apply_preset(0)
			design.values.archetype = kind
			design.values.leg_structure = structure
			var model := Builder.new()
			root.add_child(model)
			model.set_process(false)
			model.rebuild(design.values)
			assert(model.foot_offsets.size() == model.knees.size())
			for clip in ["Idle", "Walk", "Sprint", "Land"]:
				for fraction in [0.0, 0.25, 0.5, 0.75]:
					model.sample_export_pose(clip, model.export_duration(clip) * fraction)
					for knee in model.knees:
						assert(knee.transform.is_finite())
			model.free()
			await process_frame
	print("Advanced anatomy smoke test complete")
	quit()
