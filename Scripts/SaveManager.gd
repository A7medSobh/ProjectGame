extends Node


# The path where the save file will be stored.
# "user://" means it saves in the hidden app data folder on the player's PC, not the project folder.
const SAVE_PATH = "user://savegame.save"

# global variables to hold data between scenes
var current_player_x = 0.0
var current_player_y = 0.0
var has_save_data_to_load = false

func saveGame(player_node):
	# 1. Create a Dictionary with the data you want to keep
	var save_dict = {
		"player_x": player_node.position.x,
		"player_y": player_node.position.y,
		"health": 100 # Replace with your actual health variable
	}
	
	# 2. Open the file in WRITE mode
	var file = FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	
	# 3. Convert the dictionary to a JSON string and store it
	var json_string = JSON.stringify(save_dict)
	file.store_line(json_string)
	print("Game Saved!")
	
func loadGame():
	if not FileAccess.file_exists(SAVE_PATH):
		print("No save file found!")
		return
		
	var file = FileAccess.open(SAVE_PATH, FileAccess.READ)
	
	var json_string = file.get_line()
	var json = JSON.new()
	var parse_result = json.parse(json_string)
	
	if parse_result == OK:
		var saved_data = json.get_data()
		
		current_player_x = saved_data["player_x"]
		current_player_y = saved_data["player_y"]
		has_save_data_to_load = true
		# health = saved_data["health"]
		
		print("Save data read successfully!")
