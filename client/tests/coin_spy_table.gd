## A table that records where each coin flies, for tests/coin_targets.gd.
extends "res://scripts/ui/table.gd"
var coin_log: Array = []
var recording := false
func _coin_flight(from: Vector2, to: Vector2, delay: float = 0.0, land_r: float = 0.0, on_land: Callable = Callable()) -> void:
	if recording:
		coin_log.append({"from": from, "to": to})
	super(from, to, delay, land_r, on_land)
