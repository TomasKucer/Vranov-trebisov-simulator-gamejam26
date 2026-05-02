extends CharacterBody3D

# ------------------------------------ READ ME ------------------------------------

## SCRIPT: player_controller.gd
## DISCLAIMER: This code is based on a CC0 code I did NOT create. Credits are below.
## CREDITS: Majikayo Games -> https://www.youtube.com/watch?v=ZJr2qUrzEqg&list=PLbuK0gG93AsHID1DDD1nt4YHcdOmJvWW1

## Modified and extended by Kikop777.
## My additions are (c) 2025-present Kikop777. All rights reserved. 
## You may freely use the original CC0 parts.
## You may NOT use my changes without permission.

# ------------------------------------ SIGNALS ------------------------------------

signal toggle_inventory()
signal toggle_menu()

# ------------------------------------ EXPORTS ------------------------------------

# Player sensitivity settings
@export var look_sensitivity : float = 0.006
@export var controller_look_sensitivity : float = 0.05
@export var camera_acceleration : float = 8.0 # higher = faster snapping (DEFAULT: 10.0)

# Jump settings
@export var jump_velocity : float = 6.0
@export var auto_bhop : bool = true

# Ground movement settings
@export var walk_speed : float = 3.3 # Video: 7.0, Alpha: 3.5
@export var sprint_speed : float = 5.1 # Video: 8.5, Alpha: 6.0
@export var ground_accel : float = 28.0 # Video: 14.0
@export var ground_decel : float = 5.0 # Video: 10.0
@export var ground_friction : float = 6.0 # Video: 6.0

# Air movement settings. Need to tweak these to get the feeling dialed in. Don't need high numbers since no jumping...
@export var air_cap : float = 0.5 # Video: 0.85
@export var air_accel : float = 60.0 # Video: 800.0
@export var air_move_speed : float = 5.0 # Video: 500.0

# Swim settings
@export var swim_up_speed : float = 10.0

# Climb settings
@export var climb_speed : float = 7.0

# Player Stats
@export var stats : PlayerStats #= PlayerStats.new() # Either this or "Local to Scene" setting in .tres
@export var sprint_drain_rate : float = 15.0
@export var sprint_regen_idle : float = 15.0
@export var sprint_regen_moving : float = 5.0
@export var sprint_regen_delay : float = 3.0

# Sounds
@export var heavy_breath_sound : AudioStream
@export var gas_mask_sound : AudioStream

# ------------------------------------ ONREADY ------------------------------------

# Insides
@onready var effect_manager : EffectManager = $EffectManager
@onready var collision_shape : CollisionShape3D = $CollisionShape3D
@onready var drop_point : Node3D = $DropPoint
@onready var head : Node3D = $HeadOriginalPosition/Head
@onready var camera_smooth : Node3D = $HeadOriginalPosition/Head/CameraSmooth
@onready var camera : Camera3D = $HeadOriginalPosition/Head/CameraSmooth/Camera3D
@onready var interact_shapecast : ShapeCast3D = $HeadOriginalPosition/Head/CameraSmooth/Camera3D/InteractShapeCast3D
@onready var bullet_raycast : RayCast3D = $HeadOriginalPosition/Head/CameraSmooth/Camera3D/BulletRayCast3D
@onready var shotgun_raycasts : Node3D = $HeadOriginalPosition/Head/CameraSmooth/Camera3D/ShotgunRayCasts
@onready var flashlight_yaw_pivot : Node3D = $FlashlightYawPivot
@onready var flashlight_light : SpotLight3D = $FlashlightYawPivot/FlashlightLight
@onready var flashlight_ambience: OmniLight3D = $FlashlightYawPivot/FlashlightAmbience
@onready var stairs_ahead_raycast : RayCast3D = $StairsAheadRayCast3D
@onready var stairs_below_raycast : RayCast3D = $StairsBelowRayCast3D
@onready var death_ray_cast_3d: RayCast3D = $DeathRayCast3D
@onready var player_hud: Control = $PlayerHUD

# Animation settings
@onready var animation_tree : AnimationTree = $"WorldModel/desert droid container/AnimationTree" # WATCH OUT FOR THE PATH !!
@onready var state_machine_playback : AnimationNodeStateMachinePlayback = $"WorldModel/desert droid container/AnimationTree".get("parameters/playback")  # WATCH OUT FOR THE PATH !!

# Crouch settings
@onready var _original_capsule_height = $CollisionShape3D.shape.height

# Audio settings
@onready var ambience_player : AudioStreamPlayer = $HeadOriginalPosition/Head/CameraSmooth/AmbiencePlayer
@onready var eerie_player : AudioStreamPlayer = $HeadOriginalPosition/Head/CameraSmooth/EeriePlayer
@onready var heartbeat_player : AudioStreamPlayer = $HeadOriginalPosition/Head/CameraSmooth/HeartbeatPlayer
@onready var breathing_player : AudioStreamPlayer = $HeadOriginalPosition/Head/CameraSmooth/BreathingPlayer
@onready var footstep_audio_3d: AudioStreamPlayer3D = $FootstepAudio3D
@onready var effect_audio_pool : Node = $HeadOriginalPosition/Head/CameraSmooth/EffectAudioPool

# ------------------------------------ VAR / CONST ------------------------------------

# Effect audio
var effect_players : Array[AudioStreamPlayer] = []
var effect_audio_states := {} # effect_id -> state

# Player settings
var sensitivity_h : float = 1.0
var sensitivity_v : float = 1.0
var controller_sensitivity_h : float = 1.0
var controller_sensitivity_v : float = 1.0
var invert_y : bool = false
var using_controller : bool = false
var shift_started : bool = false

# Camera settings
var current_yaw : float = 0.0
var current_pitch : float = 0.0
var flashlight_yaw : float = 0.0
var flashlight_yaw_offset : float = 0.0
var flashlight_pitch : float = 0.0

# Basics
var inventory : PlayerInventory
var wish_dir := Vector3.ZERO
var sprint_regen_cooldown : float = 0.0
var stop_input : bool = false
var death_velocity : Vector3 = Vector3.ZERO

# Crouch settings
var is_crouched : bool = false
const CROUCH_TRANSLATE : float = 0.7
const CROUCH_JUMP_ADD : float = CROUCH_TRANSLATE * 0.9

# NoClip settings
var cam_aligned_wish_dir := Vector3.ZERO
var noclip_speed_mult : float = 3.0
var noclip : bool = false

# Stair settings
var _snapped_to_stairs_last_frame : bool = false
var _last_frame_was_on_floor : float = -INF
const MAX_STEP_HEIGHT : float = 0.5

# Headbob settings
var headbob_time : float = 0.0
const HEADBOB_MOVE_AMOUNT : float = 0.03 # Video: 0.06
const HEADBOB_FREQUENCY : float = 4.0 # Video: 2.4

# Player camera settings
const VIEW_MODEL_LAYER : int = 9
const WORLD_MODEL_LAYER : int = 2

# Recoil settings
var target_recoil := Vector2.ZERO
var current_recoil := Vector2.ZERO
const RECOIL_APPLY_SPEED : float = 10.0
const RECOIL_RECOVER_SPEED : float = 7.0

# Effect settings
var speed_multiplier : float = 1.0
var sprint_regen_multiplier : float = 1.0
var recoil_multiplier : float = 1.0

# Footsteps
var footsteps_can_play : bool = true
var footsteps_landed

# ------------------------------------ LIFECYCLE ------------------------------------

# Called when the node enters the scene tree for the first time. (V1, V11)
func _ready():
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	update_view_and_world_model_masks()
	_update_settings()
	effect_manager.effect_applied.connect(_update_effect_values)
	effect_manager.effect_removed.connect(_update_effect_values)
	LocalSettingsManager.settings_updated.connect(_update_settings)
	GameState.shift_action.connect(_shift_action)
	AudioManager.send_ambience.connect(play_ambience)
	GameState.overtime_started.connect(_overtime_action)
	GameState.reputation_action.connect(_reputation_action)
	
	current_yaw = rotation.y
	current_pitch = camera.rotation.x
	flashlight_yaw = rotation.y
	flashlight_yaw_offset = 0.0
	flashlight_pitch = camera.rotation.x
	
	for child in effect_audio_pool.get_children():
		if child is AudioStreamPlayer:
			effect_players.append(child)

# Called every frame. 'delta' is the elapsed time since the previous frame. (V1, V7, V10, V15, CUSTOM)
var last_hovered_component : InteractableComponent = null
func _process(delta: float):
	if stop_input: return
	
	# ---------- Interaction ----------
	_handle_controller_look_input(delta)
	var hovered_component : InteractableComponent = get_interactable_component_at_shapecast()
	
	# If hovered component changed since last frame
	if hovered_component != last_hovered_component:
		# Hide previous outline
		if last_hovered_component and last_hovered_component.has_node("InteractOutline") and last_hovered_component.can_interact:
			last_hovered_component.get_node("InteractOutline").visible = false
		elif last_hovered_component and last_hovered_component.can_interact:
			for mesh in last_hovered_component.meshes:
				mesh.set_surface_override_material(0, null)
		
		# Show new outline
		if hovered_component and hovered_component.has_node("InteractOutline") and hovered_component.can_interact:
			hovered_component.get_node("InteractOutline").visible = true
		elif hovered_component and hovered_component.can_interact:
			var mat : StandardMaterial3D
			for mesh in hovered_component.meshes:
				if mesh != null:
					mat = mesh.get_active_material(0)
					if mat != null:
						var unique := mat.duplicate() as StandardMaterial3D
						unique.stencil_mode = BaseMaterial3D.STENCIL_MODE_OUTLINE
						unique.stencil_color = hovered_component.outline_color
						unique.stencil_outline_thickness = hovered_component.outline_size
						mesh.set_surface_override_material(0, unique)
		
		last_hovered_component = hovered_component
	
	# Handle hover and interaction
	if hovered_component:
		hovered_component.hover_cursor(self)
		if Input.is_action_just_pressed("interact"):
			hovered_component.interact_with(self)
	
	# ---------- Camera & body follow flashlight (lag) ----------
	flashlight_yaw = current_yaw + flashlight_yaw_offset
	
	var previous_yaw := current_yaw
	current_yaw = lerp_angle(current_yaw, flashlight_yaw, camera_acceleration * delta)
	current_pitch = lerp_angle(current_pitch, flashlight_pitch, camera_acceleration * delta)
	
	rotation.y = current_yaw
	camera.rotation.x = current_pitch
	var max_offset := deg_to_rad(40.0)
	flashlight_yaw_offset = clamp(flashlight_yaw_offset, -max_offset, max_offset)

	# Flashlight yaw leads (instant)
	var yaw_delta := wrapf(current_yaw - previous_yaw, -PI, PI)
	flashlight_yaw_offset -= yaw_delta
	flashlight_yaw_pivot.rotation.y = flashlight_yaw_offset
	
	# Flashlight pitch (instant)
	flashlight_light.rotation.x = flashlight_pitch
	
	# ---------- Footsteps ----------
	if not footsteps_landed and is_on_floor(): # Landed
		footstep_audio_3d.play()
	elif footsteps_landed and not is_on_floor(): # Jump
		footstep_audio_3d.play()
	footsteps_landed = is_on_floor()
	
	# ---------- Effect Audio ---------
	var current_time = Time.get_ticks_msec() / 1000.0
	for effect_id in effect_audio_states:
		var state = effect_audio_states[effect_id]
		var player : AudioStreamPlayer = state.player
		var data : EffectData = state.data
		
		if player == null:
			continue
		
		# If not repeating → play once
		if not data.sound_repeats:
			if not player.playing:
				player.stream = data.sounds
				player.play()
				state.player = null # free it after play
			continue
		
		# Repeating with delay
		if current_time >= state.next_play_time and not player.playing:
			player.stream = data.sounds
			player.play()
			
			var delay = data.tick_interval
			state.next_play_time = current_time + delay
	
	# ---------- Functions ----------
	update_recoil(delta)
	handle_stamina(delta)
	update_animations()

# Mouse follower for player turning (V1, V2, CUSTOM)
func _unhandled_input(event: InputEvent):
	if event is InputEventMouseMotion:
		using_controller = false
		
		flashlight_yaw_offset -= event.relative.x * look_sensitivity * sensitivity_h
		flashlight_pitch -= event.relative.y * look_sensitivity * sensitivity_v * (-1 if invert_y else 1)
		
		flashlight_pitch = clamp(flashlight_pitch, deg_to_rad(-90), deg_to_rad(90))
		pass
	
	if event is InputEventMouseButton and event.is_pressed():
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			noclip_speed_mult = min(100.0, noclip_speed_mult * 1.1)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			noclip_speed_mult = max(0.1, noclip_speed_mult * 0.9)
	
	if Input.is_action_just_pressed("inventory"):
		if shift_started:
			toggle_inventory.emit()
	if Input.is_action_just_pressed("pause"):
		toggle_menu.emit()

# Physics handler (V1, V2, V3, V4, V5, V6, V8)
func _physics_process(delta: float):
	if stop_input: return
	if is_on_floor(): _last_frame_was_on_floor = Engine.get_physics_frames()
	
	var input_dir = Input.get_vector("left", "right", "up", "down").normalized()
	#Depending on which way you have character facing, you may have to negate the input directions
	wish_dir = self.global_transform.basis * Vector3(input_dir.x, 0., input_dir.y)
	cam_aligned_wish_dir = camera.global_transform.basis * Vector3(input_dir.x, 0., input_dir.y)
	
	_handle_crouch(delta)
	
	if not _handle_noclip(delta) and not _handle_ladder_physics(delta):
		if not _handle_water_physics(delta):
			if is_on_floor() or _snapped_to_stairs_last_frame:
				# Jump mechanics (OFF BY DEFAULT)
				#if Input.is_action_just_pressed("jump") or (auto_bhop and Input.is_action_pressed("jump")):
					#self.velocity.y = jump_velocity
				_handle_ground_physics(delta)
			else:
				_handle_air_physics(delta)
		
		if not _snap_up_stairs_check(delta):
			# Because _snap_up_stairs_check moves the body manually, don't call move_and_slide
			# This should be fine since we ensure with the body_test_motion that it doesn't
			#  collide with anything except the stairs it's moving up to.
			_push_away_rigid_bodies() # Call before move_and_slide()
			move_and_slide()
			_snap_down_to_stairs_check()
	
	_slide_camera_smooth_back_to_origin(delta)

# ------------------------------------ FUNCTIONS ------------------------------------

func player_death(cause: String) -> void:
	animation_tree.active = false
	stop_input = true
	player_hud.stop_input = true
	effect_manager.remove_effects_by_source("death")
	#player_hud.blur_panel.hide()
	Engine.time_scale = 0.2
	
	# Normalize movement direction (ignore Y)
	death_velocity = velocity
	
	camera.set_as_top_level(true)
	_saved_camera_global_pos = null
	
	var move_dir = death_velocity
	move_dir.y = 0
	move_dir = move_dir.normalized()
	
	var local_dir = camera.global_transform.basis.inverse() * move_dir
	
	var tilt_x = 30 + abs(local_dir.z) * 20
	var tilt_z = -local_dir.x * 45
	tilt_z += randf_range(-65, -35) if randi_range(0, 1) == 0 else randf_range(35, 65)
	
	var tween = create_tween()

	# --- MAIN FALL ---
	tween.tween_property(camera, "rotation_degrees:x", tilt_x, 0.9)\
		.set_trans(Tween.TRANS_QUAD)\
		.set_ease(Tween.EASE_OUT)

	tween.parallel().tween_property(camera, "rotation_degrees:z", tilt_z, 0.9)
	tween.parallel().tween_property(camera, "position:y", camera.position.y - 1.4, 0.9)
	var fall_distance = 2.5
	
	# Raycast collision monitoring
	death_ray_cast_3d.global_position = camera.global_position
	death_ray_cast_3d.target_position = move_dir * fall_distance
	death_ray_cast_3d.force_raycast_update()
	
	var final_distance = fall_distance
	if death_ray_cast_3d.is_colliding():
		var hit_point = death_ray_cast_3d.get_collision_point()
		final_distance = camera.global_position.distance_to(hit_point) - 0.2
	
	# Computing fall
	var target_pos = camera.global_position
	if move_dir.length() < 0.1:
		local_dir = Vector3.ZERO
	target_pos += move_dir * final_distance
	target_pos.y -= 1.4
	tween.parallel().tween_property(camera, "global_position", target_pos, 0.9)
	
	# --- HEAD BOUNCE (after fall) ---
	tween.tween_property(camera, "position:y", camera.position.y - 1.2, 0.1)\
		.set_trans(Tween.TRANS_SINE)\
		.set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(camera, "rotation_degrees:x", 5, 0.3)
	tween.parallel().tween_property(camera, "rotation_degrees:z", 295 if tilt_z > 0 else -295, 0.3)
	tween.tween_property(camera, "position:y", camera.position.y - 1.4, 0.1)\
		.set_trans(Tween.TRANS_SINE)\
		.set_ease(Tween.EASE_IN)
	
	# GRAYSCALE FADE (real-time, smooth)
	player_hud.blur_panel.show()
	var mat = player_hud.blur_panel.material
	
	var effect_tween = create_tween()
	effect_tween.set_ignore_time_scale(true)
	
	# Blur
	effect_tween.parallel().tween_method(
		func(v): mat.set_shader_parameter("blur_strength", v),
		0.0, 1.0, 2.0
	)
	
	# Grayscale
	effect_tween.parallel().tween_method(
		func(v): mat.set_shader_parameter("desaturate", v),
		0.0, 1.0, 2.5
	)
	player_hud.darkness_panel.show()
	player_hud.darkness_animation_player.speed_scale = 0.3
	player_hud.darkness_animation_player.play("fade_in")
	
	# WAIT (scaled time)
	await get_tree().create_timer(3.0 * Engine.time_scale).timeout
	tween.set_ignore_time_scale(true)
	effect_tween.set_ignore_time_scale(true)
	Engine.time_scale = 1.0
	
	player_hud.blink_panel.show()
	player_hud.blink_animation_player.speed_scale = 0.025
	player_hud.blink_animation_player.play("fade_in")
	await get_tree().create_timer(6.0).timeout
	player_hud.setup_death_menu(cause, GameState.world_settings.current_day, stats.reputation, 0)

func play_ambience(audio: AudioStream) -> void:
	if not ambience_player.playing:
		ambience_player.stream = audio
		ambience_player.play()
	else:
		eerie_player.stream = audio
		eerie_player.play()

# Actions
func _reputation_action(value: int) -> void:
	stats.handle_reputation(value)

func _shift_action(state: bool) -> void:
	shift_started = state

func _overtime_action(exhausted: bool) -> void:
	if exhausted:
		effect_manager.apply_effect_by_id("exhausted")
	else:
		effect_manager.apply_effect_by_id("tired")

# Settings updater
func _update_settings() -> void:
	sensitivity_h = LocalSettingsManager.data.sensitivity_h
	sensitivity_v = LocalSettingsManager.data.sensitivity_v
	controller_sensitivity_h = LocalSettingsManager.data.controller_sensitivity_h
	controller_sensitivity_v = LocalSettingsManager.data.controller_sensitivity_v
	invert_y = LocalSettingsManager.data.invert_y
		
	camera.attributes.set("frustum_local_length", LocalSettingsManager.data.fov)
	camera.attributes.set("far", LocalSettingsManager.data.render_distance * 200)

# Effect updating
func _create_effect_audio_state(effect_data: EffectData) -> Dictionary:
	return {
		"player": null,
		"next_play_time": 0.0,
		"data": effect_data
	}

func _get_free_effect_player() -> AudioStreamPlayer:
	for player in effect_players:
		if not player.playing:
			return player
	return null # no free player

func _update_effect_values(_effect_id: String) -> void:
	# Reset multipliers
	speed_multiplier = 1.0 # Default
	sprint_regen_multiplier = 1.0 # Default
	recoil_multiplier = 1.0 # Default
	stats.max_stamina = 100.0 # Default
	
	# Loop through dictionary values
	for effect_id in effect_manager.active_effects:
		var effect = effect_manager.active_effects[effect_id]
		var effect_data : EffectData = effect.data
		
		# Apply audio
		if effect_data.sounds != null:
			if not effect_audio_states.has(effect_data.id):
				var state = _create_effect_audio_state(effect_data)
				effect_audio_states[effect_data.id] = state
				
				var player = _get_free_effect_player()
				if player:
					state.player = player
		
		# Apply multipliers
		speed_multiplier *= effect_data.speed_multiplier
		sprint_regen_multiplier *= effect_data.stamina_regen_multiplier
		recoil_multiplier *= effect_data.recoil_multiplier
		
		# Apply max stats
		stats.max_stamina *= effect_data.stamina_max_multiplier
	
	# Remove old states
	for effect_id in effect_audio_states.keys():
		if not effect_manager.active_effects.has(effect_id):
			var state = effect_audio_states[effect_id]
			if state.player:
				state.player.stop()
			effect_audio_states.erase(effect_id)

# Stamina handling
func handle_stamina(delta: float) -> void:
	var is_sprinting : bool = Input.is_action_pressed("sprint")
	var is_moving : bool = velocity.length() > 0.1
	if is_sprinting:
		# Drain stamina
		stats.current_stamina -= sprint_drain_rate * delta
		stats.current_stamina = max(stats.current_stamina, 0.0) # Clamp to 0
		sprint_regen_cooldown = sprint_regen_delay
	else:
		if stats.current_stamina <= 0:
			if sprint_regen_cooldown > 0:
				sprint_regen_cooldown -= delta
			else:
				stats.current_stamina += sprint_regen_moving * delta * sprint_regen_multiplier
		else:
			if sprint_regen_cooldown - 2.5 > 0:
				sprint_regen_cooldown -= delta
			else:
				var regen_rate = sprint_regen_moving if is_moving else sprint_regen_idle
				stats.current_stamina += regen_rate * delta * sprint_regen_multiplier
				stats.current_stamina = min(stats.current_stamina, stats.max_stamina)

# Sprint / Walk decider (V1, V4)
func get_move_speed() -> float:
	if stats.current_stamina == 0.0:
		return walk_speed * 0.65 * speed_multiplier
	elif is_crouched:
		return walk_speed * 0.8 * speed_multiplier # MODIFY LATER
	return sprint_speed * speed_multiplier if Input.is_action_pressed("sprint") else walk_speed * speed_multiplier

# Setting up the player camera (V11)
func update_view_and_world_model_masks():
	for child in $WorldModel.find_children("*", "VisualInstance3D", true, false):
		child.set_layer_mask_value(1, false)
		child.set_layer_mask_value(WORLD_MODEL_LAYER, true)
	for child in $HeadOriginalPosition/Head/CameraSmooth/Camera3D/ViewModel.find_children("*", "VisualInstance3D", true, false):
		child.set_layer_mask_value(1, false)
		child.set_layer_mask_value(VIEW_MODEL_LAYER, true)
		if child is GeometryInstance3D:
			child.cast_shadow = false
	$HeadOriginalPosition/Head/CameraSmooth/Camera3D.set_cull_mask_value(WORLD_MODEL_LAYER, false)

# Recoil Mechanics (V15)
func add_recoil(pitch: float, yaw: float) -> void:
	target_recoil.x += pitch
	target_recoil.y += yaw

# Get recoil (V15)
func get_current_recoil() -> Vector2:
	return current_recoil * recoil_multiplier * 2

# Recoil Updating (V15)
func update_recoil(delta: float) -> void:
	# Slowly move target recoil back to 0,0
	target_recoil = target_recoil.lerp(Vector2.ZERO, RECOIL_RECOVER_SPEED * delta)
	
	# Slowly move current recoil to the target recoil
	var prev_recoil = current_recoil
	current_recoil = current_recoil.lerp(target_recoil, RECOIL_APPLY_SPEED * delta)
	var recoil_difference = current_recoil - prev_recoil
	
	# Rotate player/camera to the current recoil
	#rotate_y(recoil_difference.y)
	#camera.rotate_x(recoil_difference.x)
	flashlight_yaw += recoil_difference.y
	flashlight_pitch += recoil_difference.x
	flashlight_pitch = clamp(flashlight_pitch, deg_to_rad(-90), deg_to_rad(90))
	
	camera.rotation.x = clamp(camera.rotation.x, deg_to_rad(-90), deg_to_rad(90))

# Headbobing (V1) - Custom edit
func _headbob_effect(delta: float):
	headbob_time += delta * (self.velocity.length() / 1.3) if Input.is_action_pressed("sprint") else delta * self.velocity.length()
	
	var headbob_y = sin(headbob_time * HEADBOB_FREQUENCY) * HEADBOB_MOVE_AMOUNT
	
	# Apply offset to camera
	camera.transform.origin = Vector3(
		cos(headbob_time * HEADBOB_FREQUENCY * 0.5) * HEADBOB_MOVE_AMOUNT,
		headbob_y,
		0
	)
	
	var footstep_threshold = -HEADBOB_MOVE_AMOUNT + 0.002
	if headbob_y > footstep_threshold:
		footsteps_can_play = true
	elif headbob_y < footstep_threshold and footsteps_can_play:
		footsteps_can_play = false
		footstep_audio_3d.play()

# Controller follower for player turning (V1)
var _cur_controller_look = Vector2()
func _handle_controller_look_input(delta: float):
	var target_look = Input.get_vector("look_left", "look_right", "look_down", "look_up").normalized()
	
	if target_look.length() > 0.01:
		using_controller = true  # mark as controller
	
	if using_controller:
		if target_look.length() < _cur_controller_look.length():
			_cur_controller_look = target_look
		else:
			_cur_controller_look = _cur_controller_look.lerp(target_look, 5.0*delta)
		
		#rotate_y(-_cur_controller_look.x * controller_look_sensitivity * controller_sensitivity_h) # turn left and right
		#camera.rotate_x(_cur_controller_look.y * controller_look_sensitivity * controller_sensitivity_v * (-1 if invert_y else 1)) # look up and down
		flashlight_yaw -= _cur_controller_look.x * controller_look_sensitivity * controller_sensitivity_h
		flashlight_pitch += _cur_controller_look.y * controller_look_sensitivity * controller_sensitivity_v * (-1 if invert_y else 1)
		
		flashlight_pitch = clamp(flashlight_pitch, deg_to_rad(-90), deg_to_rad(90))
		
		camera.rotation.x = clamp(camera.rotation.x, deg_to_rad(-90), deg_to_rad(90))

# Animation Mechanics (V10)
func update_animations():
	if noclip or (not is_on_floor() and not _snapped_to_stairs_last_frame):
		if is_crouched:
			state_machine_playback.travel("MidJumpCrouch")
		else:
			state_machine_playback.travel("MidJump")
		return
	
	var rel_vel = self.global_basis.inverse() * ((self.velocity * Vector3(1,0,1)) / get_move_speed())
	var rel_vel_xz = Vector2(rel_vel.x, -rel_vel.z)
	
	if is_crouched:
		state_machine_playback.travel("CrouchBlendSpace2D")
		animation_tree.set("parameters/CrouchBlendSpace2D/blend_position", rel_vel_xz)
	elif Input.is_action_pressed("sprint"):
		state_machine_playback.travel("RunBlendSpace2D")
		animation_tree.set("parameters/RunBlendSpace2D/blend_position", rel_vel_xz)
	else:
		state_machine_playback.travel("WalkBlendSpace2D")
		animation_tree.set("parameters/WalkBlendSpace2D/blend_position", rel_vel_xz)

# Interaction mechanics (V7)
func get_interactable_component_at_shapecast() -> InteractableComponent:
	var shape_cast : ShapeCast3D = interact_shapecast
	if not shape_cast.is_colliding():
		return null

	for i in range(shape_cast.get_collision_count()):
		var collider = shape_cast.get_collider(i)

		# Skip the player or invalid colliders
		if collider == self:
			continue

		if collider is Node:
			var component = collider.find_child("InteractableComponent", true, false)
			if component is InteractableComponent:
				return component
	return null

func _get_global_position() -> Vector3:
	#var direction = -%Camera3D.global_transform.basis.z
	return drop_point.global_position #+ direction

# Camera smoothing for stairs mechanisms (V3)
var _saved_camera_global_pos = null
func _save_camera_pos_for_smoothing():
	if _saved_camera_global_pos == null:
		_saved_camera_global_pos = camera_smooth.global_position
func _slide_camera_smooth_back_to_origin(delta):
	if _saved_camera_global_pos == null: return
	camera_smooth.global_position.y = _saved_camera_global_pos.y
	camera_smooth.position.y = clampf(camera_smooth.position.y, -0.7, 0.7) # Clamp incase teleported
	var move_amount = max(self.velocity.length() * delta, walk_speed/2 * delta)
	camera_smooth.position.y = move_toward(camera_smooth.position.y, 0.0, move_amount)
	_saved_camera_global_pos = camera_smooth.global_position
	if camera_smooth.position.y == 0:
		_saved_camera_global_pos = null # Stop smoothing camera

# Push physics mechanics (V6)
func _push_away_rigid_bodies():
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		if c.get_collider() is RigidBody3D:
			var push_dir = -c.get_normal()
			# How much velocity the object needs to increase to match player velocity in the push direction
			var velocity_diff_in_push_dir = self.velocity.dot(push_dir) - c.get_collider().linear_velocity.dot(push_dir)
			# Only count velocity towards push dir, away from character
			velocity_diff_in_push_dir = max(0.,velocity_diff_in_push_dir)
			# Objects with more mass than us should be harder to push. But doesn't really make sense to push faster than we are going
			const MY_APPROX_MASS_KG = 80.0
			var mass_ratio = min (1., MY_APPROX_MASS_KG / c.get_collider().mass)
			# Don't push objects from above/below
			push_dir.y = 0
			# 5.0 is magic number, adjust to your needs
			var push_force = mass_ratio * 5.0
			c.get_collider().apply_impulse(push_dir * velocity_diff_in_push_dir * push_force, c.get_position() - c.get_collider().global_position)

# Stair down mechanics (V3)
func _snap_down_to_stairs_check() -> void:
	var did_snap := false
	var _floor_below : bool = stairs_below_raycast.is_colliding() and not is_surface_too_steep(stairs_below_raycast.get_collision_normal())
	var was_on_floor_last_frame = Engine.get_physics_frames() - _last_frame_was_on_floor == 1
	if not is_on_floor() and velocity.y <= 0 and (was_on_floor_last_frame or _snapped_to_stairs_last_frame):
		var body_test_result = PhysicsTestMotionResult3D.new()
		if _run_body_test_motion(self.global_transform, Vector3(0,-MAX_STEP_HEIGHT,0), body_test_result):
			_save_camera_pos_for_smoothing()
			var translate_y = body_test_result.get_travel().y
			self.position.y += translate_y
			apply_floor_snap()
			did_snap = true
	_snapped_to_stairs_last_frame = did_snap

# Stair up mechanics (V3)
func _snap_up_stairs_check(delta: float) -> bool:
	if not is_on_floor() and not _snapped_to_stairs_last_frame: return false
	var expected_move_motion = self.velocity * Vector3(1,0,1) * delta
	var step_pos_with_clearance = self.global_transform.translated(expected_move_motion + Vector3(0, MAX_STEP_HEIGHT * 2, 0))
	# Run a body_test_motion slightly above the pos we expect to move to, towards the floor.
	# We give some clearance above to ensure there's ample room for the player.
	# If it hits a step <= MAX_STEP_HEIGHT, we can teleport the player on top of the step
	#  along with their intended motion forward.
	var down_check_result = PhysicsTestMotionResult3D.new()
	if (_run_body_test_motion(step_pos_with_clearance, Vector3(0,-MAX_STEP_HEIGHT*2,0), down_check_result)
	and (down_check_result.get_collider().is_class("StaticBody3D") or down_check_result.get_collider().is_class("CSGShape3D"))):
		var step_height = ((step_pos_with_clearance.origin + down_check_result.get_travel()) - self.global_position).y
		# Note I put the step_height <= 0.01 in just because I noticed it prevented some physics glitchiness
		# 0.02 was found with trial and error. Too much sometimes get stuck on the stairs. Too little and can jitter if running into a ceiling.
		# The normal character controller (both jolt & default) seems to be able to handles steps up of 0.1 anyway.
		if step_height > MAX_STEP_HEIGHT or step_height <= 0.01 or (down_check_result.get_collision_point() - self.global_position).y > MAX_STEP_HEIGHT: return false
		stairs_ahead_raycast.global_position = down_check_result.get_collision_point() + Vector3(0,MAX_STEP_HEIGHT,0) + expected_move_motion.normalized() * 0.1
		stairs_ahead_raycast.force_raycast_update()
		if stairs_ahead_raycast.is_colliding() and not is_surface_too_steep(stairs_ahead_raycast.get_collision_normal()):
			_save_camera_pos_for_smoothing()
			self.global_position = step_pos_with_clearance.origin + down_check_result.get_travel()
			apply_floor_snap()
			_snapped_to_stairs_last_frame = true
			return true
	return false

# Ladder mechanics (V8)
var _cur_ladder_climbing : Area3D = null
func _handle_ladder_physics(_delta: float) -> bool:
	# Keep track of whether already on ladder. If not already, check if overlapping a ladder area3d.
	var was_climbing_ladder := _cur_ladder_climbing and _cur_ladder_climbing.overlaps_body(self)
	if not was_climbing_ladder:
		_cur_ladder_climbing = null
		for ladder in get_tree().get_nodes_in_group("ladder_area3d"):
			if ladder.overlaps_body(self):
				_cur_ladder_climbing = ladder
				break
	if _cur_ladder_climbing == null:
		return false
	
	# Set up variables. Most of this is going to be dependent on the player's relative position/velocity/input to the ladder.
	var ladder_gtransform : Transform3D = _cur_ladder_climbing.global_transform
	var pos_rel_to_ladder := ladder_gtransform.affine_inverse() * self.global_position
	
	var forward_move := Input.get_action_strength("up") - Input.get_action_strength("down")
	var side_move := Input.get_action_strength("right") - Input.get_action_strength("left")
	var ladder_forward_move = ladder_gtransform.affine_inverse().basis * camera.global_transform.basis * Vector3(0, 0, -forward_move)
	var ladder_side_move = ladder_gtransform.affine_inverse().basis * camera.global_transform.basis * Vector3(side_move, 0, 0)
	
	# Strafe velocity is simple. Just take x component rel to ladder of both
	var ladder_strafe_vel : float = climb_speed * (ladder_side_move.x + ladder_forward_move.x)
	# For climb velocity, there are a few things to take into account:
	# If strafing directly into the ladder, go up, if strafing away, go down
	var ladder_climb_vel : float = climb_speed * -ladder_side_move.z
	# When pressing forward & facing the ladder, the player likely wants to move up. Vice versa with down.
	# So we will bias the direction (up/down) towards where we are looking by 45 degrees to give a greater margin for up/down detect.
	#var cam_forward_amount : float = %Camera3D.basis.z.dot(_cur_ladder_climbing.basis.z) # WATCH OUT! - Can break the camera
	var up_wish := Vector3.UP.rotated(Vector3(1,0,0), deg_to_rad(-45)).dot(ladder_forward_move)
	ladder_climb_vel += climb_speed * up_wish
	
	# Only begin climbing ladders when moving towards them & prevent sticking to top of ladder when dismounting
	# Trying to best match the player's intention when climbing on ladder
	var should_dismount = false
	if not was_climbing_ladder:
		var mounting_from_top = pos_rel_to_ladder.y > _cur_ladder_climbing.get_node("TopOfLadder").position.y
		if mounting_from_top:
			# They could be trying to get on from the top of the ladder, or trying to leave the ladder.
			if ladder_climb_vel > 0: should_dismount = true
		else:
			# If not mounting from top, they are either falling or on floor.
			# In which case, only stick to ladder if intentionally moving towards
			if (ladder_gtransform.affine_inverse().basis * wish_dir).z >= 0: should_dismount = true
		# Only stick to ladder if very close. Helps make it easier to get off top & prevents camera jitter
		if abs(pos_rel_to_ladder.z) > 0.1: should_dismount = true
	
	# Let player step off onto floor
	if is_on_floor() and ladder_climb_vel <= 0: should_dismount = true
	
	if should_dismount:
		_cur_ladder_climbing = null
		return false
	
	# Allow jump off ladder mid climb
	if was_climbing_ladder and Input.is_action_just_pressed("jump"):
		self.velocity = _cur_ladder_climbing.global_transform.basis.z * jump_velocity * 1.5
		_cur_ladder_climbing = null
		return false
	
	self.velocity = ladder_gtransform.basis * Vector3(ladder_strafe_vel, ladder_climb_vel, 0)
	#self.velocity = self.velocity.limit_length(climb_speed) # Uncomment to turn off ladder boosting
	
	# Snap player onto ladder
	pos_rel_to_ladder.z = 0
	self.global_position = ladder_gtransform * pos_rel_to_ladder
	
	move_and_slide()
	return true

# Swim mechanics (V5)
func _handle_water_physics(delta: float) -> bool:
	
	if get_tree().get_nodes_in_group("water_area").all(func(area): return !area.overlaps_body(self)):
		return false
	
	if not is_on_floor():
		velocity.y -= ProjectSettings.get_setting("physics/3d/default_gravity") * 0.1 * delta
	
	self.velocity += cam_aligned_wish_dir * get_move_speed() * delta
	
	if Input.is_action_pressed("jump"):
		self.velocity.y += swim_up_speed * delta
	
	# Dampen velocity when in water
	self.velocity = self.velocity.lerp(Vector3.ZERO, 2 * delta)
	
	return true

# Crouch mechanics (V4)
func _handle_crouch(delta: float) -> void:
	var was_crouched_last_frame = is_crouched
	if Input.is_action_pressed("crouch"):
		is_crouched = true
	elif is_crouched and not self.test_move(self.global_transform, Vector3(0,CROUCH_TRANSLATE,0)):
		is_crouched = false
	
	# Allow for crouch to higheten/extend a jump
	var translate_y_if_possible := 0.0
	if was_crouched_last_frame != is_crouched and not is_on_floor() and not _snapped_to_stairs_last_frame:
		translate_y_if_possible = CROUCH_JUMP_ADD if is_crouched else -CROUCH_JUMP_ADD
	# Make sure not to get player stuck in floor/ceiling during crouch jumps
	if translate_y_if_possible != 0.0:
		var result = KinematicCollision3D.new()
		self.test_move(self.global_transform, Vector3(0,translate_y_if_possible,0), result)
		self.position.y += result.get_travel().y
		head.position.y -= result.get_travel().y
		head.position.y = clampf(head.position.y, -CROUCH_TRANSLATE, 0)
	
	head.position.y = move_toward(head.position.y, -CROUCH_TRANSLATE if is_crouched else 0.0, 7.0 * delta)
	collision_shape.shape.height = _original_capsule_height - CROUCH_TRANSLATE if is_crouched else _original_capsule_height
	collision_shape.position.y = collision_shape.shape.height / 2

# NoClip mechanics (V2)
func _handle_noclip(delta: float) -> bool:
	if Input.is_action_just_pressed("_noclip") and OS.has_feature("debug"):
		noclip = !noclip
		noclip_speed_mult = 3.0 # Set to default
	
	collision_shape.disabled = noclip # Equivalent to self.get_node("CollisionShape3D")
	
	if not noclip:
		return false
	
	var speed = get_move_speed() * noclip_speed_mult
	if Input.is_action_just_pressed("sprint"):
		speed *= 3.0
	
	self.velocity = cam_aligned_wish_dir * speed # Vector3.ZERO GMod style where you can fly w/ noclip
	global_position += self.velocity * delta
	
	return true

# Ramp strafing mechanics (V1)
func clip_velocity(normal: Vector3, overbounce: float, _delta: float) -> void:
	# When strafing into a wall, + gravity, velocity will be pointing much in the opposite direction of the normal
	# So with this code, we will back up and off of the wall, cancelling out the strafe + gavity, allowing surf.
	var backoff := self.velocity.dot(normal) * overbounce
	# Not in original recipe. Maybe because of the ordering of the loop, in original source it shouldn't ve the case
	#  that velocity can be away away from plane while also colliding.
	# Without this, it's possible to get stuck in the ceilings
	if backoff >= 0: return
	
	var change := normal * backoff
	self.velocity -= change
	
	# Second iteration to make sure not still moving through plane
	# Not sure why this is necesarry but it was in the original recipe so keeping it.
	var adjust := self.velocity.dot(normal)
	if adjust < 0.0:
		self.velocity -= normal * adjust

# Decider for ramp strafing (V1, V3)
func is_surface_too_steep(normal: Vector3) -> bool:
	return normal.angle_to(Vector3.UP) > self.floor_max_angle

# Decider for stair mechanism (V3)
func _run_body_test_motion(from: Transform3D, motion: Vector3, result = null) -> bool:
	if not result: result = PhysicsTestMotionResult3D.new()
	var params = PhysicsTestMotionParameters3D.new()
	params.from = from
	params.motion = motion
	return PhysicsServer3D.body_test_motion(self.get_rid(), params, result)

# Air physics (V1)
func _handle_air_physics(delta: float) -> void:
	self.velocity.y -= ProjectSettings.get_setting("physics/3d/default_gravity") * delta
	
	# Classic battle tested & fan favorite source/quake air movement recipe.
	# CSS players gonna feel their gamer instincts kick in with this one
	var cur_speed_in_wish_dir = self.velocity.dot(wish_dir)
	# Wish speed (if wish_dir > 0 length) capped to air_cap
	var capped_speed = min((air_move_speed * wish_dir).length(), air_cap)
	# How much to get to the speed the player wishes (in the new dir)
	# Notice this allows for infinite speed. If wish_dir is perpendicular, we always need to add velocity
	#  no matter how fast we're going. This is what allows for things like bhop in CSS & Quake.
	# Also happens to just give some very nice feeling movement & responsiveness when in the air.
	var add_speed_till_cap = capped_speed - cur_speed_in_wish_dir
	if add_speed_till_cap > 0:
		var accel_speed = air_accel * air_move_speed * delta # Usually is adding this one.
		accel_speed = min(accel_speed, add_speed_till_cap) # Works ok without this, but sticking to the recipe
		self.velocity += accel_speed * wish_dir
	
	if is_on_wall():
		# The floating mode is much better and less jittery for surf
		# This bit of code is tricky. Will toggle floating mode in air
		# is_on_floor() never triggers in floating mode, and instead is_on_wall() does.
		if is_surface_too_steep(get_wall_normal()):
			self.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
		else:
			self.motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
		clip_velocity(get_wall_normal(), 1, delta) # Allows surf

# Ground physics (V1)
func _handle_ground_physics(delta: float) -> void:
	# Similar to the air movement. Acceleration and friction on ground.
	var cur_speed_in_wish_dir = self.velocity.dot(wish_dir)
	var add_speed_till_cap = get_move_speed() - cur_speed_in_wish_dir
	if add_speed_till_cap > 0:
		var accel_speed = ground_accel * delta * get_move_speed()
		accel_speed = min(accel_speed, add_speed_till_cap)
		self.velocity += accel_speed * wish_dir
	
	# Apply friction
	var control = max(self.velocity.length(), ground_decel)
	var drop = control * ground_friction * delta
	var new_speed = max(self.velocity.length() - drop, 0.0)
	if self.velocity.length() > 0:
		new_speed /= self.velocity.length()
	self.velocity *= new_speed
	
	_headbob_effect(delta)
