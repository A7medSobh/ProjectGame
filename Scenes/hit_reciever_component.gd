class_name HitReceiverComponent
extends Node

# These are shared by anything that inherits this script
@export var body: CharacterBody2D
@export var health_component: HealthComponent
@export var animated_sprite: AnimatedSprite2D

@export var immunity_duration: float = 1.8
var immunity_timer: float = 0.0

func _physics_process(delta: float) -> void:
	# 1. Universal Immunity & Flashing Logic
	if immunity_timer > 0:
		immunity_timer -= delta
		if animated_sprite:
			animated_sprite.modulate.a = 0.5 if Engine.get_frames_drawn() % 4 == 0 else 1.0
	else:
		if animated_sprite:
			animated_sprite.modulate.a = 1.0

# 2. The universal "Take Damage" function. 
# Anything in the game can call this function to hurt the player!
func take_hit(damage: int, knockback_y: float, knockback_x: float) -> void:
	# Ignore the hit if we are currently invincible
	if immunity_timer > 0:
		return
		
	immunity_timer = immunity_duration
	
	if health_component:
		health_component.take_damage(damage)
	
	if body:
		body.velocity.y = knockback_y
		body.velocity.x = knockback_x
