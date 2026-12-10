class_name DebrisField
extends Node3D

## Small physics boxes thrown by broken walls and props. At most 30 stay on
## the map; the oldest is removed first. Each piece lies for 8 seconds, fades
## for 1 second and is then freed.

const MAX_PIECES := 30
const LIFETIME := 8.0
const FADE_TIME := 1.0
const PIECE_SIZE := Vector3(0.35, 0.2, 0.12)

var _pieces: Array[RigidBody3D] = []


func _ready() -> void:
	add_to_group("debris_field")


func _process(delta: float) -> void:
	advance(delta)


func spawn(at: Vector3, colour: Color, count: int = 5) -> void:
	var amount := clampi(count, 4, 6)
	for i in amount:
		_add_piece(at, colour)
	while _pieces.size() > MAX_PIECES:
		var oldest: RigidBody3D = _pieces.pop_front()
		if is_instance_valid(oldest):
			oldest.queue_free()


## Ages, fades and frees every piece. Tests call this to skip time.
func advance(delta: float) -> void:
	for body in _pieces.duplicate():
		if not is_instance_valid(body):
			_pieces.erase(body)
			continue
		var age: float = body.get_meta("age") + delta
		body.set_meta("age", age)
		if age < LIFETIME:
			continue
		var material := body.get_meta("material") as StandardMaterial3D
		if material != null:
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			material.albedo_color.a = clampf(1.0 - (age - LIFETIME) / FADE_TIME, 0.0, 1.0)
		if age >= LIFETIME + FADE_TIME:
			_pieces.erase(body)
			body.queue_free()


func piece_count() -> int:
	return _pieces.size()


func piece_nodes() -> Array[RigidBody3D]:
	return _pieces.duplicate()


func _add_piece(at: Vector3, colour: Color) -> void:
	var body := RigidBody3D.new()
	body.collision_layer = 0
	body.collision_mask = 1
	body.set_meta("age", 0.0)

	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = PIECE_SIZE
	collider.shape = shape
	body.add_child(collider)

	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = PIECE_SIZE
	mesh.mesh = box
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = 0.95
	mesh.material_override = material
	body.add_child(mesh)
	body.set_meta("material", material)

	body.position = at + Vector3(randf_range(-0.4, 0.4), randf_range(0.0, 0.4),
			randf_range(-0.4, 0.4))
	add_child(body)
	body.apply_central_impulse(Vector3(randf_range(-2.0, 2.0), randf_range(1.5, 3.0),
			randf_range(-2.0, 2.0)))
	_pieces.append(body)
