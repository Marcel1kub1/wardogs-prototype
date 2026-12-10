class_name BuildWall
extends StaticBody3D

## A wall placed by a player. Solid 4 x 2.5 x 0.4 m box with 600 health.
## Shooting walls is the next step; for now they only block movement and sight.

const WIDTH := 4.0
const HEIGHT := 2.5
const THICKNESS := 0.4
const HEALTH := 600.0

const SAND_COLOUR := Color(0.62, 0.55, 0.38)
const CONCRETE_COLOUR := Color(0.55, 0.56, 0.60)

var wall_type := ""
var health := HEALTH
var max_health := HEALTH


func setup(type: String) -> void:
	wall_type = type
	collision_layer = 1
	collision_mask = 0

	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(WIDTH, HEIGHT, THICKNESS)
	collider.shape = shape
	collider.position = Vector3(0.0, HEIGHT * 0.5, 0.0)
	add_child(collider)

	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(WIDTH, HEIGHT, THICKNESS)
	mesh.mesh = box
	mesh.position = Vector3(0.0, HEIGHT * 0.5, 0.0)
	var material := StandardMaterial3D.new()
	material.albedo_color = CONCRETE_COLOUR if type == "concrete_wall" else SAND_COLOUR
	material.roughness = 0.9
	mesh.material_override = material
	add_child(mesh)
