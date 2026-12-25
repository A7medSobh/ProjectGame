class_name HazardColliderComponent
extends Node

# These export variables let us assign the pieces in the inspector
@export var body: CharacterBody2D
@export var health_component: HealthComponent
@export var animated_sprite: AnimatedSprite2D

const IMMUNITY_DURATION: float = 1.8
const DAMAGE_AMOUNT: int = 1
const BOUNCE_FORCE: float = -200.0

var immunity_timer: float = 0.0

func _physics_process(delta: float) -> void:
	# 1. Handle Immunity & Flashing
	if immunity_timer > 0:
		immunity_timer -= delta
		if animated_sprite:
			animated_sprite.modulate.a = 0.5 if Engine.get_frames_drawn() % 4 == 0 else 1.0
	else:
		if animated_sprite:
			animated_sprite.modulate.a = 1.0
		
		# 2. Only check for spikes if we aren't immune
		check_for_hazards()

func check_for_hazards() -> void:
	if not body: return # Failsafe if body isn't assigned

	# Loop through everything the player touched this frame
	for i in body.get_slide_collision_count():
		var collision = body.get_slide_collision(i)
		var collider = collision.get_collider()

		# Check if it's a TileMap
		if collider and collider.has_method("get_cell_tile_data"):
			var collision_point = collision.get_position() - collision.get_normal() * 4
			var tile_coords = collider.local_to_map(collider.to_local(collision_point))
			var tile_data = collider.get_cell_tile_data(0, tile_coords)

			# Read the secret tag
			if tile_data and tile_data.get_custom_data("is_spike"):
				trigger_hazard_hit()
				break # Stop checking after we hit one spike

func trigger_hazard_hit() -> void:
	immunity_timer = IMMUNITY_DURATION
	
	if health_component:
		health_component.take_damage(DAMAGE_AMOUNT)
	
	if body and animated_sprite:
		body.velocity.y = BOUNCE_FORCE # Bounce the player up
	
		var bounce_direction = -sign(animated_sprite.scale.x)
		body.velocity.x = BOUNCE_FORCE * -bounce_direction # Bounce the player left or right depending on direction
