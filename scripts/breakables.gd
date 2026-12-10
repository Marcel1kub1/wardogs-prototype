class_name Breakables
extends Node3D

## Six breakable props near the control zone: three wooden crates and three
## metal barriers. They damage and break the same way as walls.

const SPOTS := [
	{"type": "crate", "at": Vector2(30.0, 30.0), "yaw": 0.0},
	{"type": "barrier", "at": Vector2(-30.0, 30.0), "yaw": 0.3},
	{"type": "crate", "at": Vector2(30.0, -30.0), "yaw": 0.6},
	{"type": "barrier", "at": Vector2(-30.0, -30.0), "yaw": -0.3},
	{"type": "crate", "at": Vector2(60.0, 0.0), "yaw": 0.2},
	{"type": "barrier", "at": Vector2(-60.0, 0.0), "yaw": 1.2},
]


func _ready() -> void:
	var terrain := get_parent().get_node_or_null("Terrain") as GreyboxTerrain
	for spot in SPOTS:
		var prop := BreakableProp.new()
		prop.setup(spot["type"])
		add_child(prop)
		var at: Vector2 = spot["at"]
		var ground := terrain.height_at(at.x, at.y) if terrain != null else 0.0
		prop.global_position = Vector3(at.x, ground, at.y)
		prop.rotation.y = spot["yaw"]


func prop_count() -> int:
	return get_child_count()
