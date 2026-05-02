extends Node

# ------------------------------------ READ ME ------------------------------------

## SCRIPT: local_settings_manager.gd
## AUTHOR: Kikop777
## All rights reserved. 
## You may NOT copy, modify, or distribute this file without permission.

# ------------------------------------ USAGE ------------------------------------

## AUTOLOAD
## Used to load and save all Players settings to the game.

# ------------------------------------ SIGNALS ------------------------------------

signal settings_updated
signal settings_loaded
signal event_listened(event, keybind_id: String)

# ------------------------------------ VARS / CONST ------------------------------------

var data : LocalSettings
var world_enviroment : WorldEnvironment

const SETTINGS_PATH := "user://Data/player/player_settings.tres"
const KEYBINDS_PATH := "user://Data/player/keybinds.tres"

# ------------------------------------ FUNCTIONS ------------------------------------

func load_settings() -> void:
	# Load settings from disk or create a fresh resource
	if ResourceLoader.exists(SETTINGS_PATH):
		data = ResourceLoader.load(SETTINGS_PATH) as LocalSettings
	else:
		data = LocalSettings.new()
	
	# Apply immediately on startup
	apply_settings()

func save_settings() -> void:
	var dir := DirAccess.open("user://")
	if not dir.dir_exists("Data/player"):
		dir.make_dir_recursive("Data/player")
	
	# Tries to save settings
	var err = ResourceSaver.save(data, SETTINGS_PATH)
	if err != OK:
		push_error("Failed to save settings! Error code: %s" % err)

func apply_settings() -> void:
	if not data: return
	
	# GEGERAL
	set_brightness(data.brightness)
	
	# VIDEO
	apply_resolution(data.window_mode, data.resolution_width, data.resolution_height)
	set_vsync(data.vsync)
	set_antialiasing(data.antialiasing)
	set_post_effects(data.bloom)
	
	# AUDIO
	set_master_volume(data.master_volume)
	
	# CONTROLS
	set_raw_input(data.raw_input)
	
	# Lock window resizing
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_RESIZE_DISABLED, true)
	
	settings_loaded.emit()

# GENERAL
func set_brightness(value: float) -> void:
	# default exposure is 1.0
	world_enviroment.environment.tonemap_exposure = value

# VIDEO
func apply_resolution(mode: int, width: int, height: int) -> void:
	# Modes: 0 = windowed, 1 = fullscreen, 2 = borderless
	match mode:
		0: 
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_size(Vector2i(width, height))
			get_viewport().scaling_3d_scale = 1.0  # native render
		1:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
			DisplayServer.window_set_size(DisplayServer.screen_get_size())
			# Internal scaling for performance
			#get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
			get_viewport().scaling_3d_scale = float(width) / float(DisplayServer.screen_get_size().x)
		2:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
			DisplayServer.window_set_size(Vector2i(width, height))
			# Internal scaling for performance
			get_viewport().scaling_3d_scale = 1.0

func set_vsync(enabled: bool) -> void:
	ProjectSettings.set_setting("display/window/vsync/vsync_mode", 
		(DisplayServer.VSYNC_ENABLED if enabled else DisplayServer.VSYNC_DISABLED))

func set_antialiasing(mode: int) -> void:
	# mode: 0 = Off, 1 = TAA, 2 = 2x, 3 = 4x, 4 = 8x
	var vp := get_viewport()
	
	# Reset everything first
	vp.use_taa = false
	vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.msaa_2d = Viewport.MSAA_DISABLED
	#ProjectSettings.set_setting("rendering/anti_aliasing/quality/use_taa", false)
	#ProjectSettings.set_setting("rendering/anti_aliasing/quality/msaa_3d", 0)
	#ProjectSettings.set_setting("rendering/anti_aliasing/quality/msaa_2d", 0)
	
	match mode:
		0:
			pass # everything stays disabled
		1:
			vp.use_taa = true
			#ProjectSettings.set_setting("rendering/anti_aliasing/quality/use_taa", true)
		2:
			vp.msaa_3d = Viewport.MSAA_2X
			vp.msaa_2d = Viewport.MSAA_2X
			#ProjectSettings.set_setting("rendering/anti_aliasing/quality/msaa_3d", 1)
			#ProjectSettings.set_setting("rendering/anti_aliasing/quality/msaa_2d", 1)
		3:
			vp.msaa_3d = Viewport.MSAA_4X
			vp.msaa_2d = Viewport.MSAA_4X
			#ProjectSettings.set_setting("rendering/anti_aliasing/quality/msaa_3d", 2)
			#ProjectSettings.set_setting("rendering/anti_aliasing/quality/msaa_2d", 2)
		4:
			vp.msaa_3d = Viewport.MSAA_8X
			vp.msaa_2d = Viewport.MSAA_8X
			#ProjectSettings.set_setting("rendering/anti_aliasing/quality/msaa_3d", 3)
			#ProjectSettings.set_setting("rendering/anti_aliasing/quality/msaa_2d", 3)

func set_post_effects(enabled: bool) -> void:
	var env = world_enviroment.environment
	env.glow_bloom = 0.0 if enabled else 0.2

# AUDIO
func set_master_volume(value: float) -> void:
	AudioServer.set_bus_volume_linear(AudioServer.get_bus_index("Master"), value)

# CONTROLS
func set_raw_input(enabled: bool) -> void:
	Input.set_use_accumulated_input(enabled)
