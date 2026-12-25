extends Control

const GameSettings = preload("res://Scripts/game_settings.gd")
const GAME_SCENE := "res://Scenes/cave_start.tscn"
const FADE_TIME := 0.5

# How far each background layer shifts with the mouse, in pixels.
@export var mouse_parallax := {
	"Sun": 6.0, "FarHills": 10.0, "NearHills": 18.0, "Trees": 28.0, "Cliff": 40.0,
}

@onready var menu: VBoxContainer = $VBoxContainer
@onready var selector: Control = $Selector
@onready var settings_panel: Control = $SettingsPanel
@onready var credits_panel: Control = $CreditsPanel
@onready var fade: ColorRect = $Fade
@onready var move_sound: AudioStreamPlayer = $MoveSound
@onready var select_sound: AudioStreamPlayer = $SelectSound
@onready var sliders := {"Master": %MasterSlider, "Music": %MusicSlider, "SFX": %SFXSlider}
@onready var toggles := {"fullscreen": %FullscreenToggle, "vsync": %VSyncToggle}

var layer_origins := {}
var parallax_offset := Vector2.ZERO
var last_menu_button: Button
var is_busy := true      # true while fading, so nothing can be pressed twice
var is_quiet := true     # true while focus is moved by code, so it makes no sound


func _ready() -> void:
	GameSettings.load_and_apply(get_window())
	for layer: String in mouse_parallax:
		layer_origins[layer] = get_node("Background/" + layer).position

	$VBoxContainer/StartGame.pressed.connect(_on_start_button_pressed)
	$VBoxContainer/LoadGame.pressed.connect(_on_load_button_pressed)
	$VBoxContainer/Settings.pressed.connect(_open_panel.bind(settings_panel, sliders["Master"]))
	$VBoxContainer/Credits.pressed.connect(_open_panel.bind(credits_panel, %CreditsBack))
	$VBoxContainer/Quit.pressed.connect(_on_quit_button_pressed)
	%SettingsBack.pressed.connect(_close_panels)
	%CreditsBack.pressed.connect(_close_panels)
	%ResetButton.pressed.connect(_on_reset_pressed)

	# Load Game is only available once a save file exists.
	if not FileAccess.file_exists(SaveManager.SAVE_PATH):
		$VBoxContainer/LoadGame.disabled = true
		$VBoxContainer/LoadGame.focus_mode = Control.FOCUS_NONE

	for button: Button in menu.get_children():
		button.focus_entered.connect(_on_menu_button_focused.bind(button))
	for control: Control in find_children("*", "BaseButton") + find_children("*", "HSlider"):
		control.mouse_entered.connect(_on_control_hovered.bind(control))
		control.focus_entered.connect(_play_move_sound)

	_refresh_settings_controls()
	for key: String in sliders:
		sliders[key].value_changed.connect(_on_volume_changed.bind(key))
	for key: String in toggles:
		toggles[key].toggled.connect(_on_toggle_changed.bind(key))

	settings_panel.hide()
	credits_panel.hide()
	await get_tree().process_frame   # wait for the buttons to be laid out
	$VBoxContainer/StartGame.grab_focus()
	is_quiet = false
	is_busy = false

	fade.show()
	fade.modulate.a = 1.0
	create_tween().tween_property(fade, "modulate:a", 0.0, FADE_TIME)


func _process(delta: float) -> void:
	var half_size := size / 2.0
	var target := ((get_local_mouse_position() - half_size) / half_size).clamp(-Vector2.ONE, Vector2.ONE)
	parallax_offset = parallax_offset.lerp(target, 1.0 - exp(-4.0 * delta))
	for layer: String in mouse_parallax:
		get_node("Background/" + layer).position = layer_origins[layer] - parallax_offset * mouse_parallax[layer] * Vector2(1.0, 0.4)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not menu.visible:
		_close_panels()
		get_viewport().set_input_as_handled()


# --- Menu buttons ---

func _on_start_button_pressed() -> void:
	_change_to_game()


func _on_load_button_pressed() -> void:
	if is_busy:
		return
	SaveManager.loadGame()
	if SaveManager.has_save_data_to_load:
		_change_to_game()


func _on_quit_button_pressed() -> void:
	if is_busy:
		return
	is_busy = true
	await _fade_out()
	get_tree().quit()


func _change_to_game() -> void:
	if is_busy:
		return
	is_busy = true
	select_sound.play()
	await _fade_out()
	get_tree().change_scene_to_file(GAME_SCENE)


func _fade_out() -> void:
	fade.mouse_filter = Control.MOUSE_FILTER_STOP
	var tween := create_tween()
	tween.tween_property(fade, "modulate:a", 1.0, FADE_TIME)
	await tween.finished


func _on_menu_button_focused(button: Button) -> void:
	last_menu_button = button
	var target := menu.position.y + button.position.y + (button.size.y - selector.size.y) / 2.0
	if is_quiet:
		selector.position.y = target
	else:
		create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT).tween_property(selector, "position:y", target, 0.16)


# --- Panels ---

func _open_panel(panel: Control, first_control: Control) -> void:
	if is_busy:
		return
	select_sound.play()
	menu.hide()
	selector.hide()
	panel.show()
	panel.modulate.a = 0.0
	create_tween().tween_property(panel, "modulate:a", 1.0, 0.18)
	_focus_quietly(first_control)


func _close_panels() -> void:
	if settings_panel.visible:
		GameSettings.save()
	select_sound.play()
	settings_panel.hide()
	credits_panel.hide()
	menu.show()
	selector.show()
	_focus_quietly(last_menu_button)


# --- Settings ---

func _refresh_settings_controls() -> void:
	for key: String in sliders:
		sliders[key].set_value_no_signal(GameSettings.values[key] * 100.0)
		_update_volume_label(key)
	for key: String in toggles:
		toggles[key].set_pressed_no_signal(GameSettings.values[key])
		toggles[key].text = "On" if GameSettings.values[key] else "Off"


func _update_volume_label(key: String) -> void:
	get_node("%" + key + "Value").text = "%d%%" % roundi(sliders[key].value)


func _on_volume_changed(value: float, key: String) -> void:
	GameSettings.values[key] = value / 100.0
	GameSettings.apply(get_window())
	_update_volume_label(key)
	if key != "Music":
		move_sound.play()   # lets you hear the new level


func _on_toggle_changed(is_on: bool, key: String) -> void:
	GameSettings.values[key] = is_on
	GameSettings.apply(get_window())
	GameSettings.save()
	toggles[key].text = "On" if is_on else "Off"
	select_sound.play()


func _on_reset_pressed() -> void:
	GameSettings.reset(get_window())
	_refresh_settings_controls()
	select_sound.play()


# --- Focus and sound ---

# Hovering focuses, so the mouse, keyboard and gamepad share one highlight.
func _on_control_hovered(control: Control) -> void:
	if control.focus_mode != Control.FOCUS_NONE and not control.has_focus():
		control.grab_focus()


func _focus_quietly(control: Control) -> void:
	is_quiet = true
	control.grab_focus()
	is_quiet = false


func _play_move_sound() -> void:
	if not is_quiet:
		move_sound.play()
