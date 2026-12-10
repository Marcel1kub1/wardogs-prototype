class_name WeaponStats
extends RefCounted

## Rifle numbers and ammo rules. No nodes, so a headless test can drive it.

const DAMAGE := 34.0
const RANGE := 300.0
const FIRE_INTERVAL := 0.1      # 600 rounds per minute
const MAGAZINE := 30
const RESERVE := 210
const RELOAD_TIME := 2.2

var magazine := MAGAZINE
var reserve := RESERVE
var cooldown := 0.0
var reload_left := 0.0
var fire_interval := FIRE_INTERVAL
var damage := DAMAGE
var magazine_size := MAGAZINE


func reset() -> void:
	magazine = magazine_size
	reserve = RESERVE
	cooldown = 0.0
	reload_left = 0.0


func update(delta: float) -> void:
	if delta <= 0.0:
		return
	if cooldown > 0.0:
		cooldown = maxf(0.0, cooldown - delta)
	if reload_left > 0.0:
		reload_left -= delta
		if reload_left <= 0.0:
			reload_left = 0.0
			_finish_reload()


func can_fire() -> bool:
	return magazine > 0 and cooldown <= 0.0 and reload_left <= 0.0


## Uses one round and starts the fire cooldown. Returns false when blocked.
func fire() -> bool:
	if not can_fire():
		return false
	magazine -= 1
	cooldown = fire_interval
	return true


func start_reload() -> bool:
	if reload_left > 0.0 or magazine >= magazine_size or reserve <= 0:
		return false
	reload_left = RELOAD_TIME
	return true


func is_reloading() -> bool:
	return reload_left > 0.0


func _finish_reload() -> void:
	var needed := magazine_size - magazine
	var taken := mini(needed, reserve)
	magazine += taken
	reserve -= taken
