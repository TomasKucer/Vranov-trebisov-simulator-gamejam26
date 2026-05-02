extends Node

# ------------------------------------ USAGE ------------------------------------

## AUTOLOAD. Sleduje in-game čas a keď prejde z nočného okna do rána (5:00),
## spustí sleep sekvenciu — fade to black, posun na 6:00 ďalšieho dňa, fade in.
##
## Používa GameState.sleep_until_morning() a vlastný CanvasLayer s ColorRect
## pre visual fade efekt.

# ------------------------------------ EXPORTS ------------------------------------

@export var auto_sleep_hour : float = 5.0       # o 5:00 ráno automatický spánok
@export var fade_duration : float = 1.2

# ------------------------------------ VARS ------------------------------------

var _fade_layer : CanvasLayer
var _fade_rect : ColorRect
var _last_hour : int = -1
var _did_auto_sleep_for_day : int = -1

# ------------------------------------ LIFECYCLE ------------------------------------

func _ready() -> void:
	_setup_fade_layer()
	GameState.hour_changed.connect(_on_hour_changed)
	GameState.world_loaded.connect(_on_world_loaded)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("rest"):
		# Manuálny spánok — kedykoľvek, ak hráč nie je už v sleep procese
		if not GameState.is_sleeping():
			_do_sleep()
			get_viewport().set_input_as_handled()

func _on_world_loaded() -> void:
	_did_auto_sleep_for_day = -1
	_last_hour = int(GameState.time_of_day)

# ------------------------------------ FADE LAYER ------------------------------------

func _setup_fade_layer() -> void:
	_fade_layer = CanvasLayer.new()
	_fade_layer.layer = 90
	add_child(_fade_layer)

	_fade_rect = ColorRect.new()
	_fade_rect.color = Color(0, 0, 0, 0)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_layer.add_child(_fade_rect)

# ------------------------------------ SLEEP FLOW ------------------------------------

func _on_hour_changed(hour: int) -> void:
	if hour == int(auto_sleep_hour) and _did_auto_sleep_for_day != GameState.days:
		_did_auto_sleep_for_day = GameState.days
		_do_sleep()

func _do_sleep() -> void:
	# Zastav čas počas sleep sekvencie
	var was_frozen : bool = GameState.time_freeze
	GameState.time_freeze = true

	# Zabi všetkých živých goblinov — ráno je čistý štart
	for g in get_tree().get_nodes_in_group("goblin"):
		if is_instance_valid(g) and g.has_method("_die"):
			g.call("_die", null)
		elif is_instance_valid(g):
			g.queue_free()

	# Fade to black
	var t := create_tween()
	t.tween_property(_fade_rect, "color:a", 1.0, fade_duration)
	await t.finished

	# Posun času cez sleep API
	GameState.sleep_until_morning()

	# Fade in
	var t2 := create_tween()
	t2.tween_property(_fade_rect, "color:a", 0.0, fade_duration)
	await t2.finished

	GameState.time_freeze = was_frozen
