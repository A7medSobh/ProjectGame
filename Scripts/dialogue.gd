class_name Dialogue
extends CanvasLayer
# Story dialogue. Use it from any script:
#
#     await Dialogue.play("res://Dialogue/wake_up.txt")
#     await Dialogue.say("Hero", "What is this place?")
#
# "await" waits until the player has read everything. The player cannot move meanwhile.
# How to write the text files is explained in Dialogue/HOW_TO_WRITE.txt.

const SCENE_PATH := "res://Scenes/dialogue_box.tscn"
const PORTRAIT_FOLDER := "res://Dialogue/portraits/"

# Optional looks for each speaker. Anyone not listed gets DEFAULT_COLOR.
#   color: the name's color      name: shown instead of the name in the file
#   pitch: voice, higher is lighter
const DEFAULT_COLOR := Color(0.62, 0.7, 0.98)
const SPEAKERS := {
	"Hero": {"color": Color(1.0, 0.42, 0.42), "pitch": 1.0},
	"???": {"color": Color(0.72, 0.5, 1.0), "pitch": 0.7},
}

@export var letters_per_second := 42.0
@export var comma_pause := 0.12
@export var sentence_pause := 0.3

@onready var panel: Control = $Panel
@onready var name_label: Label = $Panel/Name
@onready var text_label: RichTextLabel = $Panel/Text
@onready var portrait: Control = $Panel/Portrait
@onready var portrait_image: TextureRect = $Panel/Portrait/Image
@onready var next_arrow: Polygon2D = $Panel/NextArrow
@onready var voice: AudioStreamPlayer = $Voice

static var current: Dialogue      # the box on screen, if there is one

var is_typing := false
var skip_typing := false
var pauses := {}                  # letter index -> seconds, from [pause=...] tags
var time := 0.0
var text_left_with_portrait := 0.0
var text_left_alone := 60.0

signal _next_pressed


# --- Use these ---

static func play(file_path: String) -> void:
	await show_lines(read_file(file_path))


static func say(speaker: String, text: String) -> void:
	await show_lines([{"speaker": speaker, "text": text}])


static func is_open() -> bool:
	return is_instance_valid(current)


static func show_lines(lines: Array) -> void:
	if lines.is_empty():
		return
	var tree := Engine.get_main_loop() as SceneTree
	while is_open():   # wait for the previous conversation
		await tree.process_frame

	current = (load(SCENE_PATH) as PackedScene).instantiate()
	(tree.current_scene if tree.current_scene else tree.root).add_child(current)
	await current._run(lines)


# Turns a text file into a list of {speaker, text}.
static func read_file(file_path: String) -> Array:
	var lines := []
	if not FileAccess.file_exists(file_path):
		push_error("Dialogue file not found: " + file_path)
		return lines
	var speaker_pattern := RegEx.create_from_string("^([^:\\[\\]>]{1,24}):\\s+(.+)$")
	for raw: String in FileAccess.get_file_as_string(file_path).split("\n"):
		var line := raw.strip_edges()
		if line.is_empty() or line.begins_with("#"):
			continue
		if line.begins_with(">"):   # narrator
			lines.append({"speaker": "", "text": line.substr(1).strip_edges()})
			continue
		var found := speaker_pattern.search(line)
		if found:
			lines.append({"speaker": found.get_string(1).strip_edges(), "text": found.get_string(2)})
		else:
			lines.append({"speaker": "", "text": line})
	return lines


# --- How it works ---

func _ready() -> void:
	text_left_with_portrait = text_label.offset_left
	panel.modulate.a = 0.0
	next_arrow.hide()


func _run(lines: Array) -> void:
	_set_player_control(false)
	_prepare_line(lines[0])
	var slide := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	slide.tween_property(panel, "modulate:a", 1.0, 0.25)
	slide.tween_property(panel, "position:y", panel.position.y, 0.3).from(panel.position.y + 22.0)
	await slide.finished

	for i in lines.size():
		if i > 0:
			_prepare_line(lines[i])
		await _type_line()
		next_arrow.show()
		await _next_pressed
		next_arrow.hide()

	var fade := create_tween()
	fade.tween_property(panel, "modulate:a", 0.0, 0.2)
	await fade.finished
	# The button that closed the box must not also make the player jump or attack.
	await get_tree().physics_frame
	await get_tree().physics_frame
	_set_player_control(true)
	current = null
	queue_free()


func _prepare_line(line: Dictionary) -> void:
	var speaker: String = line["speaker"]
	var look: Dictionary = SPEAKERS.get(speaker, {})
	name_label.text = look.get("name", speaker)
	name_label.add_theme_color_override("font_color", look.get("color", DEFAULT_COLOR))
	voice.pitch_scale = look.get("pitch", 1.0)

	var image_path := PORTRAIT_FOLDER + speaker.to_lower().replace(" ", "_").replace("?", "") + ".png"
	var has_portrait := not speaker.is_empty() and ResourceLoader.exists(image_path)
	portrait.visible = has_portrait
	if has_portrait:
		portrait_image.texture = load(image_path)
	text_label.offset_left = text_left_with_portrait if has_portrait else text_left_alone
	name_label.offset_left = text_label.offset_left

	var text: String = _read_pauses(line["text"])
	if speaker.is_empty():
		text = "[center][i]" + text + "[/i][/center]"
	text_label.text = text
	text_label.visible_characters = 0


# Removes [pause=0.5] tags and remembers where they were.
func _read_pauses(text: String) -> String:
	pauses.clear()
	var pattern := RegEx.create_from_string("\\[pause=([0-9.]+)\\]")
	var tags := RegEx.create_from_string("\\[[^\\]]*\\]")
	var found := pattern.search(text)
	while found:
		var before := text.substr(0, found.get_start())
		pauses[tags.sub(before, "", true).length()] = found.get_string(1).to_float()
		text = before + text.substr(found.get_end())
		found = pattern.search(text)
	return text


func _type_line() -> void:
	is_typing = true
	skip_typing = false
	var letters := text_label.get_parsed_text()
	for i in letters.length():
		if skip_typing:
			break
		text_label.visible_characters = i + 1
		if i % 3 == 0 and letters[i] != " ":
			voice.play()
		await _wait(1.0 / letters_per_second + _pause_after(letters, i))
	text_label.visible_characters = -1
	is_typing = false


func _pause_after(letters: String, i: int) -> float:
	var extra: float = pauses.get(i + 1, 0.0)
	var is_last := i == letters.length() - 1
	if is_last or not letters[i + 1] in [" ", "\n", "."]:
		return extra
	if letters[i] in [".", "!", "?", "…"]:
		return extra + (0.16 if letters[i + 1] == "." else sentence_pause)
	return extra + (comma_pause if letters[i] in [",", ";", ":"] else 0.0)


func _wait(seconds: float) -> void:
	while seconds > 0.0 and not skip_typing:
		await get_tree().process_frame
		seconds -= get_process_delta_time()


func _process(delta: float) -> void:
	time += delta
	next_arrow.position.y = panel.size.y - 40.0 + sin(time * 5.0) * 4.0


func _input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	var is_click: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT
	if is_click or event.is_action("ui_accept") or event.is_action("attack") or event.is_action("interact"):
		get_viewport().set_input_as_handled()
		if is_typing:
			skip_typing = true        # first press shows the whole line
		elif next_arrow.visible:
			_next_pressed.emit()      # second press goes on


func _set_player_control(is_enabled: bool) -> void:
	var player := get_tree().get_first_node_in_group("Player")
	if player and player.has_method("set_controls_enabled"):
		player.set_controls_enabled(is_enabled)
