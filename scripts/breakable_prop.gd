class_name BreakableProp
extends Breakable

## Wooden crate (200 health) or metal barrier (400 health) near the zone.

const CRATE_HEALTH := 200.0
const BARRIER_HEALTH := 400.0
const CRATE_SIZE := Vector3(1.2, 1.2, 1.2)
const BARRIER_SIZE := Vector3(2.4, 1.2, 0.35)
const CRATE_COLOUR := Color(0.55, 0.38, 0.20)
const BARRIER_COLOUR := Color(0.55, 0.58, 0.60)

var prop_type := ""


func setup(type: String) -> void:
	prop_type = type
	collision_layer = 1
	collision_mask = 0

	var is_crate := type == "crate"
	var size := CRATE_SIZE if is_crate else BARRIER_SIZE
	var colour := CRATE_COLOUR if is_crate else BARRIER_COLOUR
	var hp := CRATE_HEALTH if is_crate else BARRIER_HEALTH

	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	collider.position = Vector3(0.0, size.y * 0.5, 0.0)
	add_child(collider)

	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.position = Vector3(0.0, size.y * 0.5, 0.0)
	_material = StandardMaterial3D.new()
	_material.albedo_color = colour
	_material.roughness = 0.85
	mesh.material_override = _material
	add_child(mesh)

	configure(hp, colour, colour.darkened(0.3), size)
