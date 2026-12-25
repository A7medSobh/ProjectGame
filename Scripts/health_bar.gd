extends TextureProgressBar

var target_health_component: HealthComponent 
 
func _ready() -> void:

	# 1. Search the whole game world for the "Player" tag
	var player = get_tree().get_first_node_in_group("Player")
	
	# 2. Check if we actually found the player
	if player != null:
		# 3. Look inside the player and grab the HealthComponent node
		target_health_component = player.get_node("HealthComponent")
		
		# 4. Connect our bar to the signals coming from that component
		target_health_component.health_changed.connect(_on_health_changed)
		
		# 5. Set the starting visuals
		max_value = target_health_component.max_health
		value = target_health_component.current_health
	else:
		push_error("HealthBar could not find the Player! Is the Player in the scene?")

# 6. This function runs automatically whenever the component yells "health_changed"
var damage_tween: Tween
func _on_health_changed(current_health: int, _max_health: int) -> void:
	print("Health Bar recieved new health: ", current_health)
	if damage_tween and damage_tween.is_valid():
		damage_tween.kill()
		
	damage_tween = create_tween()
	damage_tween.tween_property(self, "value", float(current_health), 0.3).set_trans(Tween.TRANS_SINE)
 
