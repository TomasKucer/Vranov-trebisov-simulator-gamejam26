extends Resource
class_name PlayerStats

# ------------------------------------ READ ME ------------------------------------

## SCRIPT: player_stats.gd
## AUTHOR: Kikop777
## All rights reserved. 
## You may NOT copy, modify, or distribute this file without permission.

# ------------------------------------ SIGNALS ------------------------------------

signal health_changed(current_health: float)
signal stamina_changed(current_stamina: float)
signal took_damage(amount: float)
signal died()
signal money_earned(amount: float, total: float)

# ------------------------------------ VAR / CONST ------------------------------------

# Basics
var player : CharacterBody3D
var _current_health : float = 100.0
var current_health : float : get = _get_current_health, set = _set_current_health
var _current_stamina : float = 100.0
var current_stamina : float : get = _get_current_stamina, set = _set_current_stamina
var max_health : float = 100.0
var max_stamina : float = 100.0

# Inventory
var money : float = 0.0
var phones : int = 1

#region ------------------------------------ GETS / SETS ------------------------------------

func _get_current_health() -> float:
	return _current_health
func _get_current_stamina() -> float:
	return _current_stamina

func _set_current_health(v: float) -> void:
	if _current_health == v: return
	_current_health = v
	health_changed.emit(_current_health)
func _set_current_stamina(v: float) -> void:
	v = clamp(v, 0.0, max_stamina)
	if _current_stamina == v: return
	_current_stamina = v
	stamina_changed.emit(_current_stamina)
#endregion

# ------------------------------------ FUNCTIONS ------------------------------------

## Default multiplier: 1.0
func earn_money(value: float, multiplier: float = 1.0) -> void:
	var earned : float = value * multiplier
	money += earned
	money_earned.emit(earned, money)
	print("MONEY: ", money)

# Health Operations
func heal(value: float) -> void:
	if current_health + value >= max_health:
		current_health = max_health
		return
	current_health += value

func take_damage(damage: float) -> void:
	if damage <= 0: return
	took_damage.emit(damage)
	if current_health - damage <= 0:
		current_health = 0
		print("DEATH")
		died.emit()
		return
	current_health -= damage
