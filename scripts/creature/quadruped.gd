extends Node3D

const OrganicSkin = preload("res://scripts/creature/organic_skin.gd")
const ElementFX = preload("res://scripts/creature/element_fx.gd")
var organic_skin: Node3D
var organic_sources: Array[MeshInstance3D] = []
var element_fx: Node3D
var organic_mode := false

const ShellFur = preload("res://scripts/creature/fur/shell_fur.gd")
const ScaleDisplacement = preload("res://scripts/creature/scale_displacement.gd")
const ChitinShell = preload("res://scripts/creature/chitin_shell.gd")

var joints: Array[Node3D] = []
var knees: Array[Node3D] = []
var tail_joint: Node3D
var head_joint: Node3D
var jaw_joint: Node3D
var brows: Array[Node3D] = []
var body_root: Node3D
signal returned_to_base(clip: String)
var base_motion := "Idle"
var returning_to_base := false

const CLIP_LENGTHS := {"Sleep": 3.0, "Wake Up": 1.8, "Sit": 2.4, "Eat": 2.2, "Drink": 2.2, "Takeoff": 1.6, "Touchdown": 1.6, "Fold Wings": 1.6, "Walk": TAU / 4.5 * 2.0, "Run": TAU / 8.0 * 3.0, "Jump": PI / 3.0, "Bite": TAU / 5.0, "Fly": 2.8, "Swim": TAU / 4.5 * 2.0, "Slither": TAU / 4.5 * 2.0, "Attack": PI / 5.0, "Damage": PI / 5.0, "Faint": 1.8, "Heavy Attack": 1.15, "Cast": 1.4, "Guard": 1.0, "Trot": TAU / 6.0 * 2.0, "Creep": TAU / 3.0 * 2.0, "Pounce": 1.1, "Roar": 1.6, "Look Around": 2.0, "Dodge": 0.8, "Sprint": TAU / 11.0 * 3.0, "Land": 0.65, "Tail Whip": 1.1, "Headbutt": 0.9, "Threaten": 1.8, "Glide": 2.4, "Sniff": 1.5, "Shake Off": 1.4, "Celebrate": 1.8, "Claw Swipe": 0.85, "Stagger": 1.05, "Wing Display": 1.8}
var motion := "Idle"
var restart_requested := false
var blink_clock := 0.0
var export_sampling := false

func play_motion(clip: String) -> void:
	if clip in ["Idle", "Walk"]:
		base_motion = clip
	returning_to_base = false
	motion = clip
	restart_requested = true

var clock := 0.0
var playback_speed := 1.0
var eyes_nodes: Array[Node3D] = []
var ears_nodes: Array[Node3D] = []
var ear_rest: Array[float] = []
var previous_motion := "Idle"
var transition := 1.0
var pose_start: Dictionary = {}
var ground_height := 0.0
var surface_style := 0
var surface_settings: Dictionary = {}
var effect_nodes: Array[Node3D] = []
var body_color := Color.WHITE
var surface_textures: Dictionary = {}
var archetype := 0
var wings: Array[Node3D] = []
var segments: Array[Node3D] = []
var arms: Array[Node3D] = []
var eye_scale := 1.0
var foot_offsets: Dictionary = {}
var foot_rest: Dictionary = {}
var rest_transforms: Dictionary = {}

func _setting(key: String) -> float:
	return float(surface_settings.get(key, 1.0))

func part(parent: Node3D, mesh: Mesh, pos: Vector3, size: Vector3, color: Color, soft_role: String = "") -> MeshInstance3D:
	var region := ""
	var ancestor: Node = parent
	while ancestor != null and ancestor != self:
		if ancestor.has_meta("surface_region"):
			region = str(ancestor.get_meta("surface_region"))
			break
		ancestor = ancestor.get_parent()
	if soft_role == "belly":
		region = "belly_surface"
	var override_style := int(surface_settings.get(region, 0))
	var style := surface_style if override_style == 0 else override_style - 1
	var soft := organic_mode and not soft_role.is_empty()
	if soft and mesh is SphereMesh:
		if soft_role == "neck":
			size *= float(surface_settings.get("neck_fullness",1.0))
		elif soft_role == "paw":
			size *= float(surface_settings.get("paw_fullness",1.0))
	var eligible := color == body_color or soft
	if region == "belly_surface" and override_style > 0:
		eligible = true
	var item := MeshInstance3D.new()
	item.mesh = mesh
	item.set_meta("attachment_role", soft_role)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.67
	if eligible:
		match style:
			1: mat.roughness = 0.22
			2:
				mat.metallic = 0.75
				mat.roughness = 0.32
			3:
				mat.emission_enabled = true
				mat.emission = color
				mat.emission_energy_multiplier = 0.35
			_:
				if style >= 4:
					_apply_surface(mat, style)
	item.material_override = mat
	parent.add_child(item)
	item.position = pos
	item.scale = size
	if soft:
		item.set_meta("organic_style", style)
		item.set_meta("organic_color", color)
		item.set_meta("organic_role", soft_role)
		organic_sources.append(item)
	elif eligible:
		if style < 4:
			_paint_mesh(item)
		if style == 4:
			ShellFur.attach(item, color, float(surface_settings.get("fur_length", 1.0)), float(surface_settings.get("fur_density", 1.0)))
		elif style == 5:
			ScaleDisplacement.apply(item, float(surface_settings.get("relief_depth", 1.0)), float(surface_settings.get("texture_scale", 1.0)))
		elif style == 7:
			ChitinShell.apply(item, float(surface_settings.get("relief_depth", 1.0)))
	return item

func oval(parent: Node3D, pos: Vector3, size: Vector3, color: Color, soft_role: String = "") -> MeshInstance3D:
	return part(parent, MeshFactory.sphere(1.0), pos, size, color, soft_role)

# Elliptical cross sections produce a continuous, tapered silhouette.
func _organic_limb(parent: Node3D, end: Vector3, upper: float, lower: float, depth: float, color: Color, origin: Vector3 = Vector3.ZERO) -> void:
	if organic_mode:
		var muscle := float(surface_settings.get("muscularity", 1.0))
		if parent == tail_joint:
			muscle *= float(surface_settings.get("tail_root",1.0))
		var joint := float(surface_settings.get("joint_fullness", 1.0))
		upper *= muscle * (1.10 if int(surface_settings.get("construction",1)) == 2 else 1.0)
		lower *= joint
	var distance := end.length()
	if distance < 0.001:
		return
	var rows: Array = []
	# Round the ends outside the joint-to-joint span. Keep full radius at
	# each pivot so adjacent segments overlap even when the knee bends.
	for i in range(9):
		var angle := lerpf(-PI * 0.5, 0.0, float(i) / 8.0)
		var r := upper * maxf(0.001, cos(angle))
		rows.append(Vector4(r, upper * sin(angle), r * depth, 0.0))
	for i in range(1, 17):
		var t := float(i) / 16.0
		var r := lerpf(upper, lower, smoothstep(0.0, 1.0, t))
		rows.append(Vector4(r, t * distance, r * depth, 0.0))
	for i in range(1, 9):
		var angle := PI * 0.5 * float(i) / 8.0
		var r := lower * maxf(0.001, cos(angle))
		rows.append(Vector4(r, distance + lower * sin(angle), r * depth, 0.0))
	var limb := part(parent, MeshFactory.profile(rows, 32), origin, Vector3.ONE, color, "limb")
	var axis := end.normalized()
	limb.quaternion = Quaternion(Vector3.RIGHT, PI) if axis.dot(Vector3.UP) < -0.99999 else Quaternion(Vector3.UP, axis)

# A rounded joint collar stays with the proximal pivot, covering the hinge
# without changing the animation hierarchy or introducing runtime skinning.
func _joint_collar(parent: Node3D, center: Vector3, radius: float, color: Color) -> void:
	oval(parent, center, Vector3(radius, radius, radius * 1.08), color, "neck")

func pivot(parent: Node3D, pos: Vector3, region: String = "") -> Node3D:
	var node := Node3D.new()
	if not region.is_empty():
		node.set_meta("surface_region", region)
	parent.add_child(node)
	node.position = pos
	return node

func rebuild(p: Dictionary) -> void:
	surface_settings = p.duplicate()
	foot_offsets.clear()
	foot_rest.clear()
	rest_transforms.clear()
	organic_mode = int(p.get("construction", 0)) != 0
	organic_sources.clear()
	organic_skin = null
	element_fx = null
	effect_nodes.clear()
	for child in get_children():
		remove_child(child)
		child.queue_free()
	eyes_nodes.clear()
	brows.clear()
	jaw_joint = null
	ears_nodes.clear()
	ear_rest.clear()
	pose_start.clear()
	transition = 1.0
	previous_motion = "Idle"
	base_motion = "Idle"
	returning_to_base = false
	motion = "Idle"
	clock = 0.0
	restart_requested = false
	joints.clear()
	knees.clear()
	arms.clear()
	wings.clear()
	segments.clear()
	archetype = int(p.get("archetype", 0))
	eye_scale = float(p.get("eye_size", 1.0))
	if archetype >= 7:
		_build_special(p)
		_finish_organic(p)
		return
	if archetype >= 4:
		_build_new(p)
		_finish_organic(p)
		return
	if archetype != 0:
		_build_alternate(p)
		_finish_organic(p)
		return
	var primary: Color = p.primary
	body_color = primary
	surface_style = int(p.get("surface", 0))
	var secondary: Color = p.secondary
	var accent: Color = p.accent
	var length: float = p.length
	var bulk: float = p.bulk
	var leg: float = p.legs
	var hs: float = p.head_size
	var width := 0.38 * bulk
	var torso_y := 0.55 * leg + 0.27
	ground_height = torso_y
	body_root = pivot(self, Vector3(0, torso_y, 0))
	var body_shape := int(p.body)
	var shape_width: float = [0.85, 1.0, 0.9, 1.25][body_shape]
	var w := width * shape_width
	var torso_rows: Array = []
	for i in range(33):
		var t := float(i) / 32.0
		var envelope := pow(maxf(0.0001, sin(PI * t)), 0.55)
		var chest := 0.92 + 0.16 * exp(-pow((t - 0.72) / 0.20, 2.0))
		var radius := w * 1.30 * envelope * chest
		if organic_mode:
			var muscle := float(p.get("muscularity",1.0))
			var waist := float(p.get("waist_fullness",1.0))
			radius *= 1.0 + (_setting("chest_fullness") - 1.0) * 0.7 * exp(-pow((t-0.72)/0.22,2.0))
			radius *= 1.0 + (0.08 if int(p.get("construction",1)) == 2 else 0.0)*exp(-pow((t-0.72)/0.20,2.0)) + (muscle-1.0)*0.55*exp(-pow((t-0.72)/0.25,2.0)) + (waist-1.0)*0.65*exp(-pow((t-0.45)/0.23,2.0))
		torso_rows.append(Vector4(radius, lerpf(-0.76, 0.76, t) * length, radius * 1.12, -0.09 * t))
	var torso := part(body_root, MeshFactory.profile(torso_rows, 40), Vector3.ZERO, Vector3.ONE, primary, "torso")
	torso.rotation.x = PI * 0.5
	oval(pivot(body_root, Vector3.ZERO, "belly_surface"), Vector3(0, -0.20, 0.08), Vector3(w * 0.78, 0.18, 0.46 * length), secondary, "belly")
	for i in 3:
		var feature := int(p.feature)
		var z_pos := (0.30 - i * 0.28) * length
		var pos := Vector3(0, _torso_top(z_pos, length, w) - 0.07, z_pos)
		if feature == 1 or feature == 3:
			var spike := MeshFactory.sweep(Vector3.ZERO, Vector3(0, 0.10, 0), Vector3(0, 0.22, -0.06), Vector3(0, 0.32, -0.13), Vector4(0.12, 0.10, 0.06, 0.005))
			part(body_root, spike, pos, Vector3(1, 1, 0.65), accent if feature == 1 else secondary)
		elif feature in [4, 5]:
			var crystal := PrismMesh.new()
			crystal.size = Vector3(0.23, 0.48, 0.22)
			var gem := part(body_root, crystal, pos + Vector3(0, 0.09, 0), Vector3.ONE, accent)
			gem.rotation.x = -0.25
			var glow := gem.material_override as StandardMaterial3D
			glow.emission_enabled = true
			glow.emission = accent
			glow.emission_energy_multiplier = 0.8 if feature == 4 else 2.0
		elif feature == 2:
			oval(body_root, pos, Vector3(w * 0.85, 0.15, 0.20), accent)
	for z in [-1.0, 1.0]:
		for x in [-1.0, 1.0]:
			var joint := pivot(body_root, Vector3(x * w * 0.66 * _setting("stance_width"), -0.10, z * 0.43 * length), "limb_surface")
			joints.append(joint)
			_organic_limb(joint, Vector3(0, -0.29 * leg * _setting("upper_leg_ratio"), 0), 0.20 * bulk, 0.135 * bulk, 1.12, primary)
			var knee := pivot(joint, Vector3(0, -0.29 * leg * _setting("upper_leg_ratio"), 0))
			knees.append(knee)
			_lower_leg(knee, Vector3(0, -(0.26 + 0.29 * (1.0 - _setting("upper_leg_ratio"))) * leg, 0.07), 0.135 * bulk, 0.10 * bulk, 1.08, primary)
			_build_foot(knee, Vector3(0, -(0.26 + 0.29 * (1.0 - _setting("upper_leg_ratio"))) * leg, 0.07), bulk, int(p.paws), secondary, accent)
	oval(body_root, Vector3(0, 0.20, 0.46 * length), Vector3(w * 0.76, 0.32, 0.31 * length), primary, "neck")
	head_joint = pivot(body_root, Vector3(0, 0.36, 0.59 * length), "head_surface")
	head_joint.scale = Vector3.ONE * hs
	_joint_collar(head_joint, Vector3.ZERO, 0.23, primary)
	oval(head_joint, Vector3(0, 0.13, 0.12), Vector3(0.43, 0.38, 0.38) * _head_shape(int(p.head)), primary, "head")
	var snout := int(p.get("snout", 0))
	var muzzle_depth: float = [0.23 + 0.045 * int(p.head), 0.15, 0.39, 0.25, 0.28][snout]
	var muzzle_width: float = [0.27, 0.20, 0.20, 0.34, 0.18][snout]
	muzzle_width *= _setting("muzzle_width")
	muzzle_depth *= _setting("muzzle_length")
	var tip := 0.40 + muzzle_depth * 0.85
	oval(head_joint, Vector3(0, -0.015, 0.40), Vector3(muzzle_width, 0.20, muzzle_depth), secondary, "muzzle" if int(p.mouth) < 2 and archetype != 4 else "")
	oval(head_joint, Vector3(0, 0.045, tip), Vector3(0.105, 0.065, 0.055), accent)
	var mouth := int(p.get("mouth", 0))
	_build_jaw(Vector3(0, -0.10, 0.26), muzzle_width, muzzle_depth, secondary, mouth, Vector3(0, -0.015, 0.40), Vector3(muzzle_width, 0.20, muzzle_depth))
	if mouth > 0:
		oval(head_joint, Vector3(0, -0.10, tip - 0.025), Vector3(muzzle_width * 0.64, 0.035, 0.055), Color("392536"))

	var marking := int(p.get("markings", 0))
	if marking == 2:
		oval(head_joint, Vector3(0, 0.39, 0.35), Vector3(0.08, 0.10, 0.045), accent)
	for side in [-1.0, 1.0]:
		var eye := pivot(head_joint, _anchor(Vector3(0, 0.13, 0.12), Vector3(0.43, 0.38, 0.38) * _head_shape(int(p.head)), Vector3(side * 0.255, 0.20, 0.39), 0.035))
		eyes_nodes.append(eye)
		_build_brow(eye, primary, side)
		eye.scale = Vector3.ONE * eye_scale
		eye.rotation.y = side * 0.45
		oval(eye, Vector3.ZERO, Vector3(0.12, 0.145 - 0.015 * int(p.eyes), 0.065), Color("fff8eb"))
		oval(eye, Vector3(0, 0, 0.052), Vector3(0.079, 0.103, 0.035), p.eye_color)
		_build_pupil(eye, Vector3(0, 0, 0.079), Vector3(0.039, 0.075, 0.018))
		oval(eye, Vector3(-0.02, 0.038, 0.094), Vector3(0.022, 0.022, 0.009), Color.WHITE)
		var ear := pivot(head_joint, _anchor(Vector3(0, 0.13, 0.12), Vector3(0.43, 0.38, 0.38) * _head_shape(int(p.head)), Vector3(side * 0.29, 0.39, 0.04), 0.035))
		ear.rotation.z = -side * (0.30 + 0.19 * int(p.ears))
		ears_nodes.append(ear)
		ear_rest.append(ear.rotation.z)
		ear.scale = Vector3.ONE * _setting("ear_size")
		_build_ear(ear, int(p.ears), side, primary, secondary)
		_build_horn(head_joint, int(p.horns), side, Vector3(side * 0.17, 0.42, 0.15), accent, Vector3(0, 0.13, 0.12), Vector3(0.43, 0.38, 0.38) * _head_shape(int(p.head)))
	tail_joint = pivot(body_root, Vector3(0, 0.10, -0.52 * length), "tail_surface")
	var style := int(p.tail)
	var tl: float = [0.38, 0.82, 1.28, 1.05][style]
	var rise: float = [0.18, 0.32, 0.16, 0.68][style]
	var radii: Vector4 = [Vector4(0.17, 0.18, 0.10, 0.008), Vector4(0.17, 0.18, 0.12, 0.008), Vector4(0.15, 0.12, 0.07, 0.005), Vector4(0.17, 0.30, 0.26, 0.008)][style]
	var tail_mesh := MeshFactory.sweep(Vector3.ZERO, Vector3(0, rise * 0.2, -tl * 0.3), Vector3(0, rise * 0.8, -tl * 0.65), Vector3(0, rise, -tl), radii)
	part(tail_joint, tail_mesh, Vector3.ZERO, Vector3.ONE, primary, "tail")
	if style == 3:
		oval(tail_joint, Vector3(0, rise * 0.86, -tl * 0.88), Vector3(0.13, 0.16, 0.17), secondary, "tail_tip")

	_add_extra_markings(p)
	_add_element(p)
	_finish_organic(p)

func _finish_organic(p: Dictionary) -> void:
	_build_custom_attachments(p)
	if not organic_mode:
		return
	var skin := OrganicSkin.new()
	if skin.build(body_root, organic_sources, p):
		organic_skin = skin
		_paint_skin(skin)
	else:
		skin.free()
		for source in organic_sources:
			var style := int(source.get_meta("organic_style",0))
			var color: Color = source.get_meta("organic_color",Color.WHITE)
			if style == 4:
				ShellFur.attach(source,color,float(p.get("fur_length",1.0)),float(p.get("fur_density",1.0)))
			elif style == 5:
				ScaleDisplacement.apply(source,float(p.get("relief_depth",1.0)),float(p.get("texture_scale",1.0)))
			elif style == 7:
				ChitinShell.apply(source,float(p.get("relief_depth",1.0)))
	organic_sources.clear()

func _process(delta: float) -> void:
	if not is_instance_valid(body_root):
		return
	var nodes: Array[Node3D] = [body_root, head_joint, tail_joint]
	nodes.append_array(joints)
	nodes.append_array(knees)
	nodes.append_array(arms)
	nodes.append_array(wings)
	nodes.append_array(segments)
	nodes.append_array(eyes_nodes)
	nodes.append_array(ears_nodes)
	nodes.append_array(brows)
	if is_instance_valid(jaw_joint):
		nodes.append(jaw_joint)
	# Restore the authored pose before evaluating each frame. This prevents
	# unkeyed channels leaking between actions or out-of-order export samples.
	for node in nodes:
		if not rest_transforms.has(node):
			rest_transforms[node] = node.transform
	if not export_sampling and not restart_requested and motion == previous_motion and motion not in ["Idle", "Walk"] and clock >= float(CLIP_LENGTHS.get(motion, 2.0)):
		motion = base_motion
		returning_to_base = true
		returned_to_base.emit(motion)
	if motion != previous_motion or restart_requested:
		restart_requested = false
		pose_start.clear()
		for node in nodes:
			pose_start[node] = node.transform
		transition = 0.0
		previous_motion = motion
		clock = 0.0
	for node in nodes:
		node.transform = rest_transforms[node]
	var dt := delta * playback_speed
	if motion not in ["Idle", "Walk"]:
		dt = minf(dt, maxf(0.0, float(CLIP_LENGTHS.get(motion, 2.0)) - clock))
	blink_clock += delta
	# Reset channels that some clips do not animate.
	body_root.position.x = 0.0
	body_root.position.z = 0.0
	body_root.rotation = Vector3.ZERO
	body_root.scale = Vector3.ONE
	head_joint.rotation = Vector3.ZERO
	var selected_motion := motion
	if motion in ["Trot", "Creep", "Sprint"]:
		motion = "Run" if selected_motion == "Sprint" else "Walk"
		var rate := 11.0 / 8.0 if selected_motion == "Sprint" else 6.0 / 4.5 if selected_motion == "Trot" else 3.0 / 4.5
		clock *= rate
		_animate_pose(dt * rate)
		clock /= rate
	else:
		_animate_pose(dt)
	motion = selected_motion
	var pulse := sin(clock * 5.0)
	var action_phase := clampf(clock / float(CLIP_LENGTHS.get(motion, 1.0)), 0.0, 1.0)
	var action := sin(PI * action_phase)
	match motion:
		"Sleep", "Sit", "Wake Up":
			var settle := action if motion != "Wake Up" else sin(PI * action_phase) * (1.0 - action_phase)
			body_root.position.y -= ground_height * (0.28 if motion == "Sit" else 0.40) * settle
			head_joint.rotation.x += 0.30 * settle
		"Eat", "Drink":
			head_joint.rotation.x += (0.45 if motion == "Eat" else 0.62) * action
			body_root.position.y -= 0.08 * action
		"Takeoff", "Touchdown", "Fold Wings":
			var flight := action if motion != "Fold Wings" else 0.0
			body_root.position.y += flight * 0.55
			for i in wings.size():
				var side := -1.0 if i == 0 else 1.0
				wings[i].rotation.z += side * (sin(clock * 10.0) * 0.65 * flight - 0.45 * action if motion == "Fold Wings" else sin(clock * 10.0) * 0.65 * flight)
		"Shake Off":
			body_root.rotation.z = sin(action_phase * TAU * 3.0) * action * 0.12
			head_joint.rotation.y = sin(action_phase * TAU * 3.0 - 0.65) * action * 0.32
		"Celebrate":
			body_root.position.y += pow(sin(action_phase * TAU), 2.0) * action * 0.28
			head_joint.rotation.x = -0.22 * action
			for arm in arms:
				arm.rotation.x -= 0.65 * action
		"Claw Swipe":
			var swipe := sin(PI * smoothstep(0.12, 0.9, action_phase))
			body_root.rotation.y = -0.28 * swipe
			body_root.position.z = 0.12 * swipe
			if not arms.is_empty():
				arms[0].rotation.x -= 0.95 * swipe
				arms[0].rotation.z += 0.45 * swipe
			elif not joints.is_empty():
				joints[0].rotation.x -= 0.75 * swipe
				if not knees.is_empty():
					knees[0].rotation.x += 0.55 * swipe
		"Stagger":
			body_root.position.z = -0.22 * action
			body_root.rotation.z = sin(action_phase * TAU * 2.0) * action * 0.18
			head_joint.rotation.x = 0.25 * action
		"Wing Display":
			for i in wings.size():
				var side := -1.0 if i == 0 else 1.0
				wings[i].rotation.z = lerpf(wings[i].rotation.z, side * 0.18, action)
				wings[i].rotation.y += side * 0.12 * action
		"Land":
			body_root.position.y -= 0.10 * action
			body_root.rotation.x = 0.12 * action
		"Tail Whip":
			tail_joint.rotation.y = sin(action_phase * TAU) * action * 1.15
			body_root.rotation.y = -sin(action_phase * TAU) * action * 0.18
		"Headbutt":
			body_root.position.z = 0.26 * action
			head_joint.rotation.x = 0.42 * action
		"Threaten":
			head_joint.rotation.x = -0.22 * action
			body_root.scale *= Vector3(1.0 + 0.06 * action, 1.0 + 0.05 * action, 1.0)
		"Sniff":
			head_joint.rotation.x = 0.20 * action + sin(clock * 18.0) * 0.045 * action
		"Glide":
			body_root.position.y += 0.52 * action
			for i in wings.size():
				wings[i].rotation.z = (-1.0 if i == 0 else 1.0) * 0.10 * action
		"Pounce":
			body_root.position.y += 0.42 * action
			body_root.position.z = 0.48 * action
			head_joint.rotation.x = -0.24 * action
		"Roar":
			head_joint.rotation.x = -0.35 * action
		"Look Around":
			head_joint.rotation.y = sin(action_phase * TAU) * 0.48
		"Dodge":
			body_root.position.x = 0.32 * action
			body_root.rotation.z = -0.18 * action
		"Attack":
			body_root.position.z = 0.22 * maxf(0.0, pulse)
			head_joint.rotation.x = -0.30 * maxf(0.0, pulse)
		"Heavy Attack":
			var strike := sin(PI * smoothstep(0.18, 0.85, action_phase))
			body_root.position.z = 0.38 * strike
			body_root.rotation.x = 0.22 * strike
			head_joint.rotation.x = -0.38 * strike
			if archetype in [2, 3, 7]:
				body_root.scale *= Vector3(1.0 + 0.15 * strike, 1.0 - 0.12 * strike, 1.0 + 0.15 * strike)
			for arm in arms:
				arm.rotation.x = -0.8 * strike
		"Cast":
			body_root.position.y += 0.16 * action
			head_joint.rotation.x = -0.28 * action
			for wing in wings:
				wing.rotation.z *= 1.0 + action
		"Guard":
			body_root.position.y -= 0.12 * action
			head_joint.rotation.x = 0.32 * action
			for arm in arms:
				arm.rotation.x = -0.55 * action
		"Damage":
			body_root.rotation.z = sin(clock * 16.0) * 0.13 * maxf(0.0, pulse)
			body_root.position.z = -0.12 * maxf(0.0, pulse)
		"Faint":
			var fall := smoothstep(0.0, 1.0, minf(clock, 1.0))
			body_root.rotation.z = fall * 1.15
			body_root.position.y = lerpf(ground_height, ground_height * 0.48, fall)
		_:
			body_root.position.z = 0.0
	if motion == "Faint":
		body_root.position.z = 0.0
	if is_instance_valid(jaw_joint):
		var opening := 0.015 + 0.012 * sin(clock * 2.0)
		if motion in ["Attack", "Bite", "Heavy Attack"]:
			opening = 0.48 * maxf(0.0, sin(clock * 5.0))
		elif motion in ["Roar", "Threaten"]:
			opening = 0.55 * action
		elif motion in ["Eat", "Drink"]:
			opening = 0.16 * action * (1.0 + sin(clock * 12.0))
		elif motion == "Damage":
			opening = 0.24 * maxf(0.0, pulse)
		jaw_joint.rotation.x = opening
	for i in brows.size():
		var side := -1.0 if i % 2 == 0 else 1.0
		brows[i].rotation.z = side * (0.38 if motion in ["Attack", "Bite"] else -0.20 if motion == "Damage" else 0.06)
	var blink := 1.0 - 0.94 * exp(-pow((fmod(blink_clock + 1.2, 3.8) - 1.9) / 0.085, 2.0))
	var expression := int(surface_settings.get("expression", 0))
	var openness: float = [1.0, 0.78, 0.68, 1.12, 1.08][expression]
	for i in eyes_nodes.size():
		var eye := eyes_nodes[i]
		eye.scale = Vector3(eye_scale * _setting("eye_width"), eye_scale * _setting("eye_height") * openness * (0.06 if motion == "Faint" and clock > 1.0 else blink * (1.0 - 0.94 * action if motion == "Sleep" else 1.0)), eye_scale)
		eye.rotation.z = (-1.0 if i % 2 == 0 else 1.0) * (_setting("eye_tilt") - 1.0) * 0.65
		if i < brows.size():
			brows[i].rotation.z += (-1.0 if i % 2 == 0 else 1.0) * float([0.0, -0.12, 0.35, -0.32, 0.16][expression])
	for i in ears_nodes.size():
		ears_nodes[i].rotation.z = ear_rest[i] + sin(clock * 3.0 + i * PI) * 0.055
	if organic_mode and archetype != 2 and motion in ["Idle", "Walk"]:
		var breath := sin(clock * (2.0 if motion == "Idle" else 4.5)) * 0.018
		body_root.scale *= Vector3(1.0+breath, 1.0+breath*0.3, 1.0-breath*0.25)
	body_root.rotation.x += (_setting("posture") - 1.0) * 0.28
	if motion in ["Walk", "Trot", "Creep", "Run", "Sprint"]:
		var personality := clampi(int(surface_settings.get("personality", 0)), 0, 5)
		var gait_weight: float = [1.0, 1.25, 0.65, 0.85, 0.55, 0.75][personality]
		var sway := sin(clock * 4.5) * 0.025 * gait_weight * _setting("motion_intensity")
		body_root.rotation.x += sway
	if motion in ["Idle", "Walk", "Trot", "Creep", "Run", "Sprint", "Land", "Sit", "Sleep", "Wake Up", "Eat", "Drink"]:
		_ground_legs()
	_secondary_motion(action)
	_update_effects()
	transition = minf(1.0, transition + delta / (0.45 if returning_to_base or motion == "Idle" else 0.18))
	if transition < 1.0:
		var weight := smoothstep(0.0, 1.0, transition)
		for node in nodes:
			if pose_start.has(node):
				var start: Transform3D = pose_start[node]
				node.transform = start.interpolate_with(node.transform, weight)
	else:
		pose_start.clear()
	if is_instance_valid(organic_skin):
		organic_skin.update_pose()

# Analytic follow-through: depends only on clip time, so preview and export agree.
func _secondary_motion(envelope: float) -> void:
	var moving := motion in ["Walk", "Run", "Trot", "Creep", "Sprint"]
	var rate: float = 11.0 if motion == "Sprint" else 8.0 if motion == "Run" else 6.0 if motion == "Trot" else 3.0 if motion == "Creep" else 4.5
	var phase := clock * rate
	var personality := clampi(int(surface_settings.get("personality", 0)), 0, 5)
	var personality_gain: float = [1.0, 1.5, 0.65, 1.2, 0.55, 0.8][personality]
	var strength := (1.0 if motion in ["Idle", "Walk"] else envelope) * personality_gain * _setting("motion_intensity")
	if moving and archetype in [0, 1, 4, 5, 8, 9]:
		var weight_shift := sin(phase) * strength
		# Rotate above the planted feet; do not translate the root after IK.
		head_joint.rotation.y += weight_shift * 0.045
		head_joint.rotation.x += sin(phase * 2.0 - 0.5) * 0.035 * strength
		if archetype in [0, 1, 5]:
			tail_joint.rotation.y += sin(phase - 0.9) * 0.13 * strength
			tail_joint.rotation.x += cos(phase * 2.0 - 0.7) * 0.045 * strength
		for i in ears_nodes.size():
			ears_nodes[i].rotation.x += sin(phase - 0.8 - float(i) * 0.3) * 0.10 * strength
	elif motion in ["Pounce", "Jump", "Land", "Dodge", "Headbutt", "Shake Off", "Stagger", "Celebrate", "Claw Swipe"]:
		var follow := sin(clock * 11.0 - 0.8) * strength
		if archetype in [0, 1, 5, 6, 7]:
			tail_joint.rotation.y += follow * 0.20
			tail_joint.rotation.x += follow * 0.10
		for i in ears_nodes.size():
			ears_nodes[i].rotation.x += follow * 0.18
		for i in wings.size():
			wings[i].rotation.z += (-1.0 if i == 0 else 1.0) * follow * 0.09
	if motion == "Glide":
		for i in wings.size():
			var side := -1.0 if i == 0 else 1.0
			wings[i].rotation.z = lerpf(wings[i].rotation.z, side * (0.10 + sin(clock * 3.0) * 0.045), envelope)

func _ground_legs() -> void:
	if archetype not in [0, 1, 4, 5]:
		return
	var rate: float = 11.0 if motion == "Sprint" else 8.0 if motion == "Run" else 6.0 if motion == "Trot" else 3.0 if motion == "Creep" else 4.5
	for i in mini(joints.size(), knees.size()):
		var hip := joints[i]
		var knee := knees[i]
		if not foot_offsets.has(knee):
			continue
		var end: Vector3 = foot_offsets[knee]
		var rest: Vector3 = foot_rest[knee]
		var a := knee.position.length()
		var b := end.length()
		var offset := PI if (i in [1, 2] if archetype in [0, 5] else i % 2 == 1) else 0.0
		var phase := fposmod((clock * rate + offset) / TAU, 1.0)
		var stride := 0.21 if motion == "Sprint" else 0.16 if motion == "Run" else 0.07 if motion == "Creep" else 0.10
		var stance := 0.48 if motion in ["Run", "Sprint"] else 0.64
		var lift := 0.0
		var travel := 0.0
		if motion in ["Walk", "Trot", "Creep", "Run", "Sprint"]:
			if phase < stance:
				travel = lerpf(stride, -stride, phase / stance)
			else:
				var swing := (phase - stance) / (1.0 - stance)
				travel = lerpf(-stride, stride, smoothstep(0.0, 1.0, swing))
				lift = sin(PI * swing) * (0.13 if motion in ["Run", "Sprint"] else 0.09)
		var target := rest + Vector3(0, lift, travel)
		var local := body_root.transform.affine_inverse() * target - hip.position
		var distance := clampf(Vector2(local.y, local.z).length(), absf(a-b)+0.001, a+b-0.001)
		var angle := atan2(-local.z, -local.y)
		var bend := acos(clampf((distance*distance-a*a-b*b)/(2.0*a*b), -1.0, 1.0))
		var first := angle - atan2(b*sin(bend), a+b*cos(bend))
		hip.rotation.x = first
		knee.rotation.x = bend - atan2(-end.z, -end.y)

func _animate_pose(delta: float) -> void:
	if not is_instance_valid(body_root):
		return
	clock += delta
	if archetype >= 7:
		_animate_special()
		return
	if archetype >= 4:
		_animate_new()
		return
	if archetype != 0:
		_animate_alternate()
		return
	var speed := 8.0 if motion == "Run" else 4.5
	var moving := motion in ["Walk", "Run", "Slither"]
	var phase := clock * speed
	body_root.position.y = ground_height + (absf(sin(phase)) * 0.055 if moving else sin(clock * 2.0) * 0.018)
	for i in joints.size():
		joints[i].rotation.x = sin(phase + (PI if i in [1, 2] else 0.0)) * (0.48 if motion == "Run" else 0.28) if moving else 0.0
	for i in knees.size():
		var stride := sin(phase + (PI if i in [1, 2] else 0.0))
		knees[i].rotation.x = maxf(0.0, -stride) * (0.65 if motion == "Run" else 0.35) if moving else 0.0
	head_joint.rotation.x = sin(clock * 2.0) * 0.035
	tail_joint.rotation.y = sin(clock * 3.0) * 0.22
	if motion == "Jump":
		body_root.position.y += absf(sin(clock * 3.0)) * 0.48
	if motion == "Bite":
		head_joint.rotation.x = sin(clock * 5.0) * 0.23

func _add_element(p: Dictionary) -> void:
	if int(p.get("element", 0)) == 0:
		return
	element_fx = ElementFX.new()
	element_fx.set_meta("creature_element_root", true)
	body_root.add_child(element_fx)
	element_fx.setup(p)
	element_fx.sample(0.0, "Idle", 1.0)

func _update_effects() -> void:
	if is_instance_valid(element_fx):
		element_fx.sample(clock, motion, float(CLIP_LENGTHS.get(motion, 1.0)))


func _build_alternate(p: Dictionary) -> void:
	var primary: Color = p.primary
	var secondary: Color = p.secondary
	var accent: Color = p.accent
	body_color = primary
	surface_style = int(p.surface)
	var bulk: float = p.bulk
	var leg: float = p.legs
	var length: float = p.length
	ground_height = 0.85 * leg if archetype == 1 else (0.48 if archetype == 2 else 1.0)
	body_root = pivot(self, Vector3(0, ground_height, 0))
	var w: float = 0.43 * bulk * [0.85, 1.0, 0.95, 1.25][int(p.body)]
	if archetype == 1:
		oval(body_root, Vector3.ZERO, Vector3(w, 0.48, 0.36 * length), primary, "torso")
		oval(body_root, Vector3(0, -0.04, 0.27), Vector3(w * 0.75, 0.35, 0.14), secondary, "belly")
		for side in [-1.0, 1.0]:
			var hip := pivot(body_root, Vector3(side * w * 0.65 * _setting("stance_width"), -0.22, 0), "limb_surface")
			joints.append(hip)
			_organic_limb(hip, Vector3(0, -0.32 * leg * _setting("upper_leg_ratio"), 0), 0.20, 0.125, 1.1, primary)
			var knee := pivot(hip, Vector3(0, -0.32 * leg * _setting("upper_leg_ratio"), 0))
			knees.append(knee)
			_lower_leg(knee, Vector3(0, -(0.25 + 0.32 * (1.0 - _setting("upper_leg_ratio"))) * leg, 0.12), 0.125, 0.09, 1.1, primary)
			_build_foot(knee, Vector3(0, -(0.25 + 0.32 * (1.0 - _setting("upper_leg_ratio"))) * leg, 0.12), bulk, int(p.paws), secondary, accent)
			var arm := pivot(body_root, Vector3(side * w, 0.20, 0.08), "limb_surface")
			arms.append(arm)
			_organic_limb(arm, Vector3(side * 0.13, -0.33, 0.09), 0.145, 0.10, 1.0, primary)
			oval(arm, Vector3(side * 0.13, -0.33, 0.09), Vector3(0.13, 0.12, 0.14), secondary, "limb")
	elif archetype == 2:
		oval(body_root, Vector3.ZERO, Vector3(w * 1.45, 0.48, 0.55 * length), primary, "torso")
		oval(body_root, Vector3(0, -0.24, 0.22), Vector3(w, 0.20, 0.36), secondary, "belly")
	else:
		var taper := MeshFactory.sweep(Vector3(0, -0.65, -0.22), Vector3(0, -0.35, 0), Vector3(0, 0.05, 0), Vector3(0, 0.45, 0), Vector4(0.015, w * 0.85, w * 1.5, 0.08))
		part(body_root, taper, Vector3.ZERO, Vector3(1, 1, length), primary, "torso")
		oval(body_root, Vector3(0, 0.24, 0), Vector3(w * 1.1, 0.32, 0.38 * length), primary, "torso")
		for side in [-1.0, 1.0]:
			var arm := pivot(body_root, Vector3(side * w * 0.8, 0, 0), "limb_surface")
			arms.append(arm)
			oval(arm, Vector3(side * 0.17, -0.08, 0), Vector3(0.25, 0.13, 0.15), secondary, "limb")
	head_joint = pivot(body_root, Vector3(0, 0.47 if archetype == 1 else 0.12, 0.14 if archetype == 1 else 0.32), "head_surface")
	head_joint.scale = Vector3.ONE * float(p.head_size)
	if archetype == 1:
		_joint_collar(head_joint, Vector3(0, -0.09, 0), 0.23, primary)
		oval(head_joint, Vector3(0, 0.12, 0), Vector3(0.40, 0.35, 0.38) * _head_shape(int(p.head)), primary, "head")
		oval(head_joint, Vector3(0, -0.02, 0.31), Vector3(0.23, 0.15, 0.15 + 0.04 * int(p.snout)), secondary, "muzzle" if int(p.mouth) < 2 and archetype != 4 else "")
	for side in [-1.0, 1.0]:
		var eye_pos := Vector3(side * 0.19, 0.14, 0.29 if archetype == 1 else 0.17)
		if archetype == 1:
			eye_pos = _anchor(Vector3(0, 0.12, 0), Vector3(0.40, 0.35, 0.38) * _head_shape(int(p.head)), eye_pos, 0.035)
		else:
			var center := Vector3.ZERO if archetype == 2 else Vector3(0, 0.24, 0)
			var radii := Vector3(w * 1.45, 0.48, 0.55 * length) if archetype == 2 else Vector3(w * 1.1, 0.32, 0.38 * length)
			eye_pos = (_anchor(center, radii, head_joint.position + eye_pos * head_joint.scale, 0.035) - head_joint.position) / head_joint.scale
		var eye := pivot(head_joint, eye_pos)
		eyes_nodes.append(eye)
		_build_brow(eye, primary, side)
		eye.scale = Vector3.ONE * eye_scale
		oval(eye, Vector3.ZERO, Vector3(0.12, 0.15 - 0.015 * int(p.eyes), 0.07), Color("fff8eb"))
		oval(eye, Vector3(0, 0, 0.06), Vector3(0.078, 0.10, 0.035), p.eye_color)
		_build_pupil(eye, Vector3(0, 0, 0.087), Vector3(0.04, 0.065, 0.018))
		oval(eye, Vector3(-0.02, 0.035, 0.103), Vector3(0.018, 0.018, 0.009), Color.WHITE)
		if archetype == 1 or int(p.ears) > 0:
			var ear_pos := Vector3(side * 0.28, 0.38, -0.04)
			if archetype == 1:
				ear_pos = _anchor(Vector3(0, 0.12, 0), Vector3(0.40, 0.35, 0.38) * _head_shape(int(p.head)), ear_pos, 0.035)
			else:
				var center := Vector3.ZERO if archetype == 2 else Vector3(0, 0.24, 0)
				var radii := Vector3(w * 1.45, 0.48, 0.55 * length) if archetype == 2 else Vector3(w * 1.1, 0.32, 0.38 * length)
				ear_pos = (_anchor(center, radii, head_joint.position + ear_pos * head_joint.scale, 0.035) - head_joint.position) / head_joint.scale
			var ear := pivot(head_joint, ear_pos, "head_surface")
			oval(ear, Vector3.ZERO, Vector3(0.10, 0.14 + 0.06 * int(p.ears), 0.10), primary, "ear")
			ear.rotation.z = -side * 0.45
			ears_nodes.append(ear)
			ear_rest.append(ear.rotation.z)
			ear.scale = Vector3.ONE * _setting("ear_size")
		if archetype == 1:
			_build_horn(head_joint, int(p.horns), side, Vector3(side * 0.15, 0.48, 0), accent, Vector3(0, 0.12, 0), Vector3(0.40, 0.35, 0.38) * _head_shape(int(p.head)))
		else:
			# These archetypes have no separate skull: anchor to their body crown.
			var crown_center := Vector3.ZERO if archetype == 2 else Vector3(0, 0.24, 0)
			var crown_radii := Vector3(w * 1.45, 0.48, 0.55 * length) if archetype == 2 else Vector3(w * 1.1, 0.32, 0.38 * length)
			_build_horn(body_root, int(p.horns), side, crown_center + Vector3(side * crown_radii.x * 0.45, crown_radii.y, 0), accent, crown_center, crown_radii)
	_build_jaw(Vector3(0, -0.08, 0.24 if archetype == 1 else 0.10), 0.17 if archetype == 1 else 0.12, 0.19 if archetype == 1 else 0.10, secondary, int(p.mouth), Vector3(0, -0.02, 0.31) if archetype == 1 else Vector3(0, -0.02, 0.16), Vector3(0.23, 0.15, 0.15 + 0.04 * int(p.snout)) if archetype == 1 else Vector3(0.12, 0.10, 0.10))
	tail_joint = pivot(body_root, _anchor(Vector3.ZERO, Vector3(w, 0.48, 0.36 * length), Vector3(0, -0.12, -0.30 * length), 0.09), "tail_surface")
	if archetype == 1:
		var tl := 0.45 + 0.22 * int(p.tail)
		var tail := MeshFactory.sweep(Vector3.ZERO, Vector3(0, -0.10, -tl * 0.35), Vector3(0, -0.05, -tl * 0.75), Vector3(0, 0.12, -tl), Vector4(0.18, 0.14, 0.08, 0.005))
		part(tail_joint, tail, Vector3.ZERO, Vector3.ONE, primary, "tail")
	if int(p.feature) > 0:
		for i in 3:
			var gem := PrismMesh.new()
			gem.size = Vector3(0.15, 0.25, 0.16)
			part(body_root, gem, Vector3((i - 1) * 0.18, 0.30, -0.25), Vector3.ONE, accent)
	_add_extra_markings(p)
	_add_element(p)

func _animate_alternate() -> void:
	var moving := motion in ["Walk", "Run", "Slither"]
	var phase := clock * (8.0 if motion == "Run" else 4.5)
	body_root.scale = Vector3.ONE
	body_root.position.y = ground_height + sin(clock * 2.0) * 0.025
	body_root.rotation.z = 0.0
	head_joint.rotation.x = sin(clock * 2.0) * 0.035
	if archetype == 1:
		for i in joints.size():
			var stride := sin(phase + i * PI)
			joints[i].rotation.x = stride * 0.48 if moving else 0.0
			knees[i].rotation.x = maxf(0.0, -stride) * 0.55 if moving else 0.0
			arms[i].rotation.x = -stride * 0.35 if moving else 0.0
		tail_joint.rotation.y = sin(clock * 3.0) * 0.25
	elif archetype == 2:
		var squash := sin(phase if moving else clock * 2.0) * (0.17 if moving else 0.045)
		body_root.scale = Vector3(1.0 / sqrt(1.0 + squash), 1.0 + squash, 1.0 / sqrt(1.0 + squash))
		body_root.position.y = ground_height * body_root.scale.y + (absf(sin(phase)) * 0.20 if moving else 0.0)
	else:
		body_root.position.y = ground_height + sin(clock * (4.0 if moving else 2.0)) * 0.12
		body_root.rotation.z = sin(clock * 2.0) * 0.07
		for i in arms.size():
			arms[i].rotation.z = sin(clock * 3.0 + i * PI) * 0.25
	if motion == "Jump":
		body_root.position.y += absf(sin(clock * 3.0)) * 0.48
	if motion == "Bite":
		head_joint.rotation.x = sin(clock * 5.0) * 0.23


func _build_new(p: Dictionary) -> void:
	var primary: Color = p.primary
	var secondary: Color = p.secondary
	var accent: Color = p.accent
	body_color = primary
	surface_style = int(p.surface)
	var length: float = p.length
	var bulk: float = p.bulk
	var leg: float = p.legs
	ground_height = 0.28 if archetype == 6 else 0.72 * leg
	body_root = pivot(self, Vector3(0, ground_height, 0))
	if archetype == 6:
		var parent: Node3D = body_root
		for i in 10:
			var joint := pivot(parent, Vector3(0, 0, -0.20 * length if i > 0 else 0.0))
			segments.append(joint)
			var radius := (0.29 - i * 0.022) * bulk
			oval(joint, Vector3.ZERO, Vector3(radius, radius * 0.85, 0.23 * length), primary, "torso")
			oval(joint, Vector3(0, -radius * 0.55, 0), Vector3(radius * 0.75, radius * 0.35, 0.18 * length), secondary, "belly")
			parent = joint
	else:
		oval(body_root, Vector3.ZERO, Vector3(0.38 * bulk, 0.39, 0.58 * length), primary, "torso")
		if archetype == 5:
			oval(body_root, Vector3(0, 0.22, 0.36 * length), Vector3(0.24 * bulk, 0.36, 0.29 * length), primary, "neck")
			for i in 4:
				var spine := MeshFactory.sweep(Vector3.ZERO, Vector3(0, 0.12, 0), Vector3(0, 0.23, -0.08), Vector3(0, 0.28, -0.13), Vector4(0.09, 0.07, 0.04, 0.004))
				part(body_root, spine, _anchor(Vector3.ZERO, Vector3(0.38 * bulk, 0.39, 0.58 * length), Vector3(0, 0.31, (0.3 - i * 0.19) * length), 0.07), Vector3.ONE, accent)
		oval(body_root, Vector3(0, -0.17, 0.23), Vector3(0.29 * bulk, 0.25, 0.34), secondary, "belly")
		for side in [-1.0, 1.0]:
			for z in ([0.0] if archetype == 4 else [-0.34, 0.34]):
				var hip := pivot(body_root, Vector3(side * 0.26 * bulk * _setting("stance_width"), -0.16, z * length), "limb_surface")
				joints.append(hip)
				_organic_limb(hip, Vector3(0, -0.28 * leg * _setting("upper_leg_ratio"), 0), 0.145, 0.11, 1.1, primary)
				var knee := pivot(hip, Vector3(0, -0.28 * leg * _setting("upper_leg_ratio"), 0))
				knees.append(knee)
				_lower_leg(knee, Vector3(0, -(0.15 + 0.28 * (1.0 - _setting("upper_leg_ratio"))) * leg, 0.09), 0.11, 0.075, 1.1, primary)
				_build_foot(knee, Vector3(0, -(0.15 + 0.28 * (1.0 - _setting("upper_leg_ratio"))) * leg, 0.09), bulk, int(p.paws), secondary, accent)
			var wing := pivot(body_root, _anchor(Vector3.ZERO, Vector3(0.38 * bulk, 0.39, 0.58 * length), Vector3(side * 0.29 * bulk, 0.20, 0), 0.10), "wing_surface")
			wings.append(wing)
			wing.scale = Vector3(float(p.wing_span), 1.0, float(p.wing_chord))
			var style := int(p.wings)
			if organic_mode and style != 0:
				oval(wing, Vector3(side*0.055,0,0), Vector3(0.14,0.095,0.115), primary, "wing")
			if style == 0:
				oval(wing, Vector3(side * 0.30, 0, -0.04), Vector3(0.39, 0.09, 0.24), primary, "wing")
				for i in 7:
					var feather := oval(wing, Vector3(side * (0.23 + i * 0.095), 0, -i * 0.065), Vector3(0.34, 0.065, 0.13), secondary if i % 2 == 0 else primary)
					feather.rotation.y = side * (0.25 + i * 0.12)
			else:
				var mesh := SurfaceTool.new()
				mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
				var points := [Vector3.ZERO, Vector3(side * 0.95, 0.18, -0.20), Vector3(side * 0.70, 0.04, -0.76), Vector3(side * 0.49, 0.08, -0.47), Vector3(side * 0.36, 0.0, -0.68), Vector3(side * 0.22, 0, -0.42)]
				if style == 2:
					points[1] *= 0.65
				for index in [0, 1, 2, 0, 2, 3, 0, 3, 4, 0, 4, 5]:
					mesh.add_vertex(points[index])
				mesh.generate_normals()
				var membrane := part(wing, mesh.commit(), Vector3.ZERO, Vector3.ONE, secondary)
				var mat := membrane.material_override as StandardMaterial3D
				mat.cull_mode = BaseMaterial3D.CULL_DISABLED
				for i in [1, 2, 4, 5]:
					var tip: Vector3 = points[i]
					part(wing, MeshFactory.sweep(Vector3.ZERO, tip * 0.33, tip * 0.66, tip, Vector4(0.055, 0.045, 0.025, 0.005)), Vector3.ZERO, Vector3.ONE, primary)
	head_joint = pivot(body_root, Vector3(0, 0.20 if archetype == 6 else 0.36, 0.20 if archetype == 6 else 0.40 * length), "head_surface")
	head_joint.scale = Vector3.ONE * float(p.head_size)
	oval(head_joint, Vector3.ZERO, Vector3(0.34, 0.30, 0.34) * _head_shape(int(p.head)), primary, "head")
	oval(head_joint, Vector3(0, -0.09, 0.28), Vector3(0.18, 0.11, 0.19 + 0.025 * int(p.snout)), secondary, "muzzle" if int(p.mouth) < 2 and archetype != 4 else "")
	_build_jaw(Vector3(0, -0.15, 0.20), 0.14, 0.23 if archetype == 4 else 0.17, accent if archetype == 4 else secondary, int(p.mouth), Vector3(0, -0.09, 0.28), Vector3(0.18, 0.11, 0.19 + 0.025 * int(p.snout)))
	if archetype == 4:
		part(head_joint, MeshFactory.sweep(Vector3.ZERO, Vector3(0, 0, 0.10), Vector3(0, -0.03, 0.20), Vector3(0, -0.06, 0.28), Vector4(0.14, 0.11, 0.07, 0.005)), Vector3(0, -0.08, 0.28), Vector3.ONE, accent)
	for side in [-1.0, 1.0]:
		var eye := pivot(head_joint, _anchor(Vector3.ZERO, Vector3(0.34, 0.30, 0.34) * _head_shape(int(p.head)), Vector3(side * 0.20, 0.10, 0.25), 0.035))
		eyes_nodes.append(eye)
		_build_brow(eye, primary, side)
		eye.scale = Vector3.ONE * eye_scale
		eye.rotation.y = side * 0.35
		oval(eye, Vector3.ZERO, Vector3(0.105, 0.12 - 0.012 * int(p.eyes), 0.07), Color.WHITE)
		oval(eye, Vector3(0, 0, 0.06), Vector3(0.065, 0.085, 0.025), p.eye_color)
		_build_pupil(eye, Vector3(0, 0, 0.08), Vector3(0.03, 0.05, 0.012))
		oval(eye, Vector3(-0.018, 0.027, 0.09), Vector3(0.014, 0.014, 0.008), Color.WHITE)
		_build_horn(head_joint, int(p.horns), side, Vector3(side * 0.17, 0.32, -0.05), accent, Vector3.ZERO, Vector3(0.34, 0.30, 0.34) * _head_shape(int(p.head)))
	tail_joint = pivot(body_root, Vector3(0, 0, -0.48 * length), "tail_surface")
	if archetype != 6:
		var tl := 0.45 + 0.20 * int(p.tail)
		part(tail_joint, MeshFactory.sweep(Vector3.ZERO, Vector3(0, 0.06, -tl * 0.33), Vector3(0, 0.12, -tl * 0.66), Vector3(0, 0.20, -tl), Vector4(0.16, 0.12, 0.07, 0.005)), Vector3.ZERO, Vector3.ONE, primary, "tail")
	_add_extra_markings(p)
	_add_element(p)

func _animate_new() -> void:
	var moving := motion in ["Walk", "Run", "Slither"]
	var flying := motion in ["Jump", "Fly"] and archetype != 6
	var phase := clock * (8.0 if motion == "Run" else 4.5)
	body_root.position.y = ground_height + (0.65 + sin(phase) * 0.08 if flying else sin(clock * 2.0) * 0.015)
	for i in joints.size():
		var offset := PI if (i in [1, 2] if archetype == 5 else i == 1) else 0.0
		joints[i].rotation.x = sin(phase + offset) * 0.40 if moving else 0.0
		if i < knees.size():
			knees[i].rotation.x = maxf(0.0, -sin(phase + offset)) * 0.45 if moving else 0.0
	for i in wings.size():
		var side := -1.0 if i == 0 else 1.0
		wings[i].rotation.z = side * (sin(clock * 9.0) * 0.65 if flying else -0.45 + sin(clock * 2.0) * 0.04)
	for i in segments.size():
		segments[i].rotation.y = sin(phase - i * 0.65) * (0.22 if moving else 0.035)
	head_joint.rotation.x = sin(clock * 5.0) * 0.22 if motion == "Bite" else 0.0
	tail_joint.rotation.y = sin(clock * 3.0) * 0.20

func _head_shape(style: int) -> Vector3:
	match style:
		1: return Vector3(1.12, 0.88, 1.0)
		2: return Vector3(0.90, 1.0, 1.08)
		3: return Vector3(0.95, 0.92, 1.18)
	return Vector3.ONE

# Project a preferred attachment direction onto an ellipsoid, with root overlap.
func _anchor(center: Vector3, radii: Vector3, target: Vector3, inset: float = 0.06) -> Vector3:
	var direction := target - center
	if direction.length_squared() < 0.000001:
		direction = Vector3.UP
	var surface := center + direction / maxf((direction / radii).length(), 0.001)
	var normal := ((surface - center) / (radii * radii)).normalized()
	return surface - normal * inset

# The quadruped torso uses a longitudinal profile rather than an ellipsoid.
func _torso_top(z: float, length: float, w: float) -> float:
	var t := clampf((z / length + 0.76) / 1.52, 0.0, 1.0)
	var envelope := pow(maxf(0.0001, sin(PI * t)), 0.55)
	var chest := 0.92 + 0.16 * exp(-pow((t - 0.72) / 0.20, 2.0))
	return w * 1.30 * envelope * chest * 1.12 + 0.09 * t

func _build_horn(parent: Node3D, style: int, side: float, origin: Vector3, color: Color, center: Vector3, radii_head: Vector3) -> void:
	if style == 0:
		return
	# Project onto the actual ellipsoid and bury the root below its surface.
	var direction := origin - center
	var normalized := direction / radii_head
	var surface := center + direction / maxf(normalized.length(), 0.001)
	var normal := ((surface - center) / (radii_head * radii_head)).normalized()
	origin = surface - normal * 0.075
	oval(parent, surface - normal * 0.045, Vector3(0.092, 0.085, 0.092), color)
	var a := Vector3(0, 0.12, 0)
	var b := Vector3(side * 0.05, 0.26, -0.03)
	var c := Vector3(side * 0.08, 0.40, -0.06)
	var radii := Vector4(0.09, 0.075, 0.04, 0.004)
	if style == 2:
		a = Vector3(side * 0.14, 0.10, 0)
		b = Vector3(side * 0.26, 0.18, -0.06)
		c = Vector3(side * 0.19, 0.32, -0.15)
	elif style == 3:
		a = Vector3(side * 0.08, 0.16, -0.05)
		b = Vector3(side * 0.12, 0.35, -0.16)
		c = Vector3(side * 0.23, 0.48, -0.24)
	part(parent, MeshFactory.sweep(Vector3.ZERO, a, b, c, radii), origin, Vector3.ONE, color)
	if style == 3:
		var branch := Vector3.ZERO.bezier_interpolate(a, b, c, 0.38)
		part(parent, MeshFactory.sweep(branch, branch + Vector3(side * 0.10, 0.08, 0), branch + Vector3(side * 0.17, 0.15, 0), branch + Vector3(side * 0.20, 0.25, 0), Vector4(0.055, 0.045, 0.025, 0.004)), origin, Vector3.ONE, color)

func _build_ear(parent: Node3D, style: int, side: float, primary: Color, secondary: Color) -> void:
	match style:
		0:
			oval(parent, Vector3(0, 0.10, 0), Vector3(0.15, 0.17, 0.09), primary, "ear")
			oval(parent, Vector3(0, 0.11, 0.07), Vector3(0.10, 0.11, 0.035), secondary)
		1:
			oval(parent, Vector3(0, 0.22, 0), Vector3(0.12, 0.30, 0.08), primary, "ear")
			oval(parent, Vector3(0, 0.24, 0.065), Vector3(0.075, 0.23, 0.025), secondary)
		2:
			part(parent, MeshFactory.sweep(Vector3.ZERO, Vector3(0, 0.12, 0), Vector3(side * 0.04, 0.26, 0), Vector3(side * 0.07, 0.43, 0), Vector4(0.10, 0.17, 0.09, 0.004), 0.55), Vector3.ZERO, Vector3.ONE, primary, "ear")
			oval(parent, Vector3(0, 0.16, 0.06), Vector3(0.075, 0.13, 0.025), secondary)
		3:
			part(parent, MeshFactory.sweep(Vector3.ZERO, Vector3(side * 0.12, 0.15, 0), Vector3(side * 0.25, 0.08, 0), Vector3(side * 0.32, -0.15, 0), Vector4(0.10, 0.16, 0.12, 0.035), 0.65), Vector3.ZERO, Vector3.ONE, primary, "ear")



func _build_jaw(origin: Vector3, width: float, depth: float, tint: Color, style: int, upper_center: Vector3, upper_radii: Vector3) -> void:
	jaw_joint = pivot(head_joint, origin)
	var center := Vector3(0, -0.025, depth * 0.62)
	var radii := Vector3(width * 0.83, 0.065, depth * 0.85)
	var tooth_x: float = minf(upper_radii.x, radii.x) * 0.52
	if style == 2:
		# Shorten the opposing lip behind the vertical upper canines.
		var fang_z: float = upper_center.z + upper_radii.z * 0.72
		var front_limit: float = fang_z - origin.z - 0.028
		radii.z = minf(radii.z, maxf(0.025, (front_limit - (center.z - radii.z)) * 0.5))
		center.z = minf(center.z, front_limit - radii.z)
	elif style == 3:
		# Use the full muzzle front, not the narrower section at the tooth axis.
		# Seat the entire root ring inside the lower lip, not on its tapered tip.
		var tusk_z: float = upper_center.z + upper_radii.z - origin.z + 0.045
		var back: float = center.z - radii.z
		var seat_fraction: float = 0.64
		radii.z = maxf(radii.z, (tusk_z - back) / (1.0 + seat_fraction))
		center.z = back + radii.z
		tooth_x = minf(tooth_x, radii.x * 0.42)
	oval(jaw_joint, center, radii, tint)
	oval(jaw_joint, center + Vector3(0, 0.05, 0), Vector3(radii.x * 0.80, 0.025, radii.z * 0.76), Color("392536"))
	for side in [-1.0, 1.0]:
		var sign_x: float = float(side)
		if style == 2:
			var z: float = upper_center.z + upper_radii.z * 0.72
			var section: float = maxf(0.0, 1.0 - pow(tooth_x / upper_radii.x, 2.0) - 0.72 * 0.72)
			var y: float = upper_center.y - upper_radii.y * sqrt(section) + 0.018
			var root := Vector3(sign_x * tooth_x, y, z)
			part(head_joint, MeshFactory.sweep(Vector3.ZERO, Vector3(0, -0.035, 0), Vector3(0, -0.085, 0), Vector3(0, -0.125, 0), Vector4(0.022, 0.020, 0.011, 0.001)), root, Vector3.ONE, Color("fff4dc"))
		elif style == 3:
			var z: float = upper_center.z + upper_radii.z - origin.z + 0.045
			var root_radius: float = minf(0.023, radii.x * 0.19)
			# Evaluate the worst corner of the root footprint for a buried base.
			var x_edge: float = tooth_x + root_radius
			var z_edge: float = absf(z - center.z) + root_radius
			var section: float = maxf(0.0, 1.0 - pow(x_edge / radii.x, 2.0) - pow(z_edge / radii.z, 2.0))
			var y: float = center.y + radii.y * sqrt(section) - 0.018
			var root := Vector3(sign_x * tooth_x, y, z)
			# Mostly upright; the slight forward lean also gives clearance as the jaw opens.
			part(jaw_joint, MeshFactory.sweep(Vector3.ZERO, Vector3(0, 0.045, 0.008), Vector3(0, 0.105, 0.022), Vector3(0, 0.155, 0.035), Vector4(root_radius, root_radius * 0.88, root_radius * 0.48, 0.001)), root, Vector3.ONE, Color("fff4dc"))


func _build_pupil(eye: Node3D, pos: Vector3, radii: Vector3) -> void:
	var style := int(surface_settings.get("pupil", 0))
	match style:
		1: radii.y = radii.x
		2: radii.x *= 0.38
		3: radii = Vector3(radii.y, radii.x * 0.45, radii.z)
	var pupil := oval(eye, pos, radii, Color("18202c") if style != 4 else Color("baffff"))
	if style == 4:
		var mat := pupil.material_override as StandardMaterial3D
		mat.emission_enabled = true
		mat.emission = Color("78eaff")

func _build_brow(eye: Node3D, tint: Color, side: float) -> void:
	var parent := eye.get_parent() as Node3D
	var brow := pivot(parent, eye.position + Vector3(0, 0.145 * eye_scale * _setting("eye_height"), 0.035))
	brows.append(brow)
	oval(brow, Vector3.ZERO, Vector3(0.095, 0.026, 0.038) * eye_scale * _setting("brow_size"), tint.darkened(0.25))

# Keep the IK endpoint unchanged while shaping a raised heel and metatarsus.
# Both segments share the knee pivot, so the existing two-bone solver remains valid.
func _lower_leg(parent: Node3D, end: Vector3, upper: float, lower: float, depth: float, color: Color) -> void:
	var structure := int(surface_settings.get("leg_structure", 0))
	if structure == 0:
		_organic_limb(parent, end, upper, lower, depth, color)
		return
	var hock := end * (0.55 if structure == 1 else 0.46)
	hock.z -= end.length() * (0.30 if structure == 1 else 0.22)
	var radius := lower * (0.83 if structure == 1 else 0.72)
	_organic_limb(parent, hock, upper, radius, depth, color)
	_organic_limb(parent, end - hock, radius, lower * 0.78, depth, color, hock)

func _build_foot(parent: Node3D, pos: Vector3, bulk: float, style: int, secondary: Color, accent: Color) -> void:
	foot_offsets[parent] = pos
	foot_rest[parent] = body_root.transform * (parent.get_parent().transform * (parent.transform * pos))
	bulk *= _setting("toe_size")
	var structure := int(surface_settings.get("leg_structure", 0))
	if structure == 2:
		# Rounded paired hoof halves, seated at the original contact point.
		for side in [-1.0, 1.0]:
			oval(parent, pos + Vector3(side * 0.065 * bulk, 0, 0.025), Vector3(0.075 * bulk, 0.14, 0.145), accent)
		return
	if structure == 1:
		bulk *= 0.86
	if style == 3:
		part(parent, BoxMesh.new(), pos, Vector3(0.27 * bulk, 0.22, 0.30), accent)
		return
	oval(parent, pos, Vector3(0.17 * bulk, 0.14, 0.17 if style == 1 else 0.23), secondary, "paw")
	if style in [2, 4, 5]:
		for toe in [-1, 0, 1]:
			var origin := pos + Vector3(toe * 0.09 * bulk, -0.025, 0.16)
			if style == 4:
				var claw := MeshFactory.sweep(Vector3.ZERO, Vector3(0, 0.02, 0.08), Vector3(0, -0.01, 0.15), Vector3(0, -0.07, 0.19), Vector4(0.045, 0.038, 0.022, 0.003))
				part(parent, claw, origin, Vector3.ONE, accent)
			else:
				oval(parent, origin, Vector3(0.07 if style == 5 else 0.035, 0.035, 0.12 if style == 5 else 0.085), secondary if style == 5 else accent)

# Baked vertex pigmentation avoids raised decals and follows articulated meshes.
func _add_extra_markings(p: Dictionary) -> void:
	if organic_mode:
		return
	var style := int(p.markings)
	if style in [0, 2]:
		return
	var facial := style in [1, 5]
	var root: Node3D = head_joint if facial else body_root
	if facial and archetype in [2, 3]:
		root = body_root
	var targets: Array[Node3D] = [root]
	if not facial and archetype == 6:
		targets.assign(segments)
	for target in targets:
		var chosen: MeshInstance3D = null
		var largest := 0.0
		for child in target.get_children():
			if child is MeshInstance3D:
				var mat := child.material_override as StandardMaterial3D
				if mat == null or mat.albedo_color != body_color:
					continue
				var size: Vector3 = child.mesh.get_aabb().size * child.scale.abs()
				var volume := size.x * size.y * size.z
				if volume > largest:
					largest = volume
					chosen = child
		if chosen != null:
			_pigment_mesh(chosen, style, p.accent)

func _pigment_mesh(item: MeshInstance3D, style: int, tint: Color) -> void:
	var source := item.mesh
	var bounds := source.get_aabb()
	var half := bounds.size * 0.5
	var result := ArrayMesh.new()
	for surface in range(source.get_surface_count()):
		var arrays := source.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var colors := PackedColorArray()
		for vertex in vertices:
			var q := (vertex - bounds.get_center()) / Vector3(maxf(half.x, 0.001), maxf(half.y, 0.001), maxf(half.z, 0.001))
			q = item.basis.orthonormalized() * q
			var mask := 0.0
			match style:
				1: mask = (1.0 - smoothstep(0.12, 0.30, Vector2(absf(q.x) - 0.65, q.y + 0.12).length())) * smoothstep(0.25, 0.65, q.z)
				3: mask = (1.0 - smoothstep(0.12, 0.30, Vector2(q.y - 0.05, sin(q.z * 8.0) * 0.45).length())) * smoothstep(0.45, 0.8, absf(q.x))
				4: mask = smoothstep(0.25, 0.7, q.y) * smoothstep(0.35, 0.8, cos(q.z * 10.0))
				5: mask = (1.0 - smoothstep(0.10, 0.28, absf(q.x))) * smoothstep(0.05, 0.35, q.y) * smoothstep(0.15, 0.55, q.z)
				6: mask = smoothstep(0.45, 0.8, absf(q.x)) * smoothstep(0.1, 0.8, cos(q.z * 13.0) * cos(q.y * 12.0))
			colors.append(body_color.lerp(tint, mask))
		arrays[Mesh.ARRAY_COLOR] = colors
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	item.mesh = result
	var mat := item.material_override as StandardMaterial3D
	mat.albedo_color = Color.WHITE
	mat.vertex_color_use_as_albedo = true

# Tileable PBR maps imported as actual PNG assets. Shared across creature parts.
func _apply_surface(mat: StandardMaterial3D, style: int) -> void:
	if not surface_textures.has(style):
		var maps: Dictionary = {}
		for channel in ["albedo", "normal", "roughness", "ao", "metallic"]:
			var path := "res://textures/creature/%d_%s.png" % [style, channel]
			maps[channel] = load(path) as Texture2D
		surface_textures[style] = maps
	var maps: Dictionary = surface_textures[style]
	mat.albedo_texture = maps["albedo"]
	mat.normal_enabled = true
	mat.normal_texture = maps["normal"]
	mat.normal_scale = float({4: 0.35, 5: 0.45, 6: 0.45, 7: 0.4, 8: 0.8, 9: 0.55, 10: 0.75, 11: 0.35}.get(style, 0.5))
	mat.roughness = 1.0
	mat.roughness_texture = maps["roughness"]
	mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	mat.ao_enabled = true
	mat.ao_texture = maps["ao"]
	mat.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	mat.metallic = 1.0 if style == 11 else 0.0
	mat.metallic_texture = maps["metallic"]
	mat.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3.ONE * 1.5 * float(surface_settings.get("texture_scale", 1.0))

## Sample without automatic recovery or transition blending; used by isolated export rig.
func export_duration(clip: String) -> float:
	if clip == "Idle":
		return TAU
	if clip == "Walk":
		return TAU / 4.5 * 2.0
	return float(CLIP_LENGTHS.get(clip, 2.0))

func sample_export_pose(clip: String, seconds: float) -> void:
	motion = clip
	previous_motion = clip
	restart_requested = false
	returning_to_base = false
	transition = 1.0
	pose_start.clear()
	clock = seconds
	blink_clock = seconds
	# Prevent the live preview's automatic recovery at the final sample.
	export_sampling = true
	_process(0.0)
	export_sampling = false


func _build_special(p: Dictionary) -> void:
	var primary: Color = p.primary
	var secondary: Color = p.secondary
	var accent: Color = p.accent
	var length: float = p.length
	var bulk: float = p.bulk
	var leg: float = p.legs
	body_color = primary
	surface_style = int(p.surface)
	ground_height = 0.85 if archetype == 7 else 0.60 * leg
	body_root = pivot(self, Vector3(0, ground_height, 0))
	tail_joint = pivot(body_root, Vector3(0, 0, -0.48 * length), "tail_surface")
	if archetype == 7:
		oval(body_root, Vector3.ZERO, Vector3(0.29 * bulk, 0.43 * bulk, 0.67 * length), primary, "torso")
		oval(body_root, Vector3(0, -0.24, 0.06), Vector3(0.23 * bulk, 0.22, 0.48 * length), secondary, "belly")
		var tl := 0.32 + 0.12 * int(p.tail)
		_organic_limb(tail_joint, Vector3(0, 0, -tl), 0.18, 0.09, 0.8, primary)
		for side in [-1.0, 1.0]:
			var fin := oval(tail_joint, Vector3(0, side * 0.17, -tl), Vector3(0.055, 0.26, 0.20), accent)
			fin.rotation.x = side * 0.55
			var wing := pivot(body_root, _anchor(Vector3.ZERO, Vector3(0.29 * bulk, 0.43 * bulk, 0.67 * length), Vector3(side * 0.23 * bulk, -0.08, 0.08), 0.08), "wing_surface")
			wings.append(wing)
			if organic_mode:
				oval(wing, Vector3(side*0.035,0,-0.025), Vector3(0.12,0.085,0.12), primary, "wing")
			oval(wing, Vector3(side * 0.20, 0, -0.12), Vector3(0.28 * float(p.wing_span), 0.055, 0.19 * float(p.wing_chord)), accent)
		oval(body_root, _anchor(Vector3.ZERO, Vector3(0.29 * bulk, 0.43 * bulk, 0.67 * length), Vector3(0, 0.36, -0.10), 0.06), Vector3(0.055, 0.24, 0.22), accent)
	elif archetype == 8:
		oval(body_root, Vector3(0, 0, -0.42 * length), Vector3(0.35 * bulk, 0.31, 0.49 * length), primary, "torso")
		oval(body_root, Vector3(0, 0, 0.12), Vector3(0.25 * bulk, 0.25, 0.32), secondary, "torso")
		for i in 3:
			oval(body_root, Vector3(0, 0.22, (-0.18 - i * 0.19) * length), Vector3(0.29 * bulk, 0.13, 0.11), accent)
		for side in [-1.0, 1.0]:
			for i in 3:
				var hip := pivot(body_root, Vector3(side * 0.20 * bulk, -0.06, (0.24 - i * 0.24) * length), "limb_surface")
				joints.append(hip)
				_organic_limb(hip, Vector3(side * 0.34, -0.05, 0), 0.09, 0.07, 1.0, primary)
				var knee := pivot(hip, Vector3(side * 0.34, -0.05, 0))
				knees.append(knee)
				_organic_limb(knee, Vector3(side * 0.16, -0.44 * leg, 0), 0.075, 0.025, 1.0, accent)
			var wing := pivot(body_root, _anchor(Vector3(0, 0, -0.42 * length), Vector3(0.35 * bulk, 0.31, 0.49 * length), Vector3(side * 0.16, 0.22, -0.16), 0.10), "wing_surface")
			wings.append(wing)
			if organic_mode:
				oval(wing, Vector3(side*0.035,0,-0.025), Vector3(0.11,0.07,0.12), primary, "wing")
			oval(wing, Vector3(side * 0.27, 0, -0.22), Vector3(0.35 * float(p.wing_span), 0.045, 0.32 * float(p.wing_chord)), secondary)
	else:
		oval(body_root, Vector3.ZERO, Vector3(0.35 * bulk, 0.48 * length, 0.32 * bulk), primary, "torso")
		for side in [-1.0, 1.0]:
			var arm := pivot(body_root, _anchor(Vector3.ZERO, Vector3(0.35 * bulk, 0.48 * length, 0.32 * bulk), Vector3(side * 0.25, 0.14, 0), 0.08), "limb_surface")
			arms.append(arm)
			oval(arm, Vector3(side * 0.20, -0.10, 0), Vector3(0.29, 0.09, 0.16), secondary, "limb")
			for z in [-0.18, 0.18]:
				var hip := pivot(body_root, Vector3(side * 0.16, -0.25, z), "limb_surface")
				joints.append(hip)
				_organic_limb(hip, Vector3(side * 0.16, -0.32 * leg, 0.16), 0.15, 0.045, 1.2, accent)
	head_joint = pivot(body_root, Vector3(0, 0.40 if archetype == 9 else 0.06, 0.39 * length if archetype != 9 else 0.10), "head_surface")
	head_joint.scale = Vector3.ONE * float(p.head_size)
	oval(head_joint, Vector3.ZERO, Vector3(0.30, 0.28, 0.30) * _head_shape(int(p.head)), primary, "head")
	oval(head_joint, Vector3(0, -0.09, 0.23), Vector3(0.16, 0.10, 0.12 + 0.025 * int(p.snout)), secondary, "muzzle" if int(p.mouth) < 2 and archetype != 4 else "")
	_build_jaw(Vector3(0, -0.14, 0.18), 0.13, 0.14, secondary, int(p.mouth), Vector3(0, -0.09, 0.23), Vector3(0.16, 0.10, 0.12 + 0.025 * int(p.snout)))
	for side in [-1.0, 1.0]:
		var eye := pivot(head_joint, _anchor(Vector3.ZERO, Vector3(0.30, 0.28, 0.30) * _head_shape(int(p.head)), Vector3(side * 0.19, 0.09, 0.23), 0.035))
		eyes_nodes.append(eye)
		eye.rotation.y = side * 0.4
		oval(eye, Vector3.ZERO, Vector3(0.10, 0.11 - 0.012 * int(p.eyes), 0.07), Color.WHITE)
		oval(eye, Vector3(0, 0, 0.06), Vector3(0.065, 0.075, 0.025), p.eye_color)
		_build_pupil(eye, Vector3(0, 0, 0.08), Vector3(0.03, 0.045, 0.012))
		_build_brow(eye, primary, side)
		_build_horn(head_joint, int(p.horns), side, Vector3(side * 0.15, 0.26, 0), accent, Vector3.ZERO, Vector3(0.30, 0.28, 0.30) * _head_shape(int(p.head)))
		if archetype == 8:
			part(head_joint, MeshFactory.sweep(Vector3.ZERO, Vector3(side * 0.06, 0.15, 0), Vector3(side * 0.14, 0.27, 0.05), Vector3(side * 0.20, 0.34, 0.10), Vector4(0.035, 0.025, 0.018, 0.008)), Vector3(side * 0.13, 0.20, 0.04), Vector3.ONE, accent)
	if archetype == 9:
		for i in 7:
			var petal := pivot(head_joint, Vector3.ZERO)
			petal.rotation.z = TAU * float(i) / 7.0
			oval(petal, Vector3(0, 0.34, -0.06), Vector3(0.15, 0.25, 0.08), accent)
	_add_extra_markings(p)
	_add_element(p)

func _animate_special() -> void:
	var moving := motion in ["Walk", "Run", "Swim"]
	var phase := clock * (8.0 if motion == "Run" else 4.5)
	body_root.position.y = ground_height + sin(clock * 2.0) * 0.025
	if archetype == 7:
		body_root.rotation.y = sin(phase) * (0.12 if moving else 0.025)
		tail_joint.rotation.y = sin(phase - 0.7) * (0.55 if moving else 0.12)
	else:
		for i in joints.size():
			var stride := sin(phase + PI * float(i % 2))
			joints[i].rotation.x = stride * 0.35 if moving else 0.0
			if i < knees.size():
				knees[i].rotation.x = maxf(0.0, -stride) * 0.35 if moving else 0.0
		for i in arms.size():
			arms[i].rotation.z = sin(phase + PI * i) * (0.35 if moving else 0.08)
	for i in wings.size():
		var side := -1.0 if i == 0 else 1.0
		wings[i].rotation.z = side * sin(clock * (12.0 if motion == "Fly" else 4.5)) * (0.55 if moving or motion == "Fly" else 0.08)
	if motion == "Fly":
		body_root.position.y += 0.55 * sin(PI * clampf(clock / 2.8, 0.0, 1.0))
	elif motion == "Jump":
		body_root.position.y += 0.45 * absf(sin(clock * 3.0))
	if motion == "Bite":
		head_joint.rotation.x = sin(clock * 5.0) * 0.23

# Bake procedural pigment into vertex colors, preserving skin weights and indices.
func _paint_skin(node: Node) -> void:
	if node is MeshInstance3D and node.skin != null:
		_paint_mesh(node)
	for child in node.get_children():
		_paint_skin(child)

func _paint_mesh(item: MeshInstance3D) -> void:
	var pattern := int(surface_settings.get("paint_pattern", 0))
	if pattern == 0 or item.mesh == null:
		return
	var source := item.mesh
	var result := ArrayMesh.new()
	var bounds := source.get_aabb()
	var scale_factor := _setting("paint_scale") * 9.0
	var angle := (_setting("paint_rotation") - 1.0) * PI
	var tint: Color = surface_settings.get("accent", Color.WHITE)
	for index in source.get_surface_count():
		var arrays := source.surface_get_arrays(index)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var original: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] != null else PackedColorArray()
		var material: Material = item.material_override if item.material_override != null else source.surface_get_material(index)
		if not material is StandardMaterial3D:
			return
		var mat := material.duplicate() as StandardMaterial3D
		var colors := PackedColorArray()
		for i in vertices.size():
			var q := (vertices[i] - bounds.get_center()).rotated(Vector3.UP, angle) * scale_factor
			var mask := 0.0
			match pattern:
				1: mask = smoothstep(0.25, 0.8, sin(q.z + sin(q.x * 0.7)))
				2: mask = 1.0 - smoothstep(0.65, 1.15, Vector3(sin(q.x), sin(q.y), sin(q.z)).length())
				3: mask = smoothstep(-0.1, 0.7, sin(q.x + q.y) * cos(q.z - q.y) + 0.3 * sin(q.z * 2.1))
				4: mask = smoothstep(-0.15, 0.8, (vertices[i].y - bounds.position.y) / maxf(bounds.size.y, 0.001))
				5: mask = smoothstep(0.82, 0.98, cos(q.x + sin(q.z)))
			var base := original[i] if original.size() == vertices.size() and mat.vertex_color_use_as_albedo else mat.albedo_color
			colors.append(base.lerp(tint, clampf(mask * _setting("paint_strength"), 0.0, 1.0)))
		arrays[Mesh.ARRAY_COLOR] = colors
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, source.surface_get_format(index) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
		mat.albedo_color = Color.WHITE
		mat.vertex_color_use_as_albedo = true
		result.surface_set_material(index, mat)
	item.material_override = result.surface_get_material(0) if result.get_surface_count() == 1 else null
	item.mesh = result


func _build_custom_attachments(p: Dictionary) -> void:
	var entries: Array = p.get("attachments", [])
	if entries.is_empty():
		return
	var torso: MeshInstance3D
	var best := 0.0
	for child in body_root.find_children("*", "MeshInstance3D", true, false):
		var item := child as MeshInstance3D
		if item.get_meta("attachment_role", "") != "torso" or item.mesh == null:
			continue
		var volume := item.get_aabb().size * item.scale.abs()
		var score := volume.x * volume.y * volume.z
		if score > best:
			best = score
			torso = item
	if torso == null:
		return
	var bounds := torso.get_aabb()
	var faces := torso.mesh.get_faces()
	for entry in entries:
		var angles: Array = [float(entry.angle)]
		if entry.mirror and absf(sin(deg_to_rad(entry.angle))) > 0.01:
			angles.append(-float(entry.angle))
		for angle: float in angles:
			var radial := Vector3(sin(deg_to_rad(angle)), cos(deg_to_rad(angle)), 0)
			var center := bounds.get_center() + Vector3(0, 0, bounds.size.z * 0.5 * float(entry.along))
			var start := center + radial * bounds.size.length() * 2.0
			var closest := INF
			var hit := center
			var hit_normal := radial
			for i in range(0, faces.size(), 3):
				var point: Variant = Geometry3D.ray_intersects_triangle(start, -radial, faces[i], faces[i+1], faces[i+2])
				if point is Vector3 and start.distance_squared_to(point) < closest:
					closest = start.distance_squared_to(point)
					hit = point
					hit_normal = (faces[i+1] - faces[i]).cross(faces[i+2] - faces[i]).normalized()
					if hit_normal.dot(radial) < 0.0:
						hit_normal = -hit_normal
			if closest == INF:
				continue
			var parent := torso.get_parent() as Node3D
			var normal := (torso.basis.inverse().transposed() * hit_normal).normalized()
			var mount := Node3D.new()
			parent.add_child(mount)
			mount.position = torso.transform * hit - normal * (0.065 if organic_mode else 0.025)
			mount.name = "CustomAttachment"
			mount.quaternion = Quaternion(Vector3.UP, normal) * Quaternion(Vector3.RIGHT, deg_to_rad(float(entry.tilt)))
			var size := float(entry.size)
			var mesh: Mesh
			var dims := Vector3(0.13, 0.36, 0.13) * size
			match int(entry.kind):
				3, 4, 5:
					mesh = SphereMesh.new()
					dims = Vector3(0.23, 0.30, 0.055) * size
				_:
					var cone := CylinderMesh.new()
					cone.top_radius = 0.0 if int(entry.kind) != 2 else 0.12
					cone.bottom_radius = 0.5
					cone.height = 1.0
					cone.radial_segments = 5 if int(entry.kind) == 2 else 12
					mesh = cone
					if int(entry.kind) == 6:
						dims *= Vector3(0.4, 1.3, 0.4)
			var ornament := MeshInstance3D.new()
			ornament.mesh = mesh
			ornament.scale = dims
			ornament.position.y = dims.y * 0.35
			var material := StandardMaterial3D.new()
			material.albedo_color = p.accent
			ornament.material_override = material
			mount.add_child(ornament)
