class_name GreyboxTerrain
extends StaticBody3D

## 1000 x 1000 m greybox heightfield.
## The shape is a broad valley between two ridges. The middle of the map is a
## graded flat pad for the control zone, and each team spawn has a flat pad.

const SIZE := 1000.0
const HALF := SIZE * 0.5
const CELL := 5.0
const SEGMENTS := 200
const GRID := SEGMENTS + 1

const PAD_ZONE_RADIUS := 150.0
const PAD_ZONE_BLEND := 30.0
const PAD_SPAWN_RADIUS := 20.0
const PAD_SPAWN_BLEND := 14.0

const GRASS := Color(0.29, 0.33, 0.24)
const DRY_GRASS := Color(0.39, 0.36, 0.27)
const ROCK := Color(0.45, 0.45, 0.43)
const SNOW := Color(0.72, 0.74, 0.76)
const DIRT := Color(0.40, 0.38, 0.33)

@export var world_seed: int = 4711

var _hills := FastNoiseLite.new()
var _medium := FastNoiseLite.new()
var _detail := FastNoiseLite.new()
var _pads: Array[Dictionary] = []
var _terrain_mesh: ArrayMesh


func _ready() -> void:
	_setup_noise()
	_add_pad(Teams.ZONE_CENTRE, PAD_ZONE_RADIUS, PAD_ZONE_BLEND)
	for team in Teams.COUNT:
		var point: Vector2 = Teams.SPAWNS[team]
		_add_pad(point, PAD_SPAWN_RADIUS, PAD_SPAWN_BLEND)
	var heights := _sample_heights()
	_build_visuals_and_collision(heights)
	_add_boundary_walls()


## Ground height in metres at any world position. Matches the collision mesh.
func height_at(x: float, z: float) -> float:
	var h := _raw_height(x, z)
	for pad in _pads:
		var centre: Vector2 = pad["centre"]
		var radius: float = pad["radius"]
		var blend: float = pad["blend"]
		var distance := Vector2(x, z).distance_to(centre)
		if distance < radius + blend:
			var target: float = pad["height"]
			h = lerpf(h, target, 1.0 - smoothstep(radius, radius + blend, distance))
	return h


## Terrain normal at any world position (used for prop placement).
func normal_at(x: float, z: float) -> Vector3:
	var e := 2.0
	var dx := height_at(x + e, z) - height_at(x - e, z)
	var dz := height_at(x, z + e) - height_at(x, z - e)
	return Vector3(-dx, 2.0 * e, -dz).normalized()


## 1.0 on a dirt track from a team spawn to the zone, 0.0 away from every track.
func path_factor(x: float, z: float) -> float:
	var point := Vector2(x, z)
	var strongest := 0.0
	for team in Teams.COUNT:
		var start: Vector2 = Teams.SPAWNS[team]
		strongest = maxf(strongest, _path_to(point, start))
	return strongest


func _path_to(point: Vector2, start: Vector2) -> float:
	var ab := Teams.ZONE_CENTRE - start
	var t := clampf((point - start).dot(ab) / ab.length_squared(), 0.0, 1.0)
	var distance := point.distance_to(start + ab * t)
	return 1.0 - smoothstep(5.0, 13.0, distance)


func _add_pad(centre: Vector2, radius: float, blend: float) -> void:
	_pads.append({
		"centre": centre,
		"radius": radius,
		"blend": blend,
		"height": _raw_height(centre.x, centre.y),
	})


func _setup_noise() -> void:
	_hills.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_hills.seed = world_seed
	_hills.frequency = 0.0032
	_hills.fractal_octaves = 4
	_hills.fractal_gain = 0.5

	_medium.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_medium.seed = world_seed + 17
	_medium.frequency = 0.011
	_medium.fractal_octaves = 3

	_detail.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_detail.seed = world_seed + 41
	_detail.frequency = 0.06
	_detail.fractal_octaves = 2


func _raw_height(x: float, z: float) -> float:
	# Valley floor sits about 14 m below the shoulders; ridges rise at the east
	# and west edges; the ground rises a little at the north and south ends.
	var across := absf(x)
	var valley := -14.0 * (1.0 - smoothstep(60.0, 260.0, across))
	var ridge := 90.0 * pow(smoothstep(280.0, HALF, across), 1.5)
	var ends := 42.0 * pow(smoothstep(330.0, HALF, absf(z)), 1.6)
	var tilt := -0.02 * z
	var hills := _hills.get_noise_2d(x, z) * 18.0
	var bumps := _medium.get_noise_2d(x, z) * 4.5
	return valley + ridge + ends + tilt + hills + bumps


func _sample_heights() -> PackedFloat32Array:
	var heights := PackedFloat32Array()
	heights.resize(GRID * GRID)
	for zi in GRID:
		var z := -HALF + float(zi) * CELL
		for xi in GRID:
			heights[zi * GRID + xi] = height_at(-HALF + float(xi) * CELL, z)
	return heights


func _build_visuals_and_collision(heights: PackedFloat32Array) -> void:
	_terrain_mesh = _make_mesh(heights, false)
	var normals: PackedVector3Array = _terrain_mesh.surface_get_arrays(0)[Mesh.ARRAY_NORMAL]
	if normals.size() > 0 and normals[0].y < 0.0:
		_terrain_mesh = _make_mesh(heights, true)

	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = "TerrainMesh"
	mesh_instance.mesh = _terrain_mesh
	mesh_instance.material_override = _ground_material()
	add_child(mesh_instance)

	var collision := CollisionShape3D.new()
	collision.name = "TerrainShape"
	collision.shape = _terrain_mesh.create_trimesh_shape()
	add_child(collision)


func _make_mesh(heights: PackedFloat32Array, flip: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for zi in GRID:
		var z := -HALF + float(zi) * CELL
		for xi in GRID:
			var x := -HALF + float(xi) * CELL
			var y := heights[zi * GRID + xi]
			var normal := _grid_normal(heights, xi, zi)
			st.set_color(_ground_color(y, normal, x, z))
			st.set_uv(Vector2(x, z) * 0.05)
			st.add_vertex(Vector3(x, y, z))

	for zi in SEGMENTS:
		for xi in SEGMENTS:
			var a := zi * GRID + xi
			var b := a + 1
			var c := b + GRID
			var d := a + GRID
			if flip:
				st.add_index(a)
				st.add_index(c)
				st.add_index(b)
				st.add_index(a)
				st.add_index(d)
				st.add_index(c)
			else:
				st.add_index(a)
				st.add_index(b)
				st.add_index(c)
				st.add_index(a)
				st.add_index(c)
				st.add_index(d)

	st.generate_normals()
	return st.commit()


func _grid_normal(heights: PackedFloat32Array, xi: int, zi: int) -> Vector3:
	var xm := clampi(xi - 1, 0, SEGMENTS)
	var xp := clampi(xi + 1, 0, SEGMENTS)
	var zm := clampi(zi - 1, 0, SEGMENTS)
	var zp := clampi(zi + 1, 0, SEGMENTS)
	var dx := (heights[zi * GRID + xp] - heights[zi * GRID + xm]) / (float(xp - xm) * CELL)
	var dz := (heights[zp * GRID + xi] - heights[zm * GRID + xi]) / (float(zp - zm) * CELL)
	return Vector3(-dx, 1.0, -dz).normalized()


func _ground_color(y: float, normal: Vector3, x: float, z: float) -> Color:
	var colour := GRASS.lerp(DRY_GRASS, clampf(y / 45.0, 0.0, 1.0) * 0.6)
	var steep := smoothstep(0.28, 0.62, 1.0 - normal.y)
	var high := smoothstep(55.0, 90.0, y)
	colour = colour.lerp(ROCK, maxf(steep, high * 0.8))
	colour = colour.lerp(SNOW, smoothstep(100.0, 120.0, y))
	colour = colour.lerp(DIRT, path_factor(x, z) * 0.55)
	var grain := 0.94 + 0.12 * (0.5 + 0.5 * _detail.get_noise_2d(x, z))
	return Color(colour.r * grain, colour.g * grain, colour.b * grain)


func _ground_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color.WHITE
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.95
	material.metallic = 0.0
	material.metallic_specular = 0.15
	return material


func _add_boundary_walls() -> void:
	# Invisible walls keep the player inside the 1000 m map at the open ends.
	for side in 4:
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		var height := 500.0
		box.size = Vector3(8.0, height, SIZE + 16.0) if side < 2 else Vector3(SIZE + 16.0, height, 8.0)
		shape.shape = box
		var offset := Vector3(HALF if side == 0 else -HALF, height * 0.5 - 40.0, 0.0)
		if side >= 2:
			offset = Vector3(0.0, height * 0.5 - 40.0, HALF if side == 2 else -HALF)
		shape.position = offset
		add_child(shape)
