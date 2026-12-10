class_name Shop
extends RefCounted

## Buy menu rules: prices, what each item grants and the one-time heavy rifle.
## One shop per player, so the heavy rifle stays bought for that player.

const ARMOUR := "armour"
const AMMO := "ammo"
const HEAVY_RIFLE := "heavy_rifle"

const PRICES := {
	ARMOUR: 500,
	AMMO: 200,
	HEAVY_RIFLE: 1500,
}
const NAMES := {
	ARMOUR: "Body armour",
	AMMO: "Ammo box",
	HEAVY_RIFLE: "Heavy rifle",
}
const ORDER := [ARMOUR, AMMO, HEAVY_RIFLE]

const ARMOUR_AMOUNT := 100.0
const HEAVY_DAMAGE := 55.0
const HEAVY_RATE := 48.0  # rounds per minute
const HEAVY_MAGAZINE := 20

var heavy_rifle_bought := false


## Item rows for the menu, in display order.
func items() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for id in ORDER:
		result.append({"id": id, "name": NAMES[id], "price": PRICES[id]})
	return result


## True when the item may be bought now: enough cash and not sold out.
func can_buy(id: String, player: Player) -> bool:
	if player == null or not PRICES.has(id):
		return false
	if id == HEAVY_RIFLE and heavy_rifle_bought:
		return false
	return player.cash.balance >= PRICES[id]


## Takes the cash and grants the item. Returns false when the buy is refused.
func buy(id: String, player: Player) -> bool:
	if not can_buy(id, player):
		return false
	if not player.cash.spend(PRICES[id]):
		return false
	match id:
		ARMOUR:
			player.health.armour = ARMOUR_AMOUNT
		AMMO:
			var rifle := player.get_rifle()
			if rifle != null:
				rifle.weapon.reserve = WeaponStats.RESERVE
		HEAVY_RIFLE:
			heavy_rifle_bought = true
			var rifle := player.get_rifle()
			if rifle != null:
				rifle.weapon.damage = HEAVY_DAMAGE
				rifle.weapon.magazine_size = HEAVY_MAGAZINE
				rifle.weapon.magazine = HEAVY_MAGAZINE
				rifle.weapon.reserve = WeaponStats.RESERVE
				rifle.weapon.fire_interval = 60.0 / HEAVY_RATE
				rifle.weapon.cooldown = 0.0
				rifle.weapon.reload_left = 0.0
	return true
