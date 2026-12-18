extends Window
## Choose a set, render once, then reveal the desktop ZIP or download it on Web.
const Baker = preload("res://scripts/creature/sprite_baker.gd")
const SIZES := [16, 24, 32, 48, 64, 96, 128, 192, 256, 384, 512]
const ACCENT := Color("70d6cd")
var values: Dictionary
var available: Array[String] = []
var sets: Dictionary = {}
var _set: OptionButton
var _size: OptionButton
var _custom: SpinBox
var _custom_label: Label
var _fps: OptionButton
var _angle: OptionButton
var _directions: OptionButton
var _folder: LineEdit
var _summary: Label
var _progress: ProgressBar
var _action: Button
var _back: Button
var _settings: GridContainer
var _job: Baker
var _path := ""


func _ready() -> void:
	title = "Export 2D sprites"
	exclusive = true
	transient = true
	unresizable = true
	var available_size := Vector2i(get_parent().get_viewport().get_visible_rect().size)
	size = Vector2i(mini(580, available_size.x - 16), mini(650, available_size.y - 16))
	close_requested.connect(_close)
	var background := ColorRect.new()
	background.color = Color("111d30")
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var body := VBoxContainer.new()
	background.add_child(body)
	body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 12)
	body.add_theme_constant_override("separation", 12)
	_label(body, "Directional sprites", 24, Color.WHITE)
	_label(body, "Transparent PNG sheets  /  Godot SpriteFrames  /  JSON", 15, ACCENT)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	_settings = GridContainer.new()
	_settings.columns = 1 if size.x < 500 else 2
	_settings.add_theme_constant_override("h_separation", 28)
	_settings.add_theme_constant_override("v_separation", 10)
	content.add_child(_settings)
	sets = {"All animations": available, "Walk only": ["Walk"], "Movement": [], "Fight": [], "Behaviour": []}
	for clip in available:
		if clip in ["Idle", "Walk", "Run", "Jump", "Fly", "Swim", "Slither", "Trot", "Creep", "Sprint", "Land", "Glide", "Takeoff", "Touchdown", "Fold Wings"]:
			sets["Movement"].append(clip)
		elif clip in ["Roar", "Look Around", "Threaten", "Sniff", "Sleep", "Wake Up", "Sit", "Eat", "Drink", "Shake Off", "Celebrate"]:
			sets["Behaviour"].append(clip)
		else:
			sets["Fight"].append(clip)
	_set = _choice("Animation set", sets.keys(), 0)
	var presets := []
	for pixels in SIZES:
		presets.append("%d × %d px" % [pixels, pixels])
	presets.append("Custom…")
	_size = _choice("Output resolution", presets, SIZES.find(96))
	_custom_label = _label(_settings, "Custom side length", 16, Color("d5dfef"))
	_custom = SpinBox.new()
	_custom.min_value = Baker.MIN_PIXELS
	_custom.max_value = Baker.MAX_PIXELS
	_custom.value = 96
	_custom.suffix = "px"
	_custom.custom_minimum_size.y = 56
	_custom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_custom.value_changed.connect(_describe.unbind(1))
	_settings.add_child(_custom)
	_fps = _choice("Frame rate", ["12 fps", "16 fps", "24 fps", "30 fps"], 2)
	_angle = _choice("Camera angle", ["Level  /  0°", "Raised  /  20°", "Overhead  /  35°"], 1)
	_directions = _choice("Directions", ["8 directions", "16 directions"], 0)
	if not OS.has_feature("web"):
		_label(_settings, "Output folder", 16, Color("d5dfef"))
		var folder_row := HBoxContainer.new()
		_settings.add_child(folder_row)
		_folder = LineEdit.new()
		_folder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_folder.text = ProjectSettings.globalize_path("user://")
		var config := ConfigFile.new()
		if config.load("user://export_settings.cfg") == OK:
			_folder.text = str(config.get_value("export", "folder", _folder.text))
		folder_row.add_child(_folder)
		var browse := Button.new()
		browse.text = "Browse"
		folder_row.add_child(browse)
		browse.pressed.connect(_browse_folder)
	_summary = _label(content, "", 15, Color("d5dfef"))
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_summary.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_progress = ProgressBar.new()
	_progress.custom_minimum_size.y = 8
	_progress.show_percentage = false
	body.add_child(_progress)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	body.add_child(row)
	_back = Button.new()
	_back.custom_minimum_size = Vector2(90, 48)
	_back.pressed.connect(_back_pressed)
	row.add_child(_back)
	_action = Button.new()
	_action.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_action.pressed.connect(_activate)
	for state in ["normal", "hover", "pressed"]:
		var style := StyleBoxFlat.new()
		style.set_corner_radius_all(6)
		style.bg_color = Color("16888d") if state == "hover" else Color("14757c")
		_action.add_theme_stylebox_override(state, style)
	_action.custom_minimum_size.y = 48
	row.add_child(_action)
	_reset()


func _label(parent: Control, text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", maxi(font_size, 18))
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


func _choice(caption: String, options: Array, initial: int) -> OptionButton:
	_label(_settings, caption, 16, Color("d5dfef"))
	var choice := OptionButton.new()
	choice.fit_to_longest_item = false
	choice.clip_text = true
	choice.add_theme_font_size_override("font_size", 20)
	choice.get_popup().add_theme_font_size_override("font_size", 20)
	choice.get_popup().add_theme_constant_override("v_separation", 16)
	choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	choice.custom_minimum_size.y = 56
	for option in options:
		choice.add_item(option)
	choice.select(initial)
	choice.item_selected.connect(_describe.unbind(1))
	_settings.add_child(choice)
	return choice


func _clips() -> Array:
	return sets[_set.get_item_text(_set.selected)]


func _pixels() -> int:
	return int(_custom.value) if _size.selected == SIZES.size() else SIZES[_size.selected]


func _rate() -> int:
	return [12, 16, 24, 30][_fps.selected]


func _direction_count() -> int:
	return 16 if _directions != null and _directions.selected == 1 else 8

func _describe() -> void:
	if _summary == null:
		return
	_custom.visible = _size.selected == SIZES.size()
	_custom_label.visible = _custom.visible
	var pixels := _pixels()
	var directions := _direction_count()
	if directions == 16 and pixels > 256:
		_summary.text = "16 directions supports resolutions up to 256 px."
		_action.disabled = true
		return
	if _job == null and _path.is_empty():
		_action.disabled = false
	var count := 0
	var files := 0
	var largest := Vector2i.ZERO
	for clip: String in _clips():
		var info := Baker.layout(clip, pixels, _rate(), directions)
		count += info.frames
		files += info.files.size()
		var sheet := Vector2i(info.columns, info.rows_per_direction * directions) * pixels
		if sheet.x * sheet.y > largest.x * largest.y:
			largest = sheet
	_summary.text = "%d × %d px per frame   ·   %d frames across %d directions\n" % [pixels, pixels, count * directions, directions]
	_summary.text += "%d PNG%s   ·   Largest sheet %d × %d px\n" % [
		files, "" if files == 1 else "s", largest.x, largest.y]
	_summary.text += "Idle and Walk loop. Other animations play once."


func _reset() -> void:
	if OS.has_feature("web") and not _path.is_empty():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_path))
	_path = ""
	_action.text = "Export ZIP"
	_action.disabled = false
	_back.text = "Close"
	_progress.value = 0
	_custom.editable = true
	for child in _settings.get_children():
		if child is OptionButton:
			child.disabled = false
	_describe()


func _activate() -> void:
	if _job:
		return
	if not _path.is_empty():
		if OS.has_feature("web"):
			JavaScriptBridge.download_buffer(FileAccess.get_file_as_bytes(_path), _path.get_file(), "application/zip")
		else:
			OS.shell_show_in_file_manager(ProjectSettings.globalize_path(_path))
		return
	for child in _settings.get_children():
		if child is OptionButton:
			child.disabled = true
	_custom.editable = false
	_action.disabled = true
	_action.text = "Rendering…"
	_back.text = "Cancel"
	var stamp := Time.get_datetime_string_from_system().replace(":", "-")
	var path := "user://sprites_%dpx_%dfps_%s_%d.zip" % [_pixels(), _rate(), stamp, Time.get_ticks_msec()]
	if _folder != null:
		var folder := _folder.text.strip_edges()
		if not folder.is_absolute_path() or not DirAccess.dir_exists_absolute(folder):
			_reset()
			_summary.text = "Choose an existing absolute output folder."
			return
		path = folder.path_join(path.get_file())
		var config := ConfigFile.new()
		config.set_value("export", "folder", folder)
		config.save("user://export_settings.cfg")
	_job = Baker.new()
	add_child(_job)
	_job.progress.connect(_update_progress)
	var angle: int = [0, 20, 35][_angle.selected]
	var result := await _job.bake(values, _clips(), _pixels(), _rate(), angle, path, _direction_count())
	_job.queue_free()
	_job = null
	if result != OK:
		_reset()
		_summary.text = "Export cancelled." if result == ERR_SKIP else "Export failed. " + error_string(result)
		return
	_path = path
	_action.disabled = false
	_action.text = "Download ZIP" if OS.has_feature("web") else "Show ZIP in folder"
	_back.text = "New export"
	_summary.text = "Ready · %s\nUnzip into a new folder in your 2D project." % _path.get_file()


func _update_progress(current: int, total: int, clip: String) -> void:
	_progress.value = 100.0 * current / total
	_summary.text = "%s · %d of %d frames\nKeep this window open while the ZIP is built." % [
		clip.capitalize(), current * _direction_count(), total * _direction_count()]


func _back_pressed() -> void:
	if not _path.is_empty():
		_reset()
	else:
		_close()


func _close() -> void:
	if _job:
		_job.cancelled = true
	else:
		_reset()
		hide()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		set_input_as_handled()
		_close()


func _browse_folder() -> void:
	var dialog := FileDialog.new()
	dialog.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	add_child(dialog)
	dialog.dir_selected.connect(func(path: String):
		_folder.text = path
		dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered_ratio(0.7)
