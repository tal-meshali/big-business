## A table that records where each coin flies, for tests/coin_targets.gd.
extends "res://scripts/ui/table.gd"
var coin_log: Array = []
var recording := false
func _fly_coin(from: Vector2, to: Vector2, gold: bool = false, delay: float = 0.0) -> void:
	if recording:
		coin_log.append({"from": from, "to": to})
	super(from, to, gold, delay)
func _throw_coin_onto(from: Vector2, share: CardView, delay: float = 0.0) -> void:
	if recording:
		coin_log.append({"from": from, "to": _center_of(share)})
	super(from, share, delay)
