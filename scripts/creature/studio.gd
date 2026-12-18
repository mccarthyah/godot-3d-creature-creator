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
var distance := 7.2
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
var history: Array[Dictionary] = []
var future: Array[Dictionary] = []
var last_snapshot: Dictionary = {}
var restoring := false
var attachment_picker: OptionButton
var attachment_fields: Dictionary = {}
var attachment_sync := false
var studio_env: Environment
var studio_panel: PanelContainer
var preview_button: Button
var is_portrait := false
var layer_root: CanvasLayer
var tools_grid: GridContainer
var nav_grid: GridContainer
var lock_grid: GridContainer
var heading: Label
var tools_button: Button
var tools_open := false
var page_picker: OptionButton
var category_pages := {"Body": ["Body", "Attachments"], "Face": ["Face"], "Motion": ["Motion"], "Style": ["Appearance", "Effects"], "Presets": ["Generate", "Library", "Export"]}
var category_buttons: Dictionary = {}
var active_category := "Body"
var swatch_grids: Array[GridContainer] = []

# Match the Character Studio's logical-point scaling.
func _sync_web_ui_scale() -> void:
	var factor := 1.0
	if OS.has_feature("web"):
		factor = float(JavaScriptBridge.eval("window.devicePixelRatio || 1"))
	elif OS.has_feature("ios"):
		factor = DisplayServer.screen_get_scale()
	if factor > 1.0:
		var window := get_tree().root
		window.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
		window.content_scale_size = Vector2i.ZERO
		window.content_scale_factor = factor


func _ready() -> void:
	var env := Environment.new()
	studio_env = env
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
	_sync_web_ui_scale()
	_build_ui()
	get_viewport().size_changed.connect(_on_viewport_size_changed)
	_on_viewport_size_changed()
	creature.returned_to_base.connect(_select_motion_label)
	_refresh()

func _update_camera() -> void:
	var target := Vector3(0, 0.85, 0)
	camera.position = target + Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * distance
	camera.look_at(target)
	if studio_panel != null and not studio_panel.visible:
		camera.h_offset = 0.0
		camera.v_offset = 0.0
	elif is_portrait:
		var half_h := distance * tan(deg_to_rad(camera.fov * 0.5))
		var vp_size: Vector2 = get_viewport().get_visible_rect().size
		var panel_fraction: float = (studio_panel.size.y / vp_size.y) if studio_panel != null and vp_size.y > 0 else 0.48
		camera.h_offset = 0.0
		# Negative v_offset lowers the camera relative to target, shifting the creature up into the top open viewport
		camera.v_offset = -panel_fraction * half_h
	else:
		var half_h := distance * tan(deg_to_rad(camera.fov * 0.5))
		var vp_size: Vector2 = get_viewport().get_visible_rect().size
		var half_w: float = half_h * (vp_size.x / vp_size.y) if vp_size.y > 0 else half_h
		var panel_fraction: float = (studio_panel.size.x / vp_size.x) if studio_panel != null and vp_size.x > 0 else 0.32
		camera.h_offset = -panel_fraction * half_w
		camera.v_offset = 0.0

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
	await get_tree().process_frame
	if ticket == rebuild_ticket:
		_refresh()

func _refresh() -> void:
	rebuild_ticket += 1
	if not restoring and not last_snapshot.is_empty() and last_snapshot != design.values:
		history.append(last_snapshot.duplicate(true))
		if history.size() > 40:
			history.pop_front()
		future.clear()
	last_snapshot = design.values.duplicate(true)
	if attachment_picker != null:
		_sync_attachments()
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
	label.add_theme_font_size_override("font_size", 18)
	box.add_child(label)
	return label

func _style_control(c: Control, min_h: float = 54.0, font_sz: int = 18) -> void:
	c.custom_minimum_size.y = maxf(c.custom_minimum_size.y, min_h)
	if font_sz > 0:
		c.add_theme_font_size_override("font_size", font_sz)

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer_root = layer
	add_child(layer)
	var panel := PanelContainer.new()
	studio_panel = panel
	layer.add_child(panel)
	
	# Polished modern theme for studio_panel
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color("141c2b")
	panel_style.border_color = Color("384c6c")
	panel_style.border_width_left = 1
	panel_style.border_width_top = 2
	panel_style.border_width_right = 1
	panel_style.border_width_bottom = 1
	panel_style.corner_radius_top_left = 16
	panel_style.corner_radius_top_right = 16
	panel_style.corner_radius_bottom_left = 12
	panel_style.corner_radius_bottom_right = 12
	panel_style.content_margin_left = 12
	panel_style.content_margin_right = 12
	panel_style.content_margin_top = 10
	panel_style.content_margin_bottom = 10
	panel.add_theme_stylebox_override("panel", panel_style)
	
	panel.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	panel.offset_left = 12
	panel.offset_top = 12
	panel.offset_bottom = -12
	panel.offset_right = 380
	var shell := VBoxContainer.new()
	shell.add_theme_constant_override("separation", 8)
	panel.add_child(shell)
	
	# Compact header bar: title on the left, quick actions on the right
	var header_bar := HBoxContainer.new()
	header_bar.alignment = BoxContainer.ALIGNMENT_BEGIN
	shell.add_child(header_bar)
	
	heading = Label.new()
	heading.text = "Creature Studio"
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_theme_font_size_override("font_size", 20)
	heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header_bar.add_child(heading)
	
	tools_button = Button.new()
	tools_button.text = "Tools"
	header_bar.add_child(tools_button)
	tools_grid = GridContainer.new()
	tools_grid.columns = 2
	shell.add_child(tools_grid)
	tools_grid.hide()
	tools_button.pressed.connect(func():
		tools_open = not tools_open
		tools_grid.visible = tools_open
		nav_grid.visible = not tools_open
		page_picker.visible = not tools_open and category_pages[active_category].size() > 1
		page_stack.visible = not tools_open
		tools_button.text = "Back" if tools_open else "Tools")
	for title in ["Undo", "Redo", "Layout", "Preview"]:
		var action := Button.new()
		action.text = title
		_style_control(action, 42.0, 15)
		action.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tools_grid.add_child(action)
		action.pressed.connect(func():
			if title == "Preview":
				studio_panel.hide()
				preview_button.show()
				_update_camera()
			elif title == "Layout":
				_toggle_portrait_layout()
			else:
				_restore_history(title == "Redo"))
	
	preview_button = Button.new()
	preview_button.text = "Return to studio"
	preview_button.position = Vector2(16, 16)
	_style_control(preview_button, 56.0, 20)
	layer.add_child(preview_button)
	preview_button.hide()
	preview_button.pressed.connect(func():
		studio_panel.show()
		preview_button.hide()
		_update_camera())
	
	nav_grid = GridContainer.new()
	nav_grid.columns = 3
	nav_grid.add_theme_constant_override("h_separation", 6)
	nav_grid.add_theme_constant_override("v_separation", 6)
	shell.add_child(nav_grid)
	page_picker = OptionButton.new()
	shell.add_child(page_picker)
	page_picker.item_selected.connect(func(i: int): _show_page(page_picker.get_item_text(i)))
	for category in category_pages:
		var tab := Button.new()
		tab.text = category
		tab.toggle_mode = true
		tab.button_group = page_buttons
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.clip_text = true
		var selected_style := StyleBoxFlat.new()
		selected_style.bg_color = Color("14757c")
		selected_style.set_corner_radius_all(6)
		tab.add_theme_stylebox_override("pressed", selected_style)
		nav_grid.add_child(tab)
		category_buttons[category] = tab
		tab.pressed.connect(_select_category.bind(category))

	page_stack = VBoxContainer.new()
	page_stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	shell.add_child(page_stack)
	for title in ["Body", "Face", "Motion", "Attachments", "Appearance", "Effects", "Generate", "Library", "Export"]:

		var scroll := ScrollContainer.new()
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		page_stack.add_child(scroll)
		var content := VBoxContainer.new()
		content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		content.add_theme_constant_override("separation", 12)
		scroll.add_child(content)
		pages[title] = content
		scroll.visible = title == "Body"
	_select_category("Body")
	var box: VBoxContainer
	for key in Definition.OPTIONS:
		box = _page_for(key)
		control_labels[key] = _label(box, "Body construction" if key == "construction" else "Leg structure" if key == "leg_structure" else key.capitalize())
		var option := OptionButton.new()
		for title in Definition.OPTIONS[key]:
			option.add_item(title)
		option.select(int(design.values[key]))
		_style_control(option, 54.0, 18)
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
		slider.custom_minimum_size.y = 52
		slider.min_value = 0.7
		slider.max_value = 1.35
		slider.step = 0.025
		slider.value = design.values[key]
		box.add_child(slider)
		controls[key] = slider
		_bind_slider_value(slider, control_labels[key])
		slider.value_changed.connect(func(value: float):
			design.values[key] = value
			_schedule_refresh())
	box = pages["Body"]
	var anatomy_toggle := Button.new()
	anatomy_toggle.text = "Organic shaping ▸"
	anatomy_toggle.toggle_mode = true
	_style_control(anatomy_toggle, 52.0, 18)
	box.add_child(anatomy_toggle)
	var anatomy_group := VBoxContainer.new()
	anatomy_group.add_theme_constant_override("separation", 8)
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
		slider.custom_minimum_size.y = 52
		slider.value = design.values[key]
		anatomy_group.add_child(slider)
		controls[key] = slider
		_bind_slider_value(slider, control_labels[key])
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
		_style_control(option, 54.0, 18)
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
		slider.custom_minimum_size.y = 52
		slider.min_value = 0.25
		slider.max_value = 2.0
		slider.step = 0.05
		slider.value = design.values[key]
		box.add_child(slider)
		controls[key] = slider
		_bind_slider_value(slider, control_labels[key])
		slider.drag_ended.connect(func(_changed: bool):
			design.values[key] = slider.value
			_refresh())
	box = pages["Effects"]
	_label(box, "Visibility")
	var effect_mode := OptionButton.new()
	for label in ["Always", "Combat only", "Off"]:
		effect_mode.add_item(label)
	_style_control(effect_mode, 54.0, 18)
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
		picker.custom_minimum_size.y = 52
		box.add_child(picker)
		controls[key] = picker
		var chips := GridContainer.new()
		chips.columns = 4
		chips.add_theme_constant_override("h_separation", 8)
		chips.add_theme_constant_override("v_separation", 8)
		box.add_child(chips)
		swatch_grids.append(chips)
		for shade in [Color("ad2149"), Color("da6b29"), Color("dbac45"), Color("237658"), Color("16888d"), Color("334d8f"), Color("6640a7"), Color("232339")]:
			var chip := Button.new()
			chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var style := StyleBoxFlat.new()
			style.bg_color = shade
			style.set_corner_radius_all(6)
			chip.add_theme_stylebox_override("normal", style)
			chip.add_theme_stylebox_override("hover", style)
			chip.add_theme_stylebox_override("pressed", style)
			chips.add_child(chip)
			chip.pressed.connect(func():
				picker.color = shade
				design.values[key] = shade
				_refresh())
		picker.color_changed.connect(func(value: Color):
			design.values[key] = value
			_refresh())
	box = pages["Motion"]
	_label(box, "Animation clip")
	animations = OptionButton.new()
	for clip in ["Idle", "Walk", "Run", "Jump", "Bite"]:
		animations.add_item(clip)
	_style_control(animations, 54.0, 18)
	box.add_child(animations)
	animations.item_selected.connect(func(index: int): creature.play_motion(animations.get_item_text(index)))
	_label(box, "Playback speed")
	var playback := HSlider.new()
	playback.min_value = 0.25
	playback.max_value = 2.0
	playback.step = 0.05
	playback.value = 1.0
	playback.custom_minimum_size.y = 48
	box.add_child(playback)
	playback.value_changed.connect(func(value: float): creature.playback_speed = value)
	var stop_btn := Button.new()
	stop_btn.text = "Return to Idle"
	_style_control(stop_btn, 48.0, 16)
	box.add_child(stop_btn)
	stop_btn.pressed.connect(func():
		creature.play_motion("Idle")
		_select_motion_label("Idle"))
	_label(box, "Studio camera tip: drag on upper screen to orbit, wheel or pinch to zoom")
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
	_style_control(region_picker, 54.0, 18)
	box.add_child(region_picker)
	var lock_toggle := Button.new()
	lock_toggle.text = "Feature locks ▸"
	lock_toggle.toggle_mode = true
	_style_control(lock_toggle, 54.0, 18)
	box.add_child(lock_toggle)
	lock_grid = GridContainer.new()
	lock_grid.columns = 2
	lock_grid.hide()
	box.add_child(lock_grid)
	lock_toggle.toggled.connect(func(enabled: bool):
		lock_grid.visible = enabled
		lock_toggle.text = "Feature locks ▾" if enabled else "Feature locks ▸")
	for key in design.values:
		var lock := CheckBox.new()
		lock.text = str(key).capitalize()
		_style_control(lock, 48.0, 16)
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
	_style_control(presets, 54.0, 18)
	box.add_child(presets)
	var apply := Button.new()
	apply.text = "Apply preset"
	_style_control(apply, 54.0, 18)
	box.add_child(apply)
	apply.pressed.connect(func():
		design.apply_preset(presets.selected)
		_sync_controls())
	box = pages["Library"]
	var status := Label.new()
	status.add_theme_font_size_override("font_size", 18)
	var save := Button.new()
	save.text = "Save creature"
	_style_control(save, 54.0, 18)
	box.add_child(save)
	save.pressed.connect(func(): status.text = "Save: " + error_string(design.save_design()))
	var load_button := Button.new()
	load_button.text = "Load creature"
	_style_control(load_button, 54.0, 18)
	box.add_child(load_button)
	load_button.pressed.connect(func():
		var result := design.load_design()
		status.text = "Load: " + error_string(result)
		if result == OK:
			_sync_controls())
	box.add_child(status)
	_build_library(box)
	_build_export(pages["Export"])
	_build_attachment_editor(pages["Attachments"])
	_build_studio_tools(pages["Library"])

var force_portrait := false
var manual_layout_override := false

func _toggle_portrait_layout() -> void:
	manual_layout_override = true
	force_portrait = not is_portrait
	_apply_layout(force_portrait)

func _on_viewport_size_changed() -> void:
	if studio_panel == null:
		return
	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	# On desktop / non-handheld windowed platforms, always use desktop side layout (no forced portrait)
	var is_desktop := OS.has_feature("windows") or OS.has_feature("linux") or OS.has_feature("macos")
	if is_desktop and not OS.has_feature("web"):
		_apply_layout(false)
		return
	if manual_layout_override:
		_apply_layout(force_portrait)
		return
	var portrait := vp_size.y > vp_size.x
	_apply_layout(portrait)

func _apply_layout(portrait: bool) -> void:
	if studio_panel == null:
		return
	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	is_portrait = portrait
	if portrait:
		# Bottom-sheet drawer layout: top area of screen displays creature viewport, bottom holds controls
		var sheet_height := roundf(vp_size.y * 0.48)
		studio_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		studio_panel.offset_left = 6
		studio_panel.offset_right = -6
		studio_panel.offset_bottom = -6
		studio_panel.offset_top = -sheet_height
	else:
		# Standard side-docked left column layout
		studio_panel.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
		studio_panel.offset_left = 12
		studio_panel.offset_top = 12
		studio_panel.offset_bottom = -12
		studio_panel.offset_right = minf(vp_size.x * 0.42, 420.0)
	var panel_width := vp_size.x - 12.0 if portrait else minf(vp_size.x * 0.48, 460.0) - 12.0
	heading.text = "Creature Studio" if panel_width >= 360 else "Studio"
	lock_grid.columns = 1 if panel_width < 500 else 2
	nav_grid.visible = not tools_open
	page_picker.visible = not tools_open and category_pages[active_category].size() > 1
	nav_grid.columns = 3
	for grid in swatch_grids:
		grid.columns = 4 if portrait else 5
	_size_menu(studio_panel, portrait)
	_update_camera()
	_update_camera.call_deferred()

func _bind_slider_value(slider: HSlider, label: Label) -> void:
	var title := label.text
	label.text = "%s   %.2f" % [title, slider.value]
	slider.value_changed.connect(func(value: float): label.text = "%s   %.2f" % [title, value])
	label.set_meta("slider_title", title)

func _size_menu(node: Node, portrait: bool) -> void:
	if node is Label:
		node.add_theme_font_size_override("font_size", 16 if portrait else 15)
		node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if node == heading:
			node.autowrap_mode = TextServer.AUTOWRAP_OFF
			node.clip_text = true
	elif node is BaseButton or node is LineEdit or node is SpinBox or node is HSlider:
		# Scaled 25% smaller vertically (from 56 down to 42) for comfortable, compact ergonomics
		node.custom_minimum_size.y = 42 if portrait else 40
		node.add_theme_font_size_override("font_size", 15 if portrait else 14)
		if node is OptionButton:
			node.fit_to_longest_item = false
			node.clip_text = true
			var popup: PopupMenu = node.get_popup()
			popup.add_theme_font_size_override("font_size", 16 if portrait else 15)
			popup.add_theme_constant_override("v_separation", 8 if portrait else 6)
		elif node is Button:
			node.clip_text = true
		if node is SpinBox:
			node.get_line_edit().add_theme_font_size_override("font_size", 15 if portrait else 14)
	if node is HSlider:
		var track := StyleBoxFlat.new()
		track.bg_color = Color("536681")
		track.content_margin_top = 4
		track.content_margin_bottom = 4
		node.add_theme_stylebox_override("slider", track)
	if node is ScrollContainer:
		node.scroll_deadzone = 12
		node.get_v_scroll_bar().custom_minimum_size.x = 8
	for child in node.get_children():
		_size_menu(child, portrait)

func _select_category(category: String) -> void:
	active_category = category
	for name in category_buttons:
		(category_buttons[name] as Button).set_pressed_no_signal(name == category)
	page_picker.clear()
	for title in category_pages[category]:
		page_picker.add_item(title)
	page_picker.visible = not tools_open and page_picker.item_count > 1
	page_picker.select(0)
	_show_page(page_picker.get_item_text(0))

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
			if control_labels.has(key) and control_labels[key].has_meta("slider_title"):
				control_labels[key].text = "%s   %.2f" % [control_labels[key].get_meta("slider_title"), control.value]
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
	_style_control(library_name, 46.0, 16)
	box.add_child(library_name)
	library_picker = OptionButton.new()
	_style_control(library_picker, 46.0, 16)
	box.add_child(library_picker)
	library_status = Label.new()
	library_status.add_theme_font_size_override("font_size", 15)
	library_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var save_new := Button.new()
	save_new.text = "Save new / duplicate"
	_style_control(save_new, 48.0, 16)
	box.add_child(save_new)
	save_new.pressed.connect(func():
		var result := design.save_named(library_name.text.strip_edges())
		library_status.text = error_string(result)
		if result == OK:
			_refresh_library())
	var load_named := Button.new()
	load_named.text = "Load selected creature"
	_style_control(load_named, 48.0, 16)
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
	_style_control(rename, 48.0, 16)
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
	_style_control(remove, 48.0, 16)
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
		_style_control(evolve, 48.0, 16)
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
	_style_control(picker, 46.0, 16)
	box.add_child(picker)
	return picker

func _build_export(box: VBoxContainer) -> void:
	_label(box, "GAME ASSET EXPORT")
	add_child(exporter)
	export_button = Button.new()
	export_button.text = "Export 2D sprites"
	_style_control(export_button, 56.0, 18)
	box.add_child(export_button)
	export_button.pressed.connect(_choose_export_path)
	animated_model = CheckBox.new()
	animated_model.text = "Include 3D animation clips"
	animated_model.button_pressed = true
	_style_control(animated_model, 42.0, 16)
	box.add_child(animated_model)
	var model_button := Button.new()
	model_button.text = "Export 3D model (GLB)"
	_style_control(model_button, 52.0, 17)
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


func _restore_history(redo: bool) -> void:
	var source: Array[Dictionary] = future if redo else history
	var target: Array[Dictionary] = history if redo else future
	if source.is_empty():
		return
	target.append(design.values.duplicate(true))
	design.values = source.pop_back()
	restoring = true
	_sync_controls()
	restoring = false

func _build_attachment_editor(box: VBoxContainer) -> void:
	_label(box, "Custom torso attachments")
	attachment_picker = OptionButton.new()
	_style_control(attachment_picker, 46.0, 16)
	box.add_child(attachment_picker)
	attachment_picker.item_selected.connect(func(_i: int): _sync_attachments())
	var row := VBoxContainer.new()
	box.add_child(row)
	for title in ["Add", "Duplicate", "Remove"]:
		var button := Button.new()
		button.text = title
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_style_control(button, 44.0, 16)
		row.add_child(button)
		button.pressed.connect(func():
			var entries: Array = design.values.attachments
			var index := attachment_picker.selected
			if title == "Remove" and index >= 0:
				entries.remove_at(index)
			elif title == "Add" and entries.size() < 12:
				entries.append(Definition.sanitize_attachments([{}])[0])
			elif title == "Duplicate" and index >= 0 and entries.size() < 12:
				entries.append(entries[index].duplicate(true))
			_sync_attachments()
			if title != "Remove" and not entries.is_empty():
				attachment_picker.select(entries.size() - 1)
				_sync_attachments()
			_refresh())
	var kind := OptionButton.new()
	for title in Definition.ATTACHMENT_TYPES:
		kind.add_item(title)
	_style_control(kind, 46.0, 16)
	box.add_child(kind)
	attachment_fields.kind = kind
	kind.item_selected.connect(func(i: int): _edit_attachment("kind", i))
	for key in ["angle", "along", "size", "tilt"]:
		_label(box, key.capitalize())
		var slider := HSlider.new()
		var limits: Array = {"angle": [-180,180,5], "along": [-0.8,0.8,0.05], "size": [0.3,2.0,0.05], "tilt": [-90,90,5]}[key]
		slider.min_value = limits[0]
		slider.max_value = limits[1]
		slider.step = limits[2]
		slider.custom_minimum_size.y = 44
		box.add_child(slider)
		attachment_fields[key] = slider
		slider.value_changed.connect(func(v: float): _edit_attachment(key, v))
	var mirror := CheckBox.new()
	mirror.text = "Mirror across body"
	_style_control(mirror, 40.0, 15)
	box.add_child(mirror)
	attachment_fields.mirror = mirror
	mirror.toggled.connect(func(v: bool): _edit_attachment("mirror", v))
	_sync_attachments()

func _sync_attachments() -> void:
	attachment_sync = true
	var entries: Array = design.values.attachments
	var index := attachment_picker.selected
	attachment_picker.clear()
	for i in entries.size():
		attachment_picker.add_item("%d · %s" % [i+1, Definition.ATTACHMENT_TYPES[int(entries[i].kind)]])
	if not entries.is_empty():
		index = clampi(index, 0, entries.size()-1)
		attachment_picker.select(index)
		for key in attachment_fields:
			var field: Control = attachment_fields[key]
			if field is OptionButton:
				field.select(int(entries[index][key]))
			elif field is HSlider:
				field.set_value_no_signal(float(entries[index][key]))
			elif field is CheckBox:
				field.set_pressed_no_signal(bool(entries[index][key]))
	for field in attachment_fields.values():
		field.visible = not entries.is_empty()
	attachment_sync = false

func _edit_attachment(key: String, value: Variant) -> void:
	if attachment_sync or attachment_picker.selected < 0:
		return
	design.values.attachments[attachment_picker.selected][key] = value
	_schedule_refresh()

func _build_studio_tools(box: VBoxContainer) -> void:
	_label(box, "Genetics · selected library creature is parent B")
	var mutation := HSlider.new()
	mutation.max_value = 0.2
	mutation.step = 0.01
	mutation.value = 0.05
	mutation.custom_minimum_size.y = 42
	box.add_child(mutation)
	var breed := Button.new()
	breed.text = "Crossbreed with selected"
	_style_control(breed, 48.0, 16)
	box.add_child(breed)
	breed.pressed.connect(func():
		if library_picker.selected < 0:
			return
		var other := Definition.new()
		var result := other.load_design(design.library_path(library_picker.get_item_text(library_picker.selected)))
		if result != OK:
			library_status.text = error_string(result)
			return
		if other.values.archetype != design.values.archetype:
			library_status.text = "Choose a parent of the same archetype."
			return
		design.crossbreed(other.values, int(seed_box.value), mutation.value, locked)
		_sync_controls()
		library_status.text = "Offspring preview. Save under a new name.")
	_label(box, "Studio background")
	var background := ColorPickerButton.new()
	background.color = studio_env.background_color
	background.custom_minimum_size.y = 44
	box.add_child(background)
	background.color_changed.connect(func(c: Color): studio_env.background_color = c)
	for title in ["Save recovery snapshot", "Restore recovery snapshot"]:
		var button := Button.new()
		button.text = title
		_style_control(button, 48.0, 16)
		box.add_child(button)
		button.pressed.connect(func():
			var result: Error
			if title.begins_with("Save"):
				result = design.save_design("user://recovery.json")
			else:
				result = design.load_design("user://recovery.json")
				if result == OK:
					_sync_controls()
			library_status.text = error_string(result))
