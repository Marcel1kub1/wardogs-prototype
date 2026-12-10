extends Node3D

## Main scene wiring: sun direction and the default team spawn.

@onready var _sun: DirectionalLight3D = $Sun
@onready var _spawns: TeamSpawns = $TeamSpawns
@onready var _player: Player = $Player


func _ready() -> void:
	_sun.rotation_degrees = Vector3(-52.0, -128.0, 0.0)
	# Alpha is the default when the menu closes without a pick.
	_player.set_team(0)
	_player.set_spawn(_spawns.spawn_position(0), _spawns.spawn_yaw(0))
