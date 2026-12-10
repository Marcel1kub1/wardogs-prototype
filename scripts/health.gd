class_name Health
extends RefCounted

## Health for players and targets. No nodes, so it is easy to test.

const MAX := 100.0

var max_health := MAX
var current := MAX


func reset() -> void:
	current = max_health


## Returns true when this hit brings the health to zero.
func apply_damage(amount: float) -> bool:
	if current <= 0.0 or amount <= 0.0:
		return false
	current = maxf(0.0, current - amount)
	return current <= 0.0


func heal(amount: float) -> void:
	current = minf(max_health, current + maxf(0.0, amount))


func is_dead() -> bool:
	return current <= 0.0


func fraction() -> float:
	if max_health <= 0.0:
		return 0.0
	return current / max_health
