extends RefCounted

const OPTIONS := {
 "personality": ["Balanced", "Playful", "Heavy", "Agile", "Timid", "Majestic"],
 "paint_pattern": ["None", "Stripes", "Spots", "Mottled", "Dorsal gradient", "Veins"],
 "leg_structure": ["Classic", "Digitigrade", "Unguligrade"],
 "pupil": ["Classic", "Round", "Vertical slit", "Horizontal slit", "Glowing"],
 "expression": ["Neutral", "Happy", "Angry", "Worried", "Curious"],
 "construction": ["Classic", "Organic", "Sculpted"],
 "archetype": ["Quadruped", "Biped", "Blob", "Floating", "Avian", "Dragon", "Serpentine", "Aquatic", "Insectoid", "Plant"],
 "element": ["Neutral", "Fire", "Water", "Nature", "Electric", "Ice", "Earth", "Shadow", "Light", "Crystal", "Poison"],
 "wings": ["Feathered", "Membrane", "Fin"],
 "surface": ["Matte", "Glossy", "Metallic", "Luminous", "Fur", "Scales", "Amphibian", "Chitin", "Bark", "Leaf", "Stone", "Crystal"],
 "body": ["Slender", "Balanced", "Compact", "Heavy"],
 "head": ["Round", "Broad", "Fox", "Wolf"],
 "ears": ["Round", "Cat", "Pointed", "Long"],
 "tail": ["Short", "Medium", "Long", "Plume"],
 "horns": ["None", "Small", "Curved", "Tall"],
 "eyes": ["Wide", "Soft", "Alert", "Narrow"],
 "feature": ["None", "Spines", "Armour", "Leaf crest", "Crystals", "Ember crest"],
 "snout": ["Classic", "Button", "Long", "Broad", "Beak"],
 "mouth": ["Closed", "Smile", "Fangs", "Tusks"],
 "markings": ["None", "Cheek spots", "Forehead gem", "Side spots", "Dorsal stripes", "Forehead blaze", "Side scales"],
 "paws": ["Classic", "Round", "Clawed", "Hooves", "Talons", "Webbed"]
}

var values: Dictionary = {"wing_span": 1.0, "wing_chord": 1.0, "eye_size": 1.0, "wings": 0, "archetype": 0,"element": 0, "surface": 0,"snout": 0, "mouth": 0, "markings": 0, "paws": 0, "feature": 0, "body": 0, "head": 0, "ears": 0, "tail": 0, "horns": 0, "eyes": 0, "length": 1.0, "bulk": 1.0, "head_size": 1.0, "legs": 1.0, "primary": Color("d77b43"), "secondary": Color("ffe0a5"), "accent": Color("713d58"), "eye_color": Color("58d9c4")}

const SURFACE_REGIONS := ["head_surface", "limb_surface", "tail_surface", "wing_surface", "belly_surface"]
const SURFACE_CONTROLS := ["paint_scale", "paint_strength", "paint_rotation", "motion_intensity", "fur_length", "fur_density", "relief_depth", "texture_scale", "effect_strength", "effect_size", "effect_density", "effect_speed"]
const ANATOMY_CONTROLS := ["body_blend", "muscularity", "joint_fullness", "waist_fullness", "neck_fullness", "tail_root", "paw_fullness"]

const FACE_CONTROLS := ["eye_width", "eye_height", "eye_tilt", "brow_size", "muzzle_width", "muzzle_length", "ear_size"]
const PROPORTION_CONTROLS := ["stance_width", "upper_leg_ratio", "chest_fullness", "posture", "toe_size"]

var defaults: Dictionary = values.duplicate()

func _init() -> void:
	values.construction = 1
	values.attachments = []
	values.personality = 0
	values.paint_pattern = 0
	values.effect_mode = 0
	values.leg_structure = 0
	values.pupil = 0
	values.expression = 0
	for key in FACE_CONTROLS + PROPORTION_CONTROLS:
		values[key] = 1.0
	for key in ANATOMY_CONTROLS:
		values[key] = 1.0
	for key in SURFACE_REGIONS:
		values[key] = 0
	for key in SURFACE_CONTROLS:
		values[key] = 1.0
	defaults = values.duplicate(true)

func randomize_design(seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for key in OPTIONS:
		if key in ["construction", "personality", "paint_pattern"]:
			continue
		values[key] = rng.randi_range(0, OPTIONS[key].size() - 1)
	for key in ["length", "bulk", "head_size", "legs", "wing_span", "wing_chord", "eye_size"] + FACE_CONTROLS + PROPORTION_CONTROLS:
		values[key] = rng.randf_range(0.8, 1.25)
	var hue := rng.randf()
	values.primary = Color.from_hsv(hue, 0.65, 0.85)
	values.secondary = Color.from_hsv(hue, 0.25, 0.98)
	values.accent = Color.from_hsv(fposmod(hue + 0.12, 1.0), 0.65, 0.48)
	values.eye_color = Color.from_hsv(fposmod(hue + 0.5, 1.0), 0.55, 0.95)

func apply_preset(index: int) -> void:
	values.attachments = []
	values.effect_mode = 0
	values.leg_structure = 0
	values.pupil = 0
	values.expression = 0
	for key in FACE_CONTROLS + PROPORTION_CONTROLS:
		values[key] = 1.0
	for key in ANATOMY_CONTROLS:
		values[key] = 1.0
	for key in SURFACE_REGIONS:
		values[key] = 0
	for key in SURFACE_CONTROLS:
		values[key] = 1.0
	if index >= 5 and index <= 13:
		var kind := index - 4
		apply_preset(0)
		values.archetype = kind
		values.head_size = 1.15
		values.eye_size = 1.15
		values.wings = 1 if kind == 5 else 0
		values.horns = 2 if kind == 5 else 0
		apply_element([1, 2, 7, 4, 9, 3, 2, 10, 3][kind - 1])
		return
	for key in ["wing_span", "wing_chord", "eye_size"]:
		values[key] = 1.0
	var presets := [
		[0, 2, 3, 3, 0, 0, 1.1, 0.85, 1.1, 1.0, "dc773b", "fff0c9", "693a39", 0],
		[1, 3, 2, 1, 0, 2, 1.2, 1.0, 0.9, 1.2, "65798e", "c9d8e0", "34465c", 0],
		[2, 0, 1, 2, 0, 0, 0.9, 0.8, 1.2, 0.85, "8f72ba", "e8d4ff", "52386d", 0],
		[3, 1, 0, 0, 0, 1, 0.9, 1.35, 1.0, 0.75, "93664a", "e0bc8d", "513b32", 2],
		[1, 3, 0, 3, 2, 3, 1.25, 1.0, 0.85, 0.8, "478e72", "b8d69a", "305c59", 1]]
	for key in OPTIONS:
		if key != "construction":
			values[key] = 0
	var row: Array = presets[index]
	var keys := ["body", "head", "ears", "tail", "horns", "eyes", "length", "bulk", "head_size", "legs", "primary", "secondary", "accent", "feature"]
	for i in keys.size():
		values[keys[i]] = Color(row[i]) if i in [10, 11, 12] else row[i]

func apply_element(index: int) -> void:
	var palettes := [
		["d77b43", "ffe0a5", "713d58"], ["b83c25", "ffd17b", "ff6924"],
		["287fb5", "a9e7f4", "40d8ff"], ["43854b", "d1e9a2", "80c94c"],
		["d9a82d", "fff1a3", "fff044"], ["78b9da", "e5faff", "8cecff"],
		["82634b", "d8b78a", "a88761"], ["382d59", "9982ba", "b64fff"],
		["e4cf9c", "fff9e9", "ffdf70"], ["6559b0", "d7caff", "b78aff"],
		["57733b", "c8d87d", "b5ef39"]]
	values.element = clampi(index, 0, palettes.size() - 1)
	var row: Array = palettes[values.element]
	values.primary = Color(row[0])
	values.secondary = Color(row[1])
	values.accent = Color(row[2])
	values.feature = [0, 5, 0, 3, 1, 4, 2, 0, 0, 4, 1][values.element]
	values.surface = [0, 0, 1, 0, 3, 1, 0, 0, 3, 1, 1][values.element]

func save_design(path: String = "user://creature_design.json") -> Error:
	var data := values.duplicate(true)
	for key in ["primary", "secondary", "accent", "eye_color"]:
		data[key] = values[key].to_html()
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(data))
	return OK

func load_design(path: String = "user://creature_design.json") -> Error:
	if not FileAccess.file_exists(path):
		return ERR_FILE_NOT_FOUND
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		return ERR_INVALID_DATA
	var next := defaults.duplicate(true)
	# Legacy saved designs preserve their exact modular anatomy.
	next.construction = 0
	for key in ["wing_span", "wing_chord", "eye_size"]:
		next[key] = 1.0
	next.archetype = 0
	for key in values:
		if not parsed.has(key):
			continue
		var value: Variant = parsed[key]
		if key == "attachments":
			if not value is Array:
				return ERR_INVALID_DATA
			next[key] = sanitize_attachments(value)
		elif values[key] is Color:
			if not value is String or not Color.html_is_valid(value):
				return ERR_INVALID_DATA
			next[key] = Color.html(value)
		elif value is float or value is int:
			if key == "effect_mode":
				next[key] = clampi(int(value), 0, 2)
			elif key in ANATOMY_CONTROLS or key in FACE_CONTROLS or key in PROPORTION_CONTROLS:
				next[key] = clampf(float(value), 0.6, 1.5)
			elif key in SURFACE_REGIONS:
				next[key] = clampi(int(value), 0, OPTIONS.surface.size())
			elif key in SURFACE_CONTROLS:
				next[key] = clampf(float(value), 0.25, 2.0)
			else:
				next[key] = clampi(int(value), 0, OPTIONS[key].size() - 1) if values[key] is int else clampf(float(value), 0.7, 1.35)
		else:
			return ERR_INVALID_DATA
	values = next
	return OK


const REGIONS := {
 "Anatomy": PROPORTION_CONTROLS + ["construction", "body_blend", "muscularity", "joint_fullness", "waist_fullness", "neck_fullness", "tail_root", "paw_fullness", "archetype", "body", "length", "bulk", "legs", "paws", "leg_structure"],
 "Face": FACE_CONTROLS + ["pupil", "expression", "head", "head_size", "eyes", "eye_size", "eye_color", "snout", "mouth", "ears"],
 "Attachments": ["tail", "horns", "feature", "wings", "wing_span", "wing_chord"],
 "Appearance": ["paint_pattern", "paint_scale", "paint_strength", "paint_rotation", "element", "surface", "markings", "primary", "secondary", "accent"]
}

func randomize_region(seed_value: int, region: String, locked: Array[String]) -> void:
	var previous := values.duplicate()
	randomize_design(seed_value)
	for key in previous:
		if key in locked or (region != "All" and key not in REGIONS.get(region, [])):
			values[key] = previous[key]

func evolve_design(stage: int) -> void:
	var strength := 0.10 * float(clampi(stage, 1, 2))
	values.bulk = clampf(float(values.bulk) + strength, 0.7, 1.35)
	values.length = clampf(float(values.length) + strength, 0.7, 1.35)
	values.head_size = clampf(float(values.head_size) - strength * 0.5, 0.7, 1.35)
	values.eye_size = clampf(float(values.eye_size) - strength * 0.4, 0.7, 1.35)
	values.horns = mini(int(values.horns) + stage, OPTIONS.horns.size() - 1)
	if int(values.archetype) in [4, 5, 7, 8]:
		values.wing_span = clampf(float(values.wing_span) + strength, 0.7, 1.35)
	if int(values.archetype) in [0, 1, 2, 3] and int(values.feature) == 0:
		values.feature = 1

func library_path(title: String) -> String:
	return "user://creature_library/" + title.sha256_text() + ".json"

func library_names() -> Array[String]:
	var names: Array[String] = []
	var dir := DirAccess.open("user://creature_library")
	if dir == null:
		return names
	for filename in dir.get_files():
		if not filename.ends_with(".name"):
			continue
		var title := FileAccess.get_file_as_string("user://creature_library/" + filename)
		if not title.is_empty() and FileAccess.file_exists(library_path(title)):
			names.append(title)
	names.sort()
	return names

func save_named(title: String) -> Error:
	if title.strip_edges().is_empty():
		return ERR_INVALID_PARAMETER
	var result := DirAccess.make_dir_recursive_absolute("user://creature_library")
	if result != OK:
		return result
	if FileAccess.file_exists(library_path(title)):
		return ERR_ALREADY_EXISTS
	result = save_design(library_path(title))
	if result != OK:
		return result
	var file := FileAccess.open("user://creature_library/" + title.sha256_text() + ".name", FileAccess.WRITE)
	if file == null:
		var failure := FileAccess.get_open_error()
		DirAccess.remove_absolute(library_path(title))
		return failure
	file.store_string(title)
	return OK


func delete_named(title: String) -> Error:
	var path := library_path(title)
	if not FileAccess.file_exists(path):
		return ERR_FILE_NOT_FOUND
	var result := DirAccess.remove_absolute(path)
	if result == OK:
		DirAccess.remove_absolute(path.get_basename() + ".name")
	return result

func rename_named(old_title: String, new_title: String) -> Error:
	if new_title.is_empty():
		return ERR_INVALID_PARAMETER
	if old_title == new_title:
		return OK
	var old_path := library_path(old_title)
	var new_path := library_path(new_title)
	if not FileAccess.file_exists(old_path):
		return ERR_FILE_NOT_FOUND
	if FileAccess.file_exists(new_path):
		return ERR_ALREADY_EXISTS
	var result := DirAccess.copy_absolute(old_path, new_path)
	if result != OK:
		return result
	var file := FileAccess.open(new_path.get_basename() + ".name", FileAccess.WRITE)
	if file == null:
		var failure := FileAccess.get_open_error()
		DirAccess.remove_absolute(new_path)
		return failure
	file.store_string(new_title)
	file.close()
	result = delete_named(old_title)
	if result != OK:
		delete_named(new_title)
	return result


const ATTACHMENT_TYPES := ["Horn", "Spine", "Crystal", "Plate", "Leaf", "Fin", "Quill"]

static func sanitize_attachments(raw: Array) -> Array:
	var result: Array = []
	for entry in raw.slice(0, 12):
		if not entry is Dictionary:
			continue
		var clean := {"kind": 0, "angle": 0.0, "along": 0.0, "size": 1.0, "tilt": 0.0, "mirror": false}
		for key in ["kind", "angle", "along", "size", "tilt"]:
			var v: Variant = entry.get(key, clean[key])
			if v is float or v is int:
				clean[key] = float(v)
		clean.kind = clampi(int(clean.kind), 0, ATTACHMENT_TYPES.size() - 1)
		clean.angle = clampf(clean.angle, -180, 180)
		clean.along = clampf(clean.along, -0.8, 0.8)
		clean.size = clampf(clean.size, 0.3, 2.0)
		clean.tilt = clampf(clean.tilt, -90, 90)
		clean.mirror = entry.get("mirror", false) == true
		result.append(clean)
	return result

func crossbreed(other: Dictionary, seed_value: int, mutation: float, locks: Array[String]) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for key in values:
		if key in locks or key in ["archetype", "construction", "attachments"] or not other.has(key):
			continue
		var a: Variant = values[key]
		var b: Variant = other[key]
		if a is Color and b is Color:
			values[key] = a.lerp(b, rng.randf_range(0.2, 0.8))
		elif a is float and (b is float or b is int):
			var low := 0.25 if key in SURFACE_CONTROLS else 0.6 if key in ANATOMY_CONTROLS else 0.7
			var high := 2.0 if key in SURFACE_CONTROLS else 1.5 if key in ANATOMY_CONTROLS else 1.35
			values[key] = clampf(lerpf(a, float(b), rng.randf()) + rng.randf_range(-mutation, mutation), low, high)
		elif a is int and b is int and rng.randf() < 0.5:
			values[key] = b
