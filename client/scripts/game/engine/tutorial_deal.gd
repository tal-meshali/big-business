class_name TutorialDeal
extends RefCounted
## The tutorial's table: a game already under way, with three turns left for
## the learner. WHY mid-game (Tal, 2027-01-02): a full game is long, and from
## here everything can be seen at once: Portfolios, a Market with coins on
## it, regulator tokens, and dividend day close by.
##
## The learner leads Motors and wins whatever they do after the coached
## turns. `client/tests/e2e_tutorial.gd` plays every line to check that, so
## run it after any change here, to the rules or to RulesAuto.

## Seats in turn order; the learner is first and moves first.
## Shares are company indexes (Companies): 0 Solar, 1 Foods, 2 Freight,
## 3 Robotics, 4 Air, 5 Motors.
const SEATS := [
	{"portfolio": [5, 5, 5, 3], "hand": [5, 4, 1], "bronze": 8},
	{"portfolio": [4, 4, 5, 3], "hand": [2, 1, 2], "bronze": 6},
	{"portfolio": [2, 2, 5, 0], "hand": [0, 4, 5], "bronze": 6},
]
## [company, coins on it].
const MARKET := [[3, 2], [1, 1]]
## Drawn from the end.
const SUPPLY := [3, 2, 3, 1]
## A turn number at which the first seat is to move; nothing shows it.
const TURN := 16


## The state Rules.create_game would hold at this point. `defs` are three
## seat definitions ({id, name, isBot}), the learner's first.
## WHY "removed" holds every share not on the table: a real game at this
## point would show about ten more in the Portfolios, too many to take in.
static func make(defs: Array) -> Dictionary:
	var left := Rules.build_deck()
	var state := Rules.create_game(defs, 1, {"stepSeconds": 0})
	var seats := []
	for i in SEATS.size():
		var at: Dictionary = SEATS[i]
		seats.append({
			"id": defs[i]["id"],
			"name": defs[i]["name"],
			"isBot": defs[i]["isBot"],
			"connected": not defs[i]["isBot"],
			"hand": _shares(at["hand"], left),
			"portfolio": _shares(at["portfolio"], left),
			"bronze": at["bronze"],
			"gold": 0,
			"autoMoves": 0,
		})
	state["seats"] = seats
	state["market"] = []
	for slot in MARKET:
		state["market"].append({"card": _shares([slot[0]], left)[0], "coins": slot[1]})
	state["supply"] = _shares(SUPPLY, left)
	state["removed"] = left
	state["turn"] = TURN
	for c in Rules.COMPANY_COUNT:
		state["tokens"][c] = Rules.strict_leader(state, c)
	return state


## Takes one share of each company named out of `left`.
static func _shares(companies: Array, left: Array) -> Array:
	var out := []
	for company in companies:
		var at := left.find_custom(func(c: Dictionary) -> bool: return c["company"] == company)
		out.append(left.pop_at(at))
	return out
