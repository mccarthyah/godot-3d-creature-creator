extends SceneTree
const Builder = preload("res://scripts/creature/quadruped.gd")
const Definition = preload("res://scripts/creature/definition.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var design := Definition.new()
	var creature := Builder.new()
	root.add_child(creature)
	creature.set_process(false)
	for kind in range(10):
		design.values.archetype = kind
		creature.rebuild(design.values)
		var clips: Array[String] = ["Idle", "Attack", "Damage", "Faint", "Bite"]
		if kind == 6:
			clips.append("Slither")
		else:
			clips.append_array(["Walk", "Run", "Jump"])
		if kind == 7:
			clips.append("Swim")
		if kind in [4, 5, 8]:
			clips.append("Fly")
		for clip in clips:
			creature.sample_export_pose(clip, creature.export_duration(clip))
			assert(creature.motion == clip)
			assert(creature.body_root.transform.is_finite())
		if kind != 6:
			creature.play_motion("Walk")
			creature._process(0.1)
			creature._process(10.0)
			assert(creature.motion == "Walk")
			creature.play_motion("Attack")
			creature._process(1.0)
			creature._process(0.1)
			assert(creature.motion == "Walk")
	creature.free()
	print("Creature pose and recovery checks complete")
	quit()
