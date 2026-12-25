extends RefCounted
# Player options, saved to user://settings.cfg.
# Use from any script: const GameSettings = preload("res://Scripts/game_settings.gd")

const PATH := "user://settings.cfg"
const DEFAULTS := {
	"Master": 0.8,
	"Music": 0.8,
	"SFX": 0.8,
	"fullscreen": false,
	"vsync": true,
}

static var values: Dictionary = DEFAULTS.duplicate()


static func load_and_apply(window: Window) -> void:
	var file := ConfigFile.new()
	if file.load(PATH) == OK:
		for key: String in DEFAULTS:
			values[key] = file.get_value("settings", key, DEFAULTS[key])
	apply(window)


static func save() -> void:
	var file := ConfigFile.new()
	for key: String in values:
		file.set_value("settings", key, values[key])
	file.save(PATH)


static func reset(window: Window) -> void:
	values = DEFAULTS.duplicate()
	apply(window)
	save()


static func apply(window: Window) -> void:
	for bus_name: String in ["Master", "Music", "SFX"]:
		var bus := AudioServer.get_bus_index(bus_name)
		if bus != -1:
			AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(values[bus_name], 0.0001)))
			AudioServer.set_bus_mute(bus, values[bus_name] <= 0.0)

	# Keep the same view of the game at any window size or in fullscreen.
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	window.content_scale_size = Vector2i(1920, 1080)

	var is_fullscreen := window.mode == Window.MODE_FULLSCREEN or window.mode == Window.MODE_EXCLUSIVE_FULLSCREEN
	if values["fullscreen"] != is_fullscreen:
		window.mode = Window.MODE_FULLSCREEN if values["fullscreen"] else Window.MODE_WINDOWED

	var vsync := DisplayServer.VSYNC_ENABLED if values["vsync"] else DisplayServer.VSYNC_DISABLED
	if DisplayServer.window_get_vsync_mode() != vsync:
		DisplayServer.window_set_vsync_mode(vsync)
