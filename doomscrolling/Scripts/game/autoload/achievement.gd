extends Resource
class_name Achievement

# ------------------------------------ USAGE ------------------------------------

## One achievement definition. Held in a dictionary inside AchievementManager.

# ------------------------------------ EXPORTS ------------------------------------

@export var id : String = ""
@export var title : String = ""
@export var description : String = ""
@export var target_progress : int = 1
@export var current_progress : int = 0
@export var unlocked : bool = false
@export var hidden : bool = false
