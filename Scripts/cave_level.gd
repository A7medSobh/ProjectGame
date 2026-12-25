extends Node2D
# The opening cave and the empty hub.

const CAMERA_ZOOM := 4.0
const HUB_ZOOM := 3.4            # pulls back a little so the hall feels big
const RESPAWN_FADE := 0.22
const WAKE_UP_ZOOM := 5.4        # starts close to the player, then pulls back

static var skip_wake_up := false   # true after dying, so the opening plays only once

@export_file("*.txt") var opening_dialogue := "res://Dialogue/wake_up.txt"
@export var play_wake_up := true   # turn off to start standing while testing

@export var pit_damage := 1     # health parts lost by falling in a pit

@onready var player: CharacterBody2D = $player
@onready var player_shape: CollisionShape2D = $player/PlayerCollisionShape2D
@onready var camera: Camera2D = $player/Camera2D
@onready var fade: ColorRect = $Overlay/Fade
@onready var hub_marker: Marker2D = $HubMarker
@onready var hud: CanvasLayer = $HUD
@onready var wake_up_prompt: Label = $Overlay/WakeUpPrompt

var plant_materials: Array[ShaderMaterial] = []
var safe_position := Vector2.ZERO    # last solid ground, used after falling in a pit
var is_respawning := false
var is_in_hub := false
var can_wake_up := false
var prompt_tween: Tween


func _ready() -> void:
	safe_position = player.position
	for plants: Node in [$Grass, $GrassFront]:
		for plant: CanvasItem in plants.get_children():
			if plant.material is ShaderMaterial and not plant_materials.has(plant.material):
				plant_materials.append(plant.material)
	$Pits.body_entered.connect(_on_pit_entered)
	player.health_component.died.connect(func() -> void: skip_wake_up = true)
	wake_up_prompt.hide()

	# A loaded save starts somewhere else, so it skips the opening too.
	var is_at_start := player_shape.global_position.distance_to($StartMarker.global_position) < 8.0
	if play_wake_up and is_at_start and not skip_wake_up:
		_start_unconscious()
	else:
		create_tween().tween_property(fade, "modulate:a", 0.0, 1.6)
	skip_wake_up = false


func _physics_process(_delta: float) -> void:
	var body_position := player_shape.global_position
	for plant_material in plant_materials:
		plant_material.set_shader_parameter("player_position", body_position + Vector2(0.0, 10.0))

	if not is_respawning and player.is_on_floor() and _has_ground_around():
		safe_position = player.position

	if (body_position.x > hub_marker.global_position.x) != is_in_hub:
		is_in_hub = not is_in_hub
		var zoom := HUB_ZOOM if is_in_hub else CAMERA_ZOOM
		create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT).tween_property(camera, "zoom", Vector2(zoom, zoom), 1.8)


# --- Opening ---

func _start_unconscious() -> void:
	player.set_physics_process(false)   # no control until he is standing
	player.AnimatedSprite.play("Unconscious")
	hud.hide()
	camera.zoom = Vector2(WAKE_UP_ZOOM, WAKE_UP_ZOOM)
	create_tween().tween_property(fade, "modulate:a", 0.0, 3.0)

	await get_tree().create_timer(2.2).timeout
	can_wake_up = true
	wake_up_prompt.modulate.a = 0.0
	wake_up_prompt.show()
	prompt_tween = create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	prompt_tween.tween_property(wake_up_prompt, "modulate:a", 0.9, 1.1)
	prompt_tween.tween_property(wake_up_prompt, "modulate:a", 0.25, 1.1)


func _input(event: InputEvent) -> void:
	if not can_wake_up or not event.is_pressed() or event.is_echo():
		return
	if event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton:
		can_wake_up = false
		get_viewport().set_input_as_handled()
		_wake_up()


func _wake_up() -> void:
	prompt_tween.kill()
	create_tween().tween_property(wake_up_prompt, "modulate:a", 0.0, 0.3)
	player.AnimatedSprite.play("WakeUp")
	create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT).tween_property(camera, "zoom", Vector2(CAMERA_ZOOM, CAMERA_ZOOM), 2.6)
	await player.AnimatedSprite.animation_finished

	wake_up_prompt.hide()
	player.set_physics_process(true)
	if not opening_dialogue.is_empty():
		await Dialogue.play(opening_dialogue)
	hud.show()


# Only remember spots with floor on both sides, so the player never returns to an edge.
func _has_ground_around() -> bool:
	for side: float in [-12.0, 12.0]:
		if not player.test_move(player.global_transform.translated(Vector2(side, 0.0)), Vector2(0.0, 4.0)):
			return false
	return true


func _on_pit_entered(body: Node2D) -> void:
	if body != player or is_respawning:
		return
	is_respawning = true
	player.set_physics_process(false)
	var tween := create_tween()
	tween.tween_property(fade, "modulate:a", 1.0, RESPAWN_FADE)
	await tween.finished

	player.health_component.take_damage(pit_damage)
	if player.health_component.current_health <= 0:
		return   # the player script restarts the level

	player.position = safe_position
	player.velocity = Vector2.ZERO
	player.last_velocity = Vector2.ZERO
	player.reset_physics_interpolation()
	camera.reset_smoothing()
	player.set_physics_process(true)
	is_respawning = false
	create_tween().tween_property(fade, "modulate:a", 0.0, RESPAWN_FADE * 1.6)
