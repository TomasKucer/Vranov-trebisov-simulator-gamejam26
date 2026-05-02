extends Control

# ------------------------------------ USAGE ------------------------------------

## Small popup that slides in from the right when an achievement is unlocked.
## Instanced by AchievementManager — one instance per unlock, queue_free on hide.

# ------------------------------------ ONREADY ------------------------------------

@onready var title_label: Label = $Panel/VBox/Title
@onready var desc_label: Label = $Panel/VBox/Description
@onready var anim: AnimationPlayer = $AnimationPlayer

# ------------------------------------ FUNCTIONS ------------------------------------

func show_achievement(ach: Achievement) -> void:
	if ach == null:
		queue_free()
		return
	if title_label:
		title_label.text = "🏆 " + ach.title
	if desc_label:
		desc_label.text = ach.description
	if anim and anim.has_animation("show"):
		anim.play("show")
		await anim.animation_finished
	else:
		# Fallback: just wait
		await get_tree().create_timer(3.0).timeout
	queue_free()
