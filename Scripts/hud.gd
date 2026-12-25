extends CanvasLayer
# Shows the health and stamina of whatever node is in the "Player" group.

const HudBar = preload("res://Scripts/hud_bar.gd")

@onready var health_bar: HudBar = $Panel/HealthBar
@onready var stamina_bar: HudBar = $Panel/StaminaBar
@onready var portrait: Control = $Panel/Portrait

var last_health := 0


func _ready() -> void:
	var player := get_tree().get_first_node_in_group("Player")
	if player == null:
		push_error("The HUD could not find a node in the Player group.")
		return

	var health: HealthComponent = player.get_node("HealthComponent")
	last_health = health.current_health
	health_bar.setup(health.max_health, health.current_health)
	health.health_changed.connect(_on_health_changed)

	stamina_bar.setup(player.max_stamina, player.stamina)
	player.stamina_changed.connect(_on_stamina_changed)
	player.stamina_empty.connect(stamina_bar.warn)


func _on_health_changed(current: int, _maximum: int) -> void:
	health_bar.set_value(current)
	if current < last_health:
		portrait.modulate = Color(1.0, 0.45, 0.6)
		create_tween().tween_property(portrait, "modulate", Color.WHITE, 0.45)
	last_health = current


func _on_stamina_changed(current: float, _maximum: int) -> void:
	stamina_bar.set_value(current)
