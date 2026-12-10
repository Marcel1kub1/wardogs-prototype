class_name KillFeed
extends RefCounted

## Last five kills. Each line lives 6 seconds and fades in its last second.
## Holds no nodes, so a headless test can drive it.

const MAX_LINES := 5
const LIFETIME := 6.0
const FADE_TIME := 1.0

var entries: Array[Dictionary] = []


func add(killer_name: String, killer_team: int, victim_name: String,
		victim_team: int) -> void:
	if entries.size() >= MAX_LINES:
		entries.pop_front()
	entries.append({
		"killer": killer_name,
		"killer_team": killer_team,
		"victim": victim_name,
		"victim_team": victim_team,
		"left": LIFETIME,
	})


func update(delta: float) -> void:
	if delta <= 0.0 or entries.is_empty():
		return
	var kept: Array[Dictionary] = []
	for entry in entries:
		var left: float = float(entry["left"]) - delta
		entry["left"] = left
		if left > 0.0:
			kept.append(entry)
	entries = kept


func clear() -> void:
	entries.clear()


func size() -> int:
	return entries.size()


func line_text(index: int) -> String:
	if index < 0 or index >= entries.size():
		return ""
	return "%s killed %s" % [killer_name(index), victim_name(index)]


func killer_name(index: int) -> String:
	if index < 0 or index >= entries.size():
		return ""
	return str(entries[index]["killer"])


func victim_name(index: int) -> String:
	if index < 0 or index >= entries.size():
		return ""
	return str(entries[index]["victim"])


func killer_team(index: int) -> int:
	if index < 0 or index >= entries.size():
		return -1
	return int(entries[index]["killer_team"])


func victim_team(index: int) -> int:
	if index < 0 or index >= entries.size():
		return -1
	return int(entries[index]["victim_team"])


## 1.0 for the first 5 seconds, then a fade to 0 over the last second.
func alpha_of(index: int) -> float:
	if index < 0 or index >= entries.size():
		return 0.0
	return clampf(float(entries[index]["left"]) / FADE_TIME, 0.0, 1.0)
