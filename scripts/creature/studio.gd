extends Node3D

const Definition = preload("res://scripts/creature/definition.gd")
const Quadruped = preload("res://scripts/creature/quadruped.gd")
var design := Definition.new()
var creature := Quadruped.new()
var camera := Camera3D.new()
var controls: Dictionary = {}
var control_labels: Dictionary = {}
var pages: Dictionary = {}
var page_buttons: ButtonGroup = ButtonGroup.new()
var page_stack: VBoxContainer
var yaw := 0.65
var pitch := 0.22
var distance := 5.8
var dragging := false
var seed_box: SpinBox
var animations: OptionButton
var last_kind := -1
var locked: Array[String] = []
var region_picker: OptionButton
var library_picker: OptionButton
var library_name: LineEdit
var library_status: Label
var exporter := preload("res://scripts/creature/asset_export.gd").new()
var export_status: Label
var export_button: Button
var export_pixels: OptionButton
var export_fps: OptionButton
var export_directions: OptionButton
var export_scope: OptionButton
var export_pitch: SpinBox
var animated_model: CheckBox

func _ready() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("202d42")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("e4eaff")
	env.ambient_light_energy = 0.65
	env.ssao_enabled = true
	env.ssao_radius = 0.45
	env.ssao_intensity = 1.6
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	for angles in [Vector3(-45, -35, 0), Vector3(-30, 145, 0)]:
		var light := DirectionalLight3D.new()
		light.rotation_degrees = angles
		light.light_energy = 1.1
		add_child(light)
	var stage := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 1.65
	disc.bottom_radius = 1.65
	disc.height = 0.12
	stage.mesh = disc
	stage.position.y = -0.065
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("52667f")
	stage.material_override = mat
	add_child(stage)
	add_child(creature)
	add_child(camera)
	camera.current = true
	camera.fov = 38
	_update_camera()
	_build_ui()
	creature.returned_to_base.connect(_select_motion_label)
	_refresh()

func _update_camera() -> void:
	var target := Vector3(0, 0.85, 0)
	camera.position = target + Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * distance
	camera.look_at(target)
	camera.h_offset = -0.65

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			dragging = event.pressed
		if event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			distance = maxf(3.2, distance - 0.35)
		if event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			distance = minf(10.0, distance + 0.35)
		_update_camera()
	if event is InputEventMouseMotion and dragging and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		yaw -= event.relative.x * 0.008
		pitch = clampf(pitch + event.relative.y * 0.008, -0.1, 1.2)
		_update_camera()

var rebuild_ticket := 0
func _schedule_refresh() -> void:
	rebuild_ticket += 1
	var ticket := rebuild_ticket
	await get_tree().create_timer(0.16).timeout
	if ticket == rebuild_ticket:
		_refresh()

func _refresh() -> void:
	rebuild_ticket += 1
	var old_base: String = creature.base_motion
	creature.rebuild(design.values)
	var kind := int(design.values.archetype)
	if kind != last_kind:
		last_kind = kind
		animations.clear()
		var clips: Array[String] = ["Idle", "Walk", "Run", "Jump", "Bite"]
		if kind in [4, 5, 8]:
			clips.append("Fly")
		elif kind == 7:
			clips = ["Idle", "Walk", "Swim", "Bite"]
		elif kind == 6:
			clips = ["Idle", "Walk", "Slither", "Bite"]
		if kind in [0, 1, 4, 5]:
			clips.append_array(["Trot", "Creep", "Sprint", "Pounce", "Land"])
		if kind in [4, 5, 8]:
			clips.append_array(["Glide", "Wing Display", "Takeoff", "Touchdown", "Fold Wings"])
		if kind in [0, 1, 5, 6, 7]:
			clips.append("Tail Whip")
		if kind in [0, 1, 4, 5, 8]:
			clips.append("Claw Swipe")
		clips.append_array(["Shake Off", "Celebrate", "Stagger", "Sleep", "Wake Up"])
		if kind in [0, 1, 4, 5]:
			clips.append_array(["Sit", "Eat", "Drink"])
		clips.append_array(["Headbutt", "Threaten", "Sniff", "Roar", "Look Around", "Dodge", "Attack", "Heavy Attack", "Cast", "Guard", "Damage", "Faint"])
		for clip in clips:
			animations.add_item(clip)
		animations.select(0)
		creature.motion = "Idle"
	if old_base == "Walk":
		creature.play_motion("Walk")
		_select_motion_label("Walk")
	else:
		_select_motion_label("Idle")
	for key in Definition.ANATOMY_CONTROLS:
		if controls.has(key):
			var enabled: bool = int(design.values.construction) != 0
			if key == "waist_fullness":
				enabled = enabled and kind == 0
			elif key == "neck_fullness":
				enabled = enabled and kind in [0,1,5]
			elif key == "tail_root":
				enabled = enabled and kind in [0,1,4,5,7]
			elif key == "paw_fullness":
				enabled = enabled and kind in [0,1,4,5]
			elif key in ["muscularity","joint_fullness"]:
				enabled = enabled and kind in [0,1,4,5,7,8,9]
			controls[key].visible = enabled
			control_labels[key].visible = enabled
	for key in Definition.PROPORTION_CONTROLS + Definition.FACE_CONTROLS:
		var applicable := true
		if key in ["stance_width", "upper_leg_ratio", "toe_size"]:
			applicable = kind in [0, 1, 4, 5]
		elif key == "chest_fullness":
			applicable = kind == 0 and int(design.values.construction) != 0
		elif key in ["muzzle_width", "muzzle_length"]:
			applicable = kind == 0
		elif key == "ear_size":
			applicable = kind in [0, 1, 2, 3]
		controls[key].visible = applicable
		control_labels[key].visible = applicable
	for key in ["leg_structure", "legs", "paws", "tail", "head", "snout", "markings", "wings", "ears", "mouth", "feature", "eyes", "body", "wing_span", "wing_chord"]:
		if controls.has(key):
			var visible_for_kind: bool = kind == 0 or (kind == 1 and key not in ["paws", "markings"])
			if key in ["ears", "mouth", "feature", "eyes", "body"]:
				visible_for_kind = kind < 4
			if kind >= 4:
				visible_for_kind = key in ["snout", "head", "eyes", "mouth"] or (kind != 6 and key in ["legs", "tail", "wings"])
			if key in ["paws", "leg_structure"]:
				visible_for_kind = kind in [0, 1, 4, 5]
			if key == "markings":
				visible_for_kind = kind in [0, 5]
			if key in ["wings", "wing_span", "wing_chord"]:
				visible_for_kind = kind in [4, 5]
			if kind >= 7:
				visible_for_kind = key in ["head", "snout", "eyes", "mouth"] or (kind == 7 and key == "tail") or (kind in [8, 9] and key == "legs") or (kind in [7, 8] and key in ["wing_span", "wing_chord"])
			controls[key].visible = visible_for_kind
			control_labels[key].visible = visible_for_kind

func _label(box: VBoxContainer, title: String) -> Label:
	var label := Label.new()
	label.text = title
	box.add_child(label)
	return label

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := PanelContainer.new()
	layer.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	panel.offset_left = 12
	panel.offset_top = 12
	panel.offset_bottom = -12
	panel.offset_right = 320
	var shell := VBoxContainer.new()
	shell.add_theme_constant_override("separation", 8)
	panel.add_child(shell)
	var heading := _label(shell, "CREATURE STUDIO")
	heading.add_theme_font_size_override("font_size", 22)
	var nav := GridContainer.new()
	nav.columns = 2
	shell.add_child(nav)
	page_stack = VBoxContainer.new()
	page_stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	shell.add_child(page_stack)
	for title in ["Body", "Face", "Attachments", "Appearance", "Effects", "Generate", "Library", "Export"]:
		var tab := Button.new()
		tab.text = title
		tab.toggle_mode = true
		tab.button_group = page_buttons
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nav.add_child(tab)
		var scroll := ScrollContainer.new()
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		page_stack.add_child(scroll)
		var content := VBoxContainer.new()
		content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		content.add_theme_constant_override("separation", 6)
		scroll.add_child(content)
		pages[title] = content
		scroll.visible = title == "Body"
		tab.set_pressed_no_signal(title == "Body")
		tab.pressed.connect(func(): _show_page(title))
	var box: VBoxContainer
	for key in Definition.OPTIONS:
		box = _page_for(key)
		control_labels[key] = _label(box, "Body construction" if key == "construction" else "Leg structure" if key == "leg_structure" else key.capitalize())
		var option := OptionButton.new()
		for title in Definition.OPTIONS[key]:
			option.add_item(title)
		option.select(int(design.values[key]))
		box.add_child(option)
		controls[key] = option
		option.item_selected.connect(func(index: int):
			if key == "element":
				design.apply_element(index)
				_sync_controls()
			else:
				design.values[key] = index
				_refresh())
	for key in ["length", "bulk", "head_size", "legs", "wing_span", "wing_chord", "eye_size"] + Definition.FACE_CONTROLS + Definition.PROPORTION_CONTROLS:
		box = _page_for(key)
		control_labels[key] = _label(box, key.capitalize())
		var slider := HSlider.new()
		slider.custom_minimum_size.y = 34
		slider.min_value = 0.7
		slider.max_value = 1.35
		slider.step = 0.025
		slider.value = design.values[key]
		box.add_child(slider)
		controls[key] = slider
		slider.value_changed.connect(func(value: float):
			design.values[key] = value
			_schedule_refresh())
	box = pages["Body"]
	var anatomy_toggle := Button.new()
	anatomy_toggle.text = "Organic shaping ▸"
	anatomy_toggle.toggle_mode = true
	box.add_child(anatomy_toggle)
	var anatomy_group := VBoxContainer.new()
	anatomy_group.hide()
	box.add_child(anatomy_group)
	anatomy_toggle.toggled.connect(func(open: bool):
		anatomy_group.visible = open
		anatomy_toggle.text = "Organic shaping ▾" if open else "Organic shaping ▸")
	for key in Definition.ANATOMY_CONTROLS:
		control_labels[key] = _label(anatomy_group, key.replace("_"," ").capitalize())
		var slider := HSlider.new()
		slider.min_value = 0.6
		slider.max_value = 1.5
		slider.step = 0.05
		slider.custom_minimum_size.y = 34
		slider.value = design.values[key]
		anatomy_group.add_child(slider)
		controls[key] = slider
		slider.value_changed.connect(func(value: float):
			design.values[key] = value
			_schedule_refresh())
	box = pages["Appearance"]
	_label(box, "Regional materials")
	for key in Definition.SURFACE_REGIONS:
		control_labels[key] = _label(box, key.capitalize())
		var option := OptionButton.new()
		option.add_item("Inherit")
		for title in Definition.OPTIONS.surface:
			option.add_item(title)
		box.add_child(option)
		controls[key] = option
		option.item_selected.connect(func(index: int):
			design.values[key] = index
			_refresh())
	_label(box, "Surface and effect tuning")
	for key in Definition.SURFACE_CONTROLS:
		box = pages["Effects"] if key.begins_with("effect_") else pages["Appearance"]
		control_labels[key] = _label(box, key.capitalize())
		var slider := HSlider.new()
		slider.min_value = 0.25
		slider.max_value = 2.0
		slider.step = 0.05
		slider.value = design.values[key]
		box.add_child(slider)
		controls[key] = slider
		slider.drag_ended.connect(func(_changed: bool):
			design.values[key] = slider.value
			_refresh())
	box = pages["Effects"]
	_label(box, "Visibility")
	var effect_mode := OptionButton.new()
	for label in ["Always", "Combat only", "Off"]:
		effect_mode.add_item(label)
	box.add_child(effect_mode)
	controls["effect_mode"] = effect_mode
	effect_mode.item_selected.connect(func(index: int):
		design.values.effect_mode = index
		_refresh())
	box = pages["Appearance"]
	for key in ["primary", "secondary", "accent", "eye_color"]:
		control_labels[key] = _label(box, key.capitalize())
		var picker := ColorPickerButton.new()
		picker.color = design.values[key]
		picker.custom_minimum_size.y = 30
		box.add_child(picker)
		controls[key] = picker
		picker.color_changed.connect(func(value: Color):
			design.values[key] = value
			_refresh())
	box = shell
	_label(box, "Animation preview")
	animations = OptionButton.new()
	for clip in ["Idle", "Walk", "Run", "Jump", "Bite"]:
		animations.add_item(clip)
	box.add_child(animations)
	animations.item_selected.connect(func(index: int): creature.play_motion(animations.get_item_text(index)))
	_label(box, "Animation speed")
	var playback := HSlider.new()
	playback.min_value = 0.25
	playback.max_value = 2.0
	playback.step = 0.05
	playback.value = 1.0
	box.add_child(playback)
	playback.value_changed.connect(func(value: float): creature.playback_speed = value)
	_label(box, "Drag to orbit • wheel to zoom")
	box = pages["Generate"]
	_label(box, "Random seed")

	seed_box = SpinBox.new()
	seed_box.max_value = 2147483647
	seed_box.value = 12345
	seed_box.custom_minimum_size = Vector2(0, 52)
	seed_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	seed_box.alignment = HORIZONTAL_ALIGNMENT_CENTER
	seed_box.get_line_edit().add_theme_font_size_override("font_size", 24)
	seed_box.value_changed.connect(func(v: float):
		design.randomize_region(int(v), region_picker.get_item_text(region_picker.selected), locked)
		_sync_controls())
	box.add_child(seed_box)

	var seed_grid := GridContainer.new()
	seed_grid.columns = 2
	seed_grid.add_theme_constant_override("h_separation", 8)
	seed_grid.add_theme_constant_override("v_separation", 8)
	box.add_child(seed_grid)
	for delta: int in [-100, 100, -1, 1]:
		var step_button := Button.new()
		step_button.text = "%+d" % delta
		step_button.custom_minimum_size = Vector2(0, 60)
		step_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		step_button.add_theme_font_size_override("font_size", 24)
		step_button.pressed.connect(func():
			seed_box.value = clampi(int(seed_box.value) + delta, 0, 2147483647))
		seed_grid.add_child(step_button)

	var btn_dice := Button.new()
	btn_dice.text = "Random seed"
	btn_dice.custom_minimum_size = Vector2(0, 56)
	btn_dice.add_theme_font_size_override("font_size", 20)
	btn_dice.pressed.connect(func(): seed_box.value = randi() % 1000000)
	box.add_child(btn_dice)

	var random_button := Button.new()
	random_button.text = "Generate from seed"
	random_button.custom_minimum_size = Vector2(0, 56)
	random_button.add_theme_font_size_override("font_size", 20)
	box.add_child(random_button)
	random_button.pressed.connect(func():
		design.randomize_region(int(seed_box.value), region_picker.get_item_text(region_picker.selected), locked)
		_sync_controls())
	region_picker = OptionButton.new()
	region_picker.add_item("All")
	for region in Definition.REGIONS:
		region_picker.add_item(region)
	box.add_child(region_picker)
	var lock_toggle := Button.new()
	lock_toggle.text = "Feature locks ▸"
	lock_toggle.toggle_mode = true
	box.add_child(lock_toggle)
	var lock_grid := GridContainer.new()
	lock_grid.columns = 2
	lock_grid.hide()
	box.add_child(lock_grid)
	lock_toggle.toggled.connect(func(enabled: bool):
		lock_grid.visible = enabled
		lock_toggle.text = "Feature locks ▾" if enabled else "Feature locks ▸")
	for key in design.values:
		var lock := CheckBox.new()
		lock.text = str(key).capitalize()
		lock_grid.add_child(lock)
		lock.toggled.connect(func(enabled: bool):
			if enabled:
				locked.append(str(key))
			else:
				locked.erase(str(key)))
	box.move_child(lock_toggle, box.get_child_count() - 1)
	box.move_child(lock_grid, box.get_child_count() - 1)
	_label(box, "Creature presets")
	var presets := OptionButton.new()
	for title in ["Ember fox", "Storm wolf", "Moon cat", "Stone bear", "Forest reptile", "Ember imp", "Aqua slime", "Moon spirit", "Storm bird", "Crystal dragon", "Forest serpent", "Reef swimmer", "Jade beetle", "Bloom guardian"]:
		presets.add_item(title)
	box.add_child(presets)
	var apply := Button.new()
	apply.text = "Apply preset"
	box.add_child(apply)
	apply.pressed.connect(func():
		design.apply_preset(presets.selected)
		_sync_controls())
	box = pages["Library"]
	var status := Label.new()
	var save := Button.new()
	save.text = "Save creature"
	box.add_child(save)
	save.pressed.connect(func(): status.text = "Save: " + error_string(design.save_design()))
	var load_button := Button.new()
	load_button.text = "Load creature"
	box.add_child(load_button)
	load_button.pressed.connect(func():
		var result := design.load_design()
		status.text = "Load: " + error_string(result)
		if result == OK:
			_sync_controls())
	box.add_child(status)
	_build_library(box)
	_build_export(pages["Export"])

func _show_page(title: String) -> void:
	for name in pages:
		var content: VBoxContainer = pages[name]
		content.get_parent().visible = name == title

func _page_for(key: String) -> VBoxContainer:
	if key in Definition.FACE_CONTROLS or key in ["pupil", "expression", "head", "head_size", "ears", "eyes", "eye_size", "snout", "mouth"]:
		return pages["Face"]
	if key in ["wings", "wing_span", "wing_chord", "tail", "horns", "feature"]:
		return pages["Attachments"]
	if key in ["element", "surface", "markings", "paint_pattern"]:
		return pages["Appearance"]
	return pages["Body"]

func _sync_controls() -> void:
	for key in controls:
		var control: Control = controls[key]
		if control is OptionButton:
			control.select(int(design.values[key]))
		elif control is HSlider:
			control.set_value_no_signal(float(design.values[key]))
		elif control is ColorPickerButton:
			control.color = design.values[key]
	_refresh()

func _select_motion_label(clip: String) -> void:
	for index in animations.item_count:
		if animations.get_item_text(index) == clip:
			animations.select(index)
			return


func _build_library(box: VBoxContainer) -> void:
	_label(box, "Named creature library")
	library_name = LineEdit.new()
	library_name.placeholder_text = "New creature name"
	box.add_child(library_name)
	library_picker = OptionButton.new()
	box.add_child(library_picker)
	library_status = Label.new()
	library_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var save_new := Button.new()
	save_new.text = "Save new / duplicate"
	box.add_child(save_new)
	save_new.pressed.connect(func():
		var result := design.save_named(library_name.text.strip_edges())
		library_status.text = error_string(result)
		if result == OK:
			_refresh_library())
	var load_named := Button.new()
	load_named.text = "Load selected creature"
	box.add_child(load_named)
	load_named.pressed.connect(func():
		if library_picker.selected < 0:
			return
		var title := library_picker.get_item_text(library_picker.selected)
		var result := design.load_design(design.library_path(title))
		library_status.text = error_string(result)
		if result == OK:
			library_name.text = title
			_sync_controls())
	var rename := Button.new()
	rename.text = "Rename selected"
	box.add_child(rename)
	rename.pressed.connect(func():
		if library_picker.selected < 0:
			return
		var result := design.rename_named(library_picker.get_item_text(library_picker.selected), library_name.text.strip_edges())
		library_status.text = error_string(result)
		if result == OK:
			_refresh_library())
	var remove := Button.new()
	remove.text = "Delete selected creature..."
	box.add_child(remove)
	remove.pressed.connect(func():
		if library_picker.selected < 0:
			return
		var title := library_picker.get_item_text(library_picker.selected)
		var confirm := ConfirmationDialog.new()
		confirm.dialog_text = "Delete saved creature '%s'?" % title
		add_child(confirm)
		confirm.confirmed.connect(func():
			library_status.text = error_string(design.delete_named(title))
			_refresh_library()
			confirm.queue_free())
		confirm.canceled.connect(confirm.queue_free)
		confirm.popup_centered())
	for stage in [1, 2]:
		var evolve := Button.new()
		evolve.text = "Preview evolution +%d" % stage
		box.add_child(evolve)
		evolve.pressed.connect(func():
			design.evolve_design(int(stage))
			_sync_controls()
			library_status.text = "Evolution preview: save under a new name to preserve the original.")
	box.add_child(library_status)
	_refresh_library()

func _refresh_library() -> void:
	library_picker.clear()
	for title in design.library_names():
		library_picker.add_item(title)
	if library_picker.item_count > 0:
		library_picker.select(0)

func _export_choice(box: VBoxContainer, title: String, items: Array[String], selected: int) -> OptionButton:
	_label(box, title)
	var picker := OptionButton.new()
	for item in items:
		picker.add_item(item)
	picker.select(selected)
	box.add_child(picker)
	return picker

func _build_export(box: VBoxContainer) -> void:
	_label(box, "GAME ASSET EXPORT")
	add_child(exporter)
	export_button = Button.new()
	export_button.text = "Export 2D sprites"
	export_button.custom_minimum_size.y = 56
	box.add_child(export_button)
	export_button.pressed.connect(_choose_export_path)
	animated_model = CheckBox.new()
	animated_model.text = "Include 3D animation clips"
	animated_model.button_pressed = true
	box.add_child(animated_model)
	var model_button := Button.new()
	model_button.text = "Export 3D model (GLB)"
	box.add_child(model_button)
	model_button.pressed.connect(_choose_model_path)
	export_status = _label(box, "")
	export_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	exporter.progress.connect(func(message: String): export_status.text = message)

func _choose_export_path() -> void:
	var dialog := preload("res://scripts/creature/sprite_dialog.gd").new()
	dialog.values = design.values.duplicate(true)
	for i in animations.item_count:
		dialog.available.append(animations.get_item_text(i))
	dialog.visibility_changed.connect(func():
		if not dialog.visible:
			dialog.queue_free())
	add_child(dialog)
	dialog.popup_centered()

func _choose_model_path() -> void:
	var dialog := FileDialog.new()
	dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.add_filter("*.glb", "3D model")
	dialog.current_file = "creature.glb"
	add_child(dialog)
	dialog.file_selected.connect(func(path: String):
		dialog.queue_free()
		var clips: Array[String] = []
		if animated_model.button_pressed:
			for i in animations.item_count:
				clips.append(animations.get_item_text(i))
		export_status.text = "Model: " + error_string(exporter.export_model(design.values.duplicate(), path, clips)))
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered_ratio(0.7)
