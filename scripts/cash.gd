class_name Cash
extends RefCounted

## Player money rules. Holds no nodes, so a headless test can drive it.
## Cash is kept through death and reset when a new round starts.

const STARTING_CASH := 10000
const KILL_REWARD := 150
const ZONE_REWARD_PER_SECOND := 60

var balance := STARTING_CASH

var _zone_seconds := 0.0


func reset_for_round() -> void:
	balance = STARTING_CASH
	_zone_seconds = 0.0


## Adds money. Never lets the balance go below zero.
func add(amount: int) -> void:
	balance = maxi(0, balance + amount)


## Takes money when the balance is enough. Returns true when it was paid.
func spend(amount: int) -> bool:
	if amount < 0 or balance < amount:
		return false
	balance -= amount
	return true


## Pays $60 for every full second the player's team owns the zone.
func tick_zone(owns_zone: bool, delta: float) -> void:
	if not owns_zone or delta <= 0.0:
		_zone_seconds = 0.0
		return
	_zone_seconds += delta
	while _zone_seconds >= 1.0:
		_zone_seconds -= 1.0
		add(ZONE_REWARD_PER_SECOND)
