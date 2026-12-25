class_name HealthComponent
extends Node

signal health_changed(current_health: int, max_health: int)
signal died

@export var max_health: int = 3   # health parts, each hit takes one
var current_health: int

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	current_health = max_health
	health_changed.emit(current_health, max_health)
	pass # Replace with function body.


func take_damage(amount: int) -> void:
	# to make sure health doesnt go above max OR below 0
	current_health = clampi(current_health - amount, 0, max_health)
	
	health_changed.emit(current_health, max_health)
	
	if current_health == 0:
		died.emit()
		
func heal(amount: int) -> void:
	current_health = clampi(current_health + amount, 0, max_health)
	health_changed.emit(current_health, max_health)
