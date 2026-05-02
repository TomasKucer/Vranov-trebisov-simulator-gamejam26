extends Resource
class_name LocalSettings

# ------------------------------------ READ ME ------------------------------------

## SCRIPT: local_settings.gd
## AUTHOR: Kikop777
## All rights reserved. 
## You may NOT copy, modify, or distribute this file without permission.

# ------------------------------------ USAGE ------------------------------------

## Used to store all Players settings. NOT used to store game data, only settings...

# ------------------------------------ EXPORTS ------------------------------------

# GENERAL
@export var language : String = "en"
@export var fov : int = 75
@export var debug : bool = false

# VIDEO
@export var window_mode : int = 1 # 0 = windowed, 1 = fullscreen, 2 = borderless
@export var resolution_width : int = 1920
@export var resolution_height : int = 1080
@export var vsync : bool = false
@export var brightness : float = 1.0
@export var shadows : bool = true
@export var antialiasing : int = 0 # 0 = Off, 1 = TAA, 2 = 2x, 3 = 4x, 4 = 8x
@export var bloom : bool = true

# AUDIO
@export var master_volume : float = 1.0

# CONTROLS
@export var sensitivity_h : float = 1.0
@export var sensitivity_v : float = 1.0
@export var raw_input : bool = true
