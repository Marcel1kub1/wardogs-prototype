class_name DummyField
extends Node3D

## Six training dummies in a row near the control zone.

const ROW := [
	Vector2(-30.0, -50.0),
	Vector2(-18.0, -50.0),
	Vector2(-6.0, -50.0),
	Vector2(6.0, -50.0),
	Vector2(18.0, -50.0),
	Vector2(30.0, -50.0),
]

var targets: Array[DummyTarget] = []


func _ready() -> void:
	var terrain := get_parent().get_node_or_null("Terrain") as GreyboxTerrain
	if terrain == null:
		push_error("Dummies needs a GreyboxTerrain sibling named Terrain.")
		return
	var scene := load("res://scenes/dummy.tscn") as PackedScene
	for point in ROW:
		var target := scene.instantiate() as DummyTarget
		var at: Vector2 = point
		target.position = Vector3(at.x, terrain.height_at(at.x, at.y), at.y)
		add_child(target)
		targets.append(target)
