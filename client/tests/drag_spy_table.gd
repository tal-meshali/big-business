## A table that records the plays it sends, for tests/hand_drag.gd.
extends "res://scripts/ui/table.gd"
var plays: Array = []
func _play_card(card_id: int, to_market: bool) -> void:
	plays.append([card_id, "market" if to_market else "portfolio"])
	super(card_id, to_market)
