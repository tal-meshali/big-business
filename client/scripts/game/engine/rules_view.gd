class_name RulesView
extends RefCounted
## What one seat may see (rules-spec section 10), a copy of
## server/src/engine/view.ts. The offline match host sends these to the
## table, and the bot decides from one, so hidden cards stay out of both.
## A view shares card and result Dictionaries with the state: copy before
## changing one.


## The view for a seat, or for a spectator when `viewer` is null.
static func player_view(state: Dictionary, viewer: Variant) -> Dictionary:
	var ended: bool = state["phase"] == "ended"
	var seats := []
	var all_seats: Array = state["seats"]
	for i in all_seats.size():
		var s: Dictionary = all_seats[i]
		var tokens := []
		for c in Rules.COMPANY_COUNT:
			if state["tokens"][c] == i:
				tokens.append(c)
		var view := {
			"id": s["id"],
			"name": s["name"],
			"isBot": s["isBot"],
			"connected": s["connected"],
			"handCount": s["hand"].size(),
			"portfolio": s["portfolio"].duplicate(),
			"bronze": s["bronze"],
			"gold": s["gold"],
			"tokens": tokens,
		}
		if (viewer != null and i == viewer) or ended:
			view["hand"] = s["hand"].duplicate()
		seats.append(view)
	var my_take: bool = viewer != null and viewer == state["active"] and state["phase"] == "take"
	var market := []
	for m in state["market"]:
		market.append({"card": m["card"], "coins": m["coins"]})
	return {
		"you": viewer,
		"seats": seats,
		"market": market,
		"supplyCount": state["supply"].size(),
		"removedCount": state["removed"].size(),
		"active": state["active"],
		"phase": state["phase"],
		"turn": state["turn"],
		"tookCompany": state["tookCompany"],
		"tokens": state["tokens"].duplicate(),
		"seq": state["seq"],
		"deadline": state["deadline"],
		"drawCost": Rules.draw_cost(state, viewer) if my_take else null,
		"legal": [] if viewer == null else Rules.legal_actions(state, viewer),
		"result": state["result"],
	}
