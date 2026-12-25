class_name TileHazardCollider
extends HitReceiverComponent # <-- IMPORTANT: We inherit the parent class here!

@export var hazard_damage: int = 1
@export var bounce_force: float = -200.0

func _physics_process(delta: float) -> void:
	# 1. Call the parent's _physics_process first to handle the flashing/timers!
	super(delta)
	
	# 2. Only check for spikes if the parent says we aren't immune right now
	if immunity_timer <= 0:
		check_for_hazards()

func check_for_hazards() -> void:
	if not body: return 

	# Loop through everything the player touched this frame
	for i in body.get_slide_collision_count():
		var collision = body.get_slide_collision(i)
		var collider = collision.get_collider()

		# Check if it's a TileMap
		if collider and collider.has_method("get_cell_tile_data"):
			var collision_point = collision.get_position() - collision.get_normal() * 4
			var tile_coords = collider.local_to_map(collider.to_local(collision_point))
			# TileMapLayer has no layer number, the older TileMap needs one
			var tile_data = collider.get_cell_tile_data(tile_coords) if collider is TileMapLayer else collider.get_cell_tile_data(0, tile_coords)

			# Read the secret tag
			if tile_data and tile_data.get_custom_data("is_spike"):
				# Calculate horizontal bounce direction based on sprite flip
				var bounce_dir = -sign(animated_sprite.scale.x) if animated_sprite else 0
				var knockback_x = bounce_force * -bounce_dir 
				
				# 3. Call the parent's function to actually apply the damage!
				take_hit(hazard_damage, bounce_force, knockback_x)
				break
