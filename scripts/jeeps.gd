class_name JeepField
extends Node3D

## One jeep at each team spawn, in the team colour, 7 m to the right of the
## spawn point and facing the control zone.

var jeeps: Array[Jeep] = []


func _ready() -> void:
	var spawns := get_parent().get_node_or_null("TeamSpawns") as TeamSpawns
	var terrain := get_parent().get_node_or_null("Terrain") as GreyboxTerrain
	if spawns == null or terrain == null:
		return
	for team in Teams.COUNT:
		var point := spawns.spawn_position(team)
		var yaw := spawns.spawn_yaw(team)
		var offset := Basis(Vector3.UP, yaw) * Vector3(7.0, 0.0, 0.0)
		var x := point.x + offset.x
		var z := point.z + offset.z
		var at := Vector3(x, terrain.height_at(x, z) + 0.2, z)
		var jeep := Jeep.new()
		jeep.setup(team, at, yaw, terrain)
		add_child(jeep)
		jeep.global_position = at
		jeep.rotation.y = yaw
		jeep.reset_physics_interpolation()
		jeeps.append(jeep)
