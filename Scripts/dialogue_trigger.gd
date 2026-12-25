extends Area2D
# Drop Scenes/dialogue_trigger.tscn into a level, pick a text file, and move it into place.
# Resize the area with its CollisionShape2D (right-click it > Make Unique first).

signal finished   # connect this to make something happen after the conversation

enum StartMode { PRESS_UP, AUTOMATIC }

@export_file("*.txt") var dialogue_file := ""
@export var start_mode := StartMode.PRESS_UP
@export var prompt := "Talk"             # shown above, only for PRESS_UP
@export var only_once := false           # stays used until the game is closed
@export_file("*.txt") var repeat_file := ""   # optional, played from the second time on

static var times_played := {}            # remembered when the level restarts

@onready var prompt_label: Label = $Prompt

var player: Node2D


func _ready() -> void:
	_add_interact_input()
	prompt_label.text = prompt
	prompt_label.modulate.a = 0.0
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func _on_body_entered(body: Node2D) -> void:
	if not body.is_in_group("Player") or _is_used_up():
		return
	player = body
	if start_mode == StartMode.AUTOMATIC:
		_start()
	else:
		_fade_prompt(1.0)


func _on_body_exited(body: Node2D) -> void:
	if body == player:
		player = null
		_fade_prompt(0.0)


func _unhandled_input(event: InputEvent) -> void:
	if player and start_mode == StartMode.PRESS_UP and event.is_action_pressed("interact") \
			and not Dialogue.is_open() and player.is_on_floor() and player.controls_enabled:
		get_viewport().set_input_as_handled()
		_start()


func _start() -> void:
	var key := str(get_tree().current_scene.scene_file_path if get_tree().current_scene else "", get_path())
	var count: int = times_played.get(key, 0)
	times_played[key] = count + 1
	_fade_prompt(0.0)
	await Dialogue.play(repeat_file if count > 0 and not repeat_file.is_empty() else dialogue_file)
	finished.emit()
	if player and start_mode == StartMode.PRESS_UP and not _is_used_up():
		_fade_prompt(1.0)


func _is_used_up() -> bool:
	var key := str(get_tree().current_scene.scene_file_path if get_tree().current_scene else "", get_path())
	return only_once and times_played.get(key, 0) > 0


func _fade_prompt(alpha: float) -> void:
	create_tween().tween_property(prompt_label, "modulate:a", alpha, 0.2)


# Add your own "interact" action in the Input Map to override these.
static func _add_interact_input() -> void:
	if InputMap.has_action("interact"):
		return
	InputMap.add_action("interact")
	for key: Key in [KEY_UP, KEY_E]:
		var key_event := InputEventKey.new()
		key_event.physical_keycode = key
		InputMap.action_add_event("interact", key_event)
	for button: JoyButton in [JOY_BUTTON_DPAD_UP, JOY_BUTTON_Y]:
		var pad_event := InputEventJoypadButton.new()
		pad_event.button_index = button
		InputMap.action_add_event("interact", pad_event)
