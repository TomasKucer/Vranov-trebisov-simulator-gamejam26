extends Control

# ------------------------------------ SIGNALS ------------------------------------

signal new_game
signal load_game

# ------------------------------------ ONREADY ------------------------------------

@onready var main_panel: Panel = $MainPanel
@onready var settings_panel: Panel = $SettingsPanel
@onready var load_game_button: Button = $MainPanel/LoadGame

func _ready() -> void:
	if FileAccess.file_exists("user://Data/saves/save.tres"):
		load_game_button.disabled = false

# ------------------------------------ FUNCTIONS ------------------------------------

func _new_game_pressed() -> void:
	new_game.emit()

func _load_game_pressed() -> void:
	load_game.emit()

func _settings_pressed() -> void:
	main_panel.hide()
	settings_panel.show()

func _exit_pressed() -> void:
	get_tree().quit()

func _back_pressed() -> void:
	LocalSettingsManager.save_settings()
	settings_panel.hide()
	main_panel.show()
