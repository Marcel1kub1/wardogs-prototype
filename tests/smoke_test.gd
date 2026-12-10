extends SceneTree

## Headless smoke test for the greybox FPS prototype.
## Run from the project folder:
##   godot --headless --path . --script res://tests/smoke_test.gd
## Exits 0 when every check passes, 1 otherwise.

var _fails := 0


func _initialize() -> void:
	print("=== greybox FPS smoke test ===")
	var started := Time.get_ticks_msec()

	var packed := load("res://scenes/main.tscn") as PackedScene
	_check("main scene loads", packed != null)
	if packed == null:
		_report()
		return

	var main := packed.instantiate()
	root.add_child(main)
	for i in 90:
		await physics_frame

	var player := main.get_node_or_null("Player") as Player
	var terrain := main.get_node_or_null("Terrain") as GreyboxTerrain
	var props := main.get_node_or_null("Props")
	var hud := main.get_node_or_null("HUD")
	var environment := (main.get_node_or_null("WorldEnvironment") as WorldEnvironment)
	var sun := main.get_node_or_null("Sun") as DirectionalLight3D

	print("startup with 90 physics frames: %d ms" % (Time.get_ticks_msec() - started))

	# --- scene wiring -------------------------------------------------------
	_check("player node exists", player != null)
	_check("terrain node exists", terrain != null)
	if player == null or terrain == null:
		_report()
		return

	_check("camera is current", root.get_camera_3d() != null)
	_check("sun is on and casts shadows", sun != null and sun.light_energy > 0.0 and sun.shadow_enabled)
	_check("environment has a sky and fog", environment != null and environment.environment != null
			and environment.environment.sky != null
			and environment.environment.background_mode == Environment.BG_SKY
			and environment.environment.fog_enabled)

	var mesh_node := terrain.get_node_or_null("TerrainMesh") as MeshInstance3D
	var triangles := 0
	if mesh_node != null and mesh_node.mesh != null:
		var indices: PackedInt32Array = mesh_node.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
		triangles = indices.size() / 3
	_check("terrain mesh is built", triangles > 10000, "%d triangles" % triangles)
	var normals: PackedVector3Array = mesh_node.mesh.surface_get_arrays(0)[Mesh.ARRAY_NORMAL]
	var facing_up := 0
	for normal in normals:
		if normal.y > 0.0:
			facing_up += 1
	_check("terrain surface faces up", facing_up > normals.size() * 0.95,
			"%d / %d vertices" % [facing_up, normals.size()])
	_check("terrain has collision", terrain.get_node_or_null("TerrainShape") != null)
	_check("props are built", props != null and props.get_child_count() > 50,
			"%d prop bodies" % (props.get_child_count() if props != null else 0))
	_check("HUD has hint and debug labels", hud != null
			and hud.get_node_or_null("Hint") != null
			and hud.get_node_or_null("Debug") != null)

	# --- input map ----------------------------------------------------------
	_check("input actions are bound", InputMap.has_action("move_forward")
			and InputMap.has_action("sprint")
			and InputMap.has_action("crouch")
			and InputMap.has_action("jump")
			and not InputMap.action_get_events("move_forward").is_empty(),
			"%s" % [InputMap.action_get_events("move_forward")])

	# --- landing ------------------------------------------------------------
	var ground := terrain.height_at(player.global_position.x, player.global_position.z)
	_check("player stands on the terrain", player.is_on_floor(),
			"y=%.2f ground=%.2f" % [player.global_position.y, ground])
	_check("feet are at ground height", absf(player.global_position.y - ground) < 0.35,
			"delta=%.2f m" % (player.global_position.y - ground))
	var alpha_spawn: Vector2 = Teams.SPAWNS[0]
	_check("player starts at the Alpha spawn",
			Vector2(player.global_position.x, player.global_position.z).distance_to(alpha_spawn) < 1.0)

	# --- pick a team so movement input is enabled ---------------------------
	var menu = main.get_node_or_null("TeamMenu")
	if menu != null:
		menu.choose(0)
	for i in 5:
		await physics_frame
	(main.get_node("Match") as MatchFlow).skip_countdown()
	_check("picking Alpha closes the menu", menu == null or not menu.is_open())

	# --- walk, sprint, crouch ----------------------------------------------
	Input.action_press("move_forward")
	for i in 90:
		await physics_frame
	_check("walk speed is about 5 m/s", absf(player.horizontal_speed() - Player.WALK_SPEED) < 0.35,
			"%.2f m/s" % player.horizontal_speed())

	Input.action_press("sprint")
	for i in 60:
		await physics_frame
	_check("sprint speed is about 8 m/s", absf(player.horizontal_speed() - Player.SPRINT_SPEED) < 0.35,
			"%.2f m/s" % player.horizontal_speed())

	Input.action_press("crouch")
	for i in 45:
		await physics_frame
	_check("crouch speed is about 2.5 m/s", absf(player.horizontal_speed() - Player.CROUCH_SPEED) < 0.35,
			"%.2f m/s" % player.horizontal_speed())
	_check("crouch lowers the capsule", player.capsule_height() < 1.3,
			"height=%.2f m" % player.capsule_height())

	Input.action_release("crouch")
	Input.action_release("sprint")
	for i in 30:
		await physics_frame
	_check("standing restores the capsule", player.capsule_height() > 1.7,
			"height=%.2f m" % player.capsule_height())

	Input.action_release("move_forward")
	for i in 30:
		await physics_frame
	_check("player stops", player.horizontal_speed() < 0.2, "%.2f m/s" % player.horizontal_speed())

	# --- jump ---------------------------------------------------------------
	var before_jump := player.global_position.y
	Input.action_press("jump")
	for i in 3:
		await physics_frame
	Input.action_release("jump")
	_check("jump pushes the player up", player.velocity.y > 1.0, "vy=%.2f" % player.velocity.y)
	for i in 15:
		await physics_frame
	_check("player gains height", player.global_position.y > before_jump + 0.3,
			"gained %.2f m" % (player.global_position.y - before_jump))
	for i in 90:
		await physics_frame
	_check("player lands after the jump", player.is_on_floor())

	# --- slope --------------------------------------------------------------
	var slope := _find_slope(terrain)
	if slope.is_finite():
		var slope_ground := terrain.height_at(slope.x, slope.y)
		player.set_spawn(Vector3(slope.x, slope_ground + 1.0, slope.y), 0.0)
		for i in 45:
			await physics_frame
		_check("player stands on a slope", player.is_on_floor(),
				"normal.y=%.2f" % terrain.normal_at(slope.x, slope.y).y)
		_check("feet stay near the slope surface",
				absf(player.global_position.y - slope_ground) < 0.4,
				"delta=%.2f m" % (player.global_position.y - slope_ground))
	else:
		print("note: no test slope found")

	# --- terrain bounds -----------------------------------------------------
	var heights: Array[float] = [
		terrain.height_at(0.0, 0.0),
		terrain.height_at(-420.0, 0.0),
		terrain.height_at(420.0, 0.0),
		terrain.height_at(0.0, -420.0),
		terrain.height_at(0.0, 420.0),
	]
	_check("ridges rise above the valley floor",
			heights[1] - heights[0] > 30.0 and heights[2] - heights[0] > 30.0,
			"valley=%.1f west=%.1f east=%.1f" % [heights[0], heights[1], heights[2]])
	_check("map edge does not drop away", heights[3] > -60.0 and heights[4] > -60.0)

	# --- final state --------------------------------------------------------
	for i in 60:
		await physics_frame
	_check("player is still on the ground at the end", player.is_on_floor())
	_check("player did not fall through the map", player.global_position.y > -20.0,
			"y=%.2f" % player.global_position.y)

	_report()


func _hold(action: String, frames: int) -> void:
	Input.action_press(action)
	for i in frames:
		await physics_frame
	Input.action_release(action)


func _find_slope(terrain: GreyboxTerrain) -> Vector2:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	for i in 600:
		var point := Vector2(rng.randf_range(-380.0, 380.0), rng.randf_range(-380.0, 380.0))
		var normal := terrain.normal_at(point.x, point.y)
		if normal.y > 0.72 and normal.y < 0.84:
			return point
	return Vector2.INF


func _check(label: String, ok: bool, detail: String = "") -> void:
	var line := ("PASS  " if ok else "FAIL  ") + label
	if detail != "":
		line += "  [" + detail + "]"
	print(line)
	if not ok:
		_fails += 1


func _report() -> void:
	if _fails == 0:
		print("=== all checks passed ===")
		quit(0)
	else:
		print("=== %d check(s) failed ===" % _fails)
		quit(1)
