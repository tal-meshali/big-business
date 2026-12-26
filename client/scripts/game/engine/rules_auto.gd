class_name RulesAuto
extends RefCounted
## Simple auto-move policy (rules-spec section 8.1), a copy of
## server/src/engine/auto.ts: plays for a human whose step timer runs out
## and for the tutorial's bots. Real-game bots use RulesBot.


static func _held_count(seat_state: Dictionary, company: int) -> int:
	var n := Rules.portfolio_count(seat_state, company)
	for c in seat_state["hand"]:
		if c["company"] == company:
			n += 1
	return n


## Deterministic default action for the active seat. The server always
## passes tie_break 0 (it cannot change the pick; kept to match auto.ts).
## Returns {} when there is no legal action.
static func auto_action(state: Dictionary, tie_break: float = 0.0) -> Dictionary:
	var seat: int = state["active"]
	var me: Dictionary = state["seats"][seat]
	var legal := Rules.legal_actions(state, seat)
	if legal.is_empty():
		return {}

	if state["phase"] == "take":
		var cost := Rules.draw_cost(state, seat)
		var can_draw: bool = state["supply"].size() > 0 and me["bronze"] >= cost
		var rich = null
		var best_score := -1
		for slot in state["market"]:
			if not Rules.can_take_market_card(state, seat, slot["card"]):
				continue
			var score: int = slot["coins"] * 100 + _held_count(me, slot["card"]["company"]) * 10 + floori(tie_break * 10)
			if score > best_score:
				best_score = score
				rich = slot
		if rich != null and rich["coins"] >= 2:
			return {"type": "take_market", "cardId": rich["card"]["id"]}
		if can_draw and cost <= 1:
			return {"type": "take_supply"}
		if rich != null:
			return {"type": "take_market", "cardId": rich["card"]["id"]}
		if can_draw:
			return {"type": "take_supply"}
		return legal[0]

	# Play step. A pair (or more) of one company goes to the Portfolio first,
	# the company we hold most of; tie -> larger company. Waits for a
	# non-empty Market so the tutorial's opening still shows a bot selling.
	if state["market"].size() > 0:
		var pair = null
		var pair_score := -1
		for card in me["hand"]:
			var held := _held_count(me, card["company"])
			if held < 2:
				continue
			var score: int = held * 100 + Rules.SHARES[card["company"]]
			if score > pair_score:
				pair_score = score
				pair = card
		if pair != null:
			return {"type": "play_portfolio", "cardId": pair["id"]}
	# A lone share of a company we are not collecting is sold (when allowed
	# and the Market is not crowded). Otherwise keep the company we hold most
	# of; tie -> larger company.
	if state["market"].size() < 4:
		var dump = null
		for card in me["hand"]:
			if card["company"] == state["tookCompany"]:
				continue
			if _held_count(me, card["company"]) == 1 and (dump == null or card["company"] < dump["company"]):
				dump = card
		if dump != null:
			return {"type": "play_market", "cardId": dump["id"]}
	var best = null
	var best_play := -1
	for card in me["hand"]:
		var score: int = _held_count(me, card["company"]) * 100 + Rules.SHARES[card["company"]] + floori(tie_break * 3)
		if score > best_play:
			best_play = score
			best = card
	if best != null:
		return {"type": "play_portfolio", "cardId": best["id"]}
	return legal[0]
