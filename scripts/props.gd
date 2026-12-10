extends Node3D

## Builds the greybox cover on the terrain: buildings, concrete barriers,
## crates, trees and rocks. Everything comes from primitive meshes.

const BUILDING := Color(0.63, 0.62, 0.59)
const CONCRETE := Color(0.55, 0.55, 0.52)
const CRATE := Color(0.43, 0.40, 0.32)
const TRUNK := Color(0.29, 0.24, 0.19)
const LEAVES := Color(0.21, 0.30, 0.18)
const ROCK := Color(0.42, 0.42, 0.40)

const COMPOUND := Vector2(10.0, 40.0)
const STAGING := Vector2(0.0, -130.0)

var _terrain: GreyboxTerrain
var _rng := RandomNumberGenerator.new()
var _materials := {}
var _reserved: Array[Dictionary] = []
var _tree_variants: Array[Dictionary] = []
var _rock_mesh: SphereMesh


func _ready() -> void:
	_terrain = get_parent().get_node_or_null("Terrain") as GreyboxTerrain
	if _terrain == null:
		push_error("Props needs a GreyboxTerrain sibling named Terrain.")
		return
	_rng.seed = 90210
	_build_tree_variants()
	_build_rock_mesh()
	for team in Teams.COUNT:
		var point: Vector2 = Teams.SPAWNS[team]
		_reserve(point, 18.0)
	_reserve(Teams.ZONE_CENTRE, 10.0)
	_reserve(Vector2(0.0, -50.0), 48.0)  # dummy target row
	_build_staging_area()
	_build_compound()
	_scatter_rocks(46)
	_scatter_trees(90)


func _build_tree_variants() -> void:
	for i in 3:
		var trunk_height := 2.6 + float(i) * 0.7
		var trunk := CylinderMesh.new()
		trunk.top_radius = 0.18
		trunk.bottom_radius = 0.30
		trunk.height = trunk_height
		trunk.radial_segments = 6
		trunk.rings = 1

		var radius := 1.5 + float(i) * 0.4
		var cones: Array[CylinderMesh] = []
		for level in 3:
			var cone := CylinderMesh.new()
			cone.top_radius = 0.0
			cone.bottom_radius = radius * (1.0 - float(level) * 0.22)
			cone.height = radius * 1.7
			cone.radial_segments = 7
			cone.rings = 1
			cones.append(cone)

		_tree_variants.append({
			"trunk": trunk,
			"cones": cones,
			"trunk_height": trunk_height,
		})


func _build_rock_mesh() -> void:
	_rock_mesh = SphereMesh.new()
	_rock_mesh.radius = 0.75
	_rock_mesh.height = 1.5
	_rock_mesh.radial_segments = 7
	_rock_mesh.rings = 4


func _build_staging_area() -> void:
	var base := _terrain.height_at(STAGING.x, STAGING.y)
	_reserve(STAGING, 22.0)

	# Concrete barriers in a loose ring give cover on the south approach.
	for i in 7:
		var angle := TAU * float(i) / 7.0 + 0.35
		var at := STAGING + Vector2(cos(angle), sin(angle)) * 17.0
		_barrier(at, angle + PI * 0.5)

	# A small staging stack: two crates and a long concrete block.
	_crate(Vector3(8.5, base, -124.0), 1.3, 0.2)
	_crate(Vector3(8.5, base + 1.3, -124.0), 1.3, -0.25)
	_block(Vector3(-9.0, base, -118.0), Vector3(5.0, 1.0, 1.2), 0.15)


func _build_compound() -> void:
	var base := _terrain.height_at(COMPOUND.x, COMPOUND.y)

	_building(Vector3(0.0, base, 16.0), Vector2(16.0, 11.0), 4.2, 0.25, true)
	_building(Vector3(-36.0, base, 56.0), Vector2(12.0, 12.0), 4.0, -0.45, false)
	_building(Vector3(32.0, base, 74.0), Vector2(20.0, 9.0), 5.0, 0.1, true)

	# Barriers around the compound approach.
	for i in 5:
		var at := COMPOUND + Vector2(-46.0 + float(i) * 12.0, -22.0)
		_barrier(at, 0.0)
	for i in 4:
		var at := COMPOUND + Vector2(50.0, -30.0 + float(i) * 11.0)
		_barrier(at, PI * 0.5)

	_crate(Vector3(22.0, base, 48.0), 1.4, 0.3)
	_crate(Vector3(23.5, base, 48.4), 1.2, -0.1)
	_crate(Vector3(-20.0, base, 62.0), 1.5, 0.6)


func _building(centre: Vector3, footprint: Vector2, height: float, yaw: float, roofed: bool) -> void:
	var body := StaticBody3D.new()
	body.name = "Building"
	body.position = centre
	body.rotation.y = yaw
	add_child(body)

	var w := footprint.x
	var d := footprint.y
	var thickness := 0.4
	var door := 2.6

	# Slab top is flush with the ground so the doorway has no step.
	_part(body, Vector3(0.0, -0.15, 0.0), Vector3(w + 1.0, 0.3, d + 1.0), CONCRETE)
	_part(body, Vector3(-w * 0.5 + thickness * 0.5, height * 0.5, 0.0),
			Vector3(thickness, height, d), BUILDING)
	_part(body, Vector3(w * 0.5 - thickness * 0.5, height * 0.5, 0.0),
			Vector3(thickness, height, d), BUILDING)
	_part(body, Vector3(0.0, height * 0.5, -d * 0.5 + thickness * 0.5),
			Vector3(w, height, thickness), BUILDING)

	var segment := (w - door) * 0.5
	_part(body, Vector3(-(door * 0.5 + segment * 0.5), height * 0.5, d * 0.5 - thickness * 0.5),
			Vector3(segment, height, thickness), BUILDING)
	_part(body, Vector3(door * 0.5 + segment * 0.5, height * 0.5, d * 0.5 - thickness * 0.5),
			Vector3(segment, height, thickness), BUILDING)
	_part(body, Vector3(0.0, height - 0.55, d * 0.5 - thickness * 0.5),
			Vector3(door, 1.1, thickness), BUILDING)

	if roofed:
		_part(body, Vector3(0.0, height + 0.2, 0.0), Vector3(w + 0.6, 0.4, d + 0.6), CONCRETE)

	_reserve(Vector2(centre.x, centre.z), maxf(w, d) * 0.75)


func _barrier(at: Vector2, yaw: float) -> void:
	var body := StaticBody3D.new()
	body.position = Vector3(at.x, _terrain.height_at(at.x, at.y), at.y)
	body.rotation.y = yaw
	add_child(body)
	_part(body, Vector3(0.0, 0.55, 0.0), Vector3(3.2, 1.1, 0.55), CONCRETE)
	_part(body, Vector3(0.0, 0.15, 0.0), Vector3(3.2, 0.3, 0.95), CONCRETE)


func _crate(at: Vector3, size: float, yaw: float) -> void:
	var body := StaticBody3D.new()
	body.position = at + Vector3(0.0, size * 0.5, 0.0)
	body.rotation.y = yaw
	add_child(body)
	_part(body, Vector3.ZERO, Vector3(size, size, size), CRATE)


func _block(at: Vector3, size: Vector3, yaw: float) -> void:
	var body := StaticBody3D.new()
	body.position = at + Vector3(0.0, size.y * 0.5, 0.0)
	body.rotation.y = yaw
	add_child(body)
	_part(body, Vector3.ZERO, size, CONCRETE)


func _part(body: StaticBody3D, local_position: Vector3, size: Vector3, colour: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = _material(colour)
	instance.position = local_position
	body.add_child(instance)

	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	collision.position = local_position
	body.add_child(collision)


func _scatter_trees(count: int) -> void:
	var placed := 0
	var attempts := 0
	while placed < count and attempts < count * 30:
		attempts += 1
		var at := Vector2(
			_rng.randf_range(-HALF_EXTENT, HALF_EXTENT),
			_rng.randf_range(-HALF_EXTENT, HALF_EXTENT))
		if not _is_free(at, 4.0):
			continue
		if _terrain.normal_at(at.x, at.y).y < 0.86:
			continue
		if _terrain.path_factor(at.x, at.y) > 0.02:
			continue
		_tree(at)
		_reserve(at, 3.0)
		placed += 1


func _scatter_rocks(count: int) -> void:
	var placed := 0
	var attempts := 0
	while placed < count and attempts < count * 30:
		attempts += 1
		var at := Vector2(
			_rng.randf_range(-HALF_EXTENT, HALF_EXTENT),
			_rng.randf_range(-HALF_EXTENT, HALF_EXTENT))
		if not _is_free(at, 3.0):
			continue
		if _terrain.normal_at(at.x, at.y).y < 0.80:
			continue
		_rock(at)
		_reserve(at, 2.0)
		placed += 1


const HALF_EXTENT := 450.0


func _tree(at: Vector2) -> void:
	var variant: Dictionary = _tree_variants[_rng.randi_range(0, _tree_variants.size() - 1)]
	var trunk_height: float = variant["trunk_height"]
	var body := StaticBody3D.new()
	body.position = Vector3(at.x, _terrain.height_at(at.x, at.y), at.y)
	body.rotation.y = _rng.randf() * TAU
	add_child(body)

	var trunk := MeshInstance3D.new()
	trunk.mesh = variant["trunk"]
	trunk.material_override = _material(TRUNK)
	trunk.position = Vector3(0.0, trunk_height * 0.5, 0.0)
	body.add_child(trunk)

	var cones: Array = variant["cones"]
	for level in cones.size():
		var leaves := MeshInstance3D.new()
		leaves.mesh = cones[level]
		leaves.material_override = _material(LEAVES)
		leaves.position = Vector3(0.0, trunk_height + float(level) * 0.9, 0.0)
		body.add_child(leaves)

	var collision := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.42
	shape.height = trunk_height + 1.0
	collision.shape = shape
	collision.position = Vector3(0.0, (trunk_height + 1.0) * 0.5, 0.0)
	body.add_child(collision)


func _rock(at: Vector2) -> void:
	var sx := _rng.randf_range(1.2, 3.4)
	var sy := _rng.randf_range(0.8, 2.0)
	var sz := _rng.randf_range(1.2, 3.4)
	var body := StaticBody3D.new()
	body.position = Vector3(at.x, _terrain.height_at(at.x, at.y) + sy * 0.25, at.y)
	body.rotation.y = _rng.randf() * TAU
	add_child(body)

	var instance := MeshInstance3D.new()
	instance.mesh = _rock_mesh
	instance.material_override = _material(ROCK)
	instance.scale = Vector3(sx, sy, sz)
	body.add_child(instance)

	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(sx * 1.5, sy * 1.4, sz * 1.5)
	collision.shape = shape
	body.add_child(collision)


func _reserve(centre: Vector2, radius: float) -> void:
	_reserved.append({"centre": centre, "radius": radius})


func _is_free(point: Vector2, radius: float) -> bool:
	for entry in _reserved:
		var centre: Vector2 = entry["centre"]
		var reserved_radius: float = entry["radius"]
		if point.distance_to(centre) < radius + reserved_radius:
			return false
	return true


func _material(colour: Color) -> StandardMaterial3D:
	var key := colour.to_html()
	if _materials.has(key):
		return _materials[key]
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = 0.9
	material.metallic = 0.0
	_materials[key] = material
	return material
