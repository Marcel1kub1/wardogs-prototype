extends SceneTree

## Headless test for the control zone rules and visuals.
## Run from the project folder:
##   godot --headless --path . --script res://tests/scoring_test.gd
## Exits 0 when every check passes, 1 otherwise.

class FakeMember extends Node3D:
	var team := 0

var _fails := 0


func _initialize() -> void:
	print("=== control zone scoring test ===")

	var packed := load("res://scenes/main.tscn") as PackedScene
	_check("main scene loads", packed != null)
	if packed == null:
		_report()
		return

	var main := packed.instantiate()
	root.add_child(main)
	for i in 5:
		await physics_frame

	var player := main.get_node_or_null("Player") as Player
	var terrain := main.get_node_or_null("Terrain") as GreyboxTerrain
	var zone := main.get_node_or_null("ControlZone") as ControlZone
	var spawns := main.get_node_or_null("TeamSpawns") as TeamSpawns
	var menu = main.get_node_or_null("TeamMenu")
	_check("player, terrain, zone, spawns and menu exist",
			player != null and terrain != null and zone != null and spawns != null and menu != null)
	if player == null or terrain == null or zone == null or spawns == null or menu == null:
		_report()
		return

	# --- teams and spawn areas ---------------------------------------------
	_check("three teams are defined",
			Teams.NAMES.size() == 3 and Teams.COLORS.size() == 3 and Teams.SPAWNS.size() == 3)
	var colour_a: Color = Teams.COLORS[0]
	var colour_b: Color = Teams.COLORS[1]
	var colour_c: Color = Teams.COLORS[2]
	_check("team colours are different",
			colour_a != colour_b and colour_b != colour_c and colour_a != colour_c)

	var closest := 100000.0
	for a in Teams.COUNT:
		for b in range(a + 1, Teams.COUNT):
			closest = minf(closest, spawns.spawn_position(a).distance_to(spawns.spawn_position(b)))
	_check("team spawns are far apart", closest > 300.0, "closest pair %.0f m" % closest)

	for team in Teams.COUNT:
		var point := spawns.spawn_position(team)
		var name := str(Teams.NAMES[team])
		_check("%s spawn is on the ground" % name,
				absf(point.y - terrain.height_at(point.x, point.z)) < 0.2)
		_check("%s spawn is away from the zone" % name,
				Vector2(point.x, point.z).distance_to(Teams.ZONE_CENTRE) > 250.0)
	_check("spawn markers are built", spawns.get_child_count() >= 3 * (1 + 6 * 2),
			"%d marker meshes" % spawns.get_child_count())

	# --- team menu ----------------------------------------------------------
	_check("menu has three team buttons", menu.team_button_count() == 3)
	_check("menu starts open", menu.is_open())
	_check("player starts on Alpha", player.team == 0,
			"team %d" % player.team)

	menu.choose(2)
	for i in 3:
		await physics_frame
	(main.get_node("Match") as MatchFlow).skip_countdown()
	var charlie := spawns.spawn_position(2)
	var charlie_colour: Color = Teams.COLORS[2]
	_check("picking Charlie sets the player team", player.team == 2)
	_check("picking Charlie moves the player to its spawn",
			Vector2(player.global_position.x, player.global_position.z).distance_to(
					Vector2(charlie.x, charlie.z)) < 1.0)
	_check("menu closes after the pick", not menu.is_open())
	_check("team colour is on the player", player.team_colour().is_equal_approx(charlie_colour))

	# --- zone shape and ground ---------------------------------------------
	zone.set_process(false)
	zone.scoring.reset()

	var half := zone.scoring.half_size
	_check("zone is 200 m across", is_equal_approx(half * 2.0, 200.0), "%.0f m" % (half * 2.0))
	var flat := true
	for offset in [Vector2(-99, -99), Vector2(99, -99), Vector2(-99, 99), Vector2(99, 99), Vector2.ZERO]:
		if terrain.normal_at(offset.x, offset.y).y < 0.99:
			flat = false
	_check("zone stands on flat ground", flat)
	var long_walls := 0
	for child in zone.get_children():
		var wall := child as MeshInstance3D
		if wall != null and wall.mesh is BoxMesh:
			var box := wall.mesh as BoxMesh
			if is_equal_approx(maxf(box.size.x, box.size.z), 200.0):
				long_walls += 1
	_check("zone has four 200 m marker walls", long_walls == 4)
	_check("zone marker has no collision",
			zone.find_children("*", "CollisionShape3D", true, false).is_empty()
			and zone.find_children("*", "StaticBody3D", true, false).is_empty())

	# --- scoring -----------------------------------------------------------
	var centre := zone.global_position
	var alpha := _member(root, centre + Vector3(0.0, 1.0, 0.0), 0)
	var alpha_colour: Color = Teams.COLORS[0]
	var bravo_colour: Color = Teams.COLORS[1]

	zone.advance(0.5)
	zone.advance(0.5)
	_check("one team alone owns the zone", zone.scoring.owner_team == 0,
			"owner %d" % zone.scoring.owner_team)
	_check("owner scores 1 point per second", zone.scoring.scores[0] == 1,
			"score %d" % zone.scoring.scores[0])
	_check("zone colour changes to the owner", zone.display_colour().is_equal_approx(alpha_colour))

	var bravo_outside := _member(root, centre + Vector3(160.0, 1.0, 0.0), 1)
	zone.advance(2.0)
	_check("members outside the zone do not count", zone.scoring.counts[1] == 0)
	_check("outside member does not own the zone", zone.scoring.owner_team == 0)

	var bravo := _member(root, centre + Vector3(6.0, 1.0, 0.0), 1)
	var alpha_score_before := zone.scoring.scores[0]
	zone.advance(2.0)
	_check("two teams contest the zone", zone.scoring.owner_team == -1)
	_check("contested zone gives no points",
			zone.scoring.scores[0] == alpha_score_before and zone.scoring.scores[1] == 0,
			"alpha %d bravo %d" % [zone.scoring.scores[0], zone.scoring.scores[1]])
	_check("contested zone colour is neutral", zone.display_colour().is_equal_approx(ControlZone.NEUTRAL))

	alpha.global_position = centre + Vector3(400.0, 1.0, 0.0)
	zone.advance(1.0)
	_check("owner changes to the remaining team", zone.scoring.owner_team == 1)
	_check("new owner starts scoring", zone.scoring.scores[1] == 1,
			"score %d" % zone.scoring.scores[1])
	_check("colour follows the owner change", zone.display_colour().is_equal_approx(bravo_colour))

	# --- round win ---------------------------------------------------------
	for i in 400:
		zone.advance(0.25)
	_check("round ends at 100 points",
			zone.scoring.winner == 1 and zone.scoring.scores[1] == Teams.WIN_SCORE,
			"winner %d score %d" % [zone.scoring.winner, zone.scoring.scores[1]])
	_check("round timer stops at the win", zone.scoring.round_time > 90.0,
			"%.0f s" % zone.scoring.round_time)
	_check("winner keeps the zone colour", zone.display_colour().is_equal_approx(bravo_colour))

	zone.advance(2.0)
	_check("winner is shown for several seconds", zone.scoring.winner == 1,
			"%.1f s left" % zone.scoring.winner_time)

	zone.advance(zone.scoring.winner_time + 0.1)
	_check("scores reset after the display",
			zone.scoring.scores[0] == 0 and zone.scoring.scores[1] == 0
			and zone.scoring.scores[2] == 0)
	_check("zone resets to neutral",
			zone.scoring.winner == -1 and zone.scoring.owner_team == -1
			and zone.display_colour().is_equal_approx(ControlZone.NEUTRAL))
	_check("round timer resets", zone.scoring.round_time == 0.0)

	_report()


func _member(parent: Node, at: Vector3, team: int) -> Node3D:
	var member := FakeMember.new()
	member.team = team
	parent.add_child(member)
	member.global_position = at
	member.add_to_group(Teams.MEMBER_GROUP)
	return member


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
