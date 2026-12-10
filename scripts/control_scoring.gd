class_name ControlScoring
extends RefCounted

## Control zone rules. Holds no nodes and draws nothing, so a headless test can
## drive it with fake members at real positions.

signal round_started

var centre := Vector3.ZERO
var half_size := Teams.ZONE_SIZE * 0.5

var scores: Array[int] = [0, 0, 0]
var counts: Array[int] = [0, 0, 0]
var owner_team := -1
var winner := -1
var winner_time := 0.0
var round_time := 0.0

var _score_time := 0.0


## One rules step. `members` are nodes with a `team` int and a global position.
func update(delta: float, members: Array) -> void:
	if winner >= 0:
		winner_time -= delta
		if winner_time <= 0.0:
			reset()
		return

	round_time += delta
	counts = count_inside(members)
	owner_team = _sole_team()

	if owner_team < 0:
		_score_time = 0.0
		return

	_score_time += delta
	while _score_time >= 1.0:
		_score_time -= 1.0
		scores[owner_team] += 1
		if scores[owner_team] >= Teams.WIN_SCORE:
			winner = owner_team
			winner_time = Teams.WINNER_TIME
			_score_time = 0.0
			return


func count_inside(members: Array) -> Array[int]:
	var result: Array[int] = [0, 0, 0]
	for member in members:
		if not is_instance_valid(member):
			continue
		var team = member.get("team")
		var position = member.get("global_position")
		if typeof(team) != TYPE_INT or typeof(position) != TYPE_VECTOR3:
			continue
		if member.has_method("is_dead") and member.is_dead():
			continue
		var team_index: int = team
		if team_index < 0 or team_index >= Teams.COUNT:
			continue
		var point: Vector3 = position
		if absf(point.x - centre.x) <= half_size and absf(point.z - centre.z) <= half_size:
			result[team_index] += 1
	return result


func teams_present() -> int:
	var present := 0
	for team in Teams.COUNT:
		if counts[team] > 0:
			present += 1
	return present


func reset() -> void:
	for team in Teams.COUNT:
		scores[team] = 0
		counts[team] = 0
	owner_team = -1
	winner = -1
	winner_time = 0.0
	round_time = 0.0
	_score_time = 0.0
	round_started.emit()


func _sole_team() -> int:
	var found := -1
	for team in Teams.COUNT:
		if counts[team] > 0:
			if found >= 0:
				return -1
			found = team
	return found
