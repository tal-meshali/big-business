class_name Rules
extends RefCounted
## The rules engine, a GDScript copy of server/src/engine/game.ts (and the
## constants of companies.ts), so the app can run a whole game on its own
## when it is offline (docs/design/offline-play.md).
##
## Pure functions over plain data: a game state is a Dictionary with the
## same keys as the server's GameState, cards are {id, company}, and actions
## are {type, cardId}. Results must match the server's exactly; the recorded
## games in shared/golden/ prove it (client/tests/golden.gd). A rule change
## goes into game.ts and here in the same pull request.
##
## Events and views share card and result Dictionaries with the state they
## came from (as on the server): copy before changing one.
##
## WHY errors are returned, not thrown: GDScript has no exceptions. A call
## that the server answers with RulesError returns {"error": message}.

const COMPANY_COUNT := 6
## Shares of each company, by company id (companies.ts).
## WHY its own copy and not Companies.DATA: the engine mirrors the server's
## engine file for file, and the golden games check these counts.
const SHARES := [5, 6, 7, 8, 9, 10]
const TOTAL_SHARES := 45
const REMOVED_SHARES := 5
const HAND_SIZE := 3
const STARTING_COINS := 10
const MIN_SEATS := 3
const MAX_SEATS := 7
const GOLD_VALUE := 3


# ---------------------------------------------------------------------------
# Setup
# ---------------------------------------------------------------------------

## The 45-card share set. Card ids are stable across games.
static func build_deck() -> Array:
	var cards := []
	var id := 0
	for c in COMPANY_COUNT:
		for s in SHARES[c]:
			cards.append({"id": id, "company": c})
			id += 1
	return cards


## A new game from seat definitions ({id, name, isBot}). `options` may hold
## stepSeconds (default 30); `now` is epoch ms, 0 for no deadlines. Returns
## the state, or {"error": ...}.
static func create_game(seat_defs: Array, game_seed: int, options: Dictionary = {}, now: int = 0) -> Dictionary:
	if seat_defs.size() < MIN_SEATS or seat_defs.size() > MAX_SEATS:
		return {"error": "need %d-%d seats, got %d" % [MIN_SEATS, MAX_SEATS, seat_defs.size()]}
	var rng := RulesRng.new(game_seed)
	var deck := RulesRng.shuffle(build_deck(), rng)
	var removed := deck.slice(0, REMOVED_SHARES)
	deck = deck.slice(REMOVED_SHARES)

	# Randomise seat order.
	var order := RulesRng.shuffle(seat_defs.duplicate(), rng)
	var seats := []
	for d in order:
		seats.append({
			"id": d["id"],
			"name": d["name"],
			"isBot": d["isBot"],
			"connected": not d["isBot"],
			"hand": deck.slice(0, HAND_SIZE),
			"portfolio": [],
			"bronze": STARTING_COINS,
			"gold": 0,
			"autoMoves": 0,
		})
		deck = deck.slice(HAND_SIZE)

	var state := {
		"seed": game_seed,
		"options": {"stepSeconds": int(options.get("stepSeconds", 30))},
		"supply": deck,
		"removed": removed,
		"market": [],
		"seats": seats,
		"active": 0,
		"phase": "take",
		"turn": 1,
		"tookCompany": null,
		"tokens": [null, null, null, null, null, null],
		"seq": 0,
		"deadline": 0,
		"result": null,
	}
	state["deadline"] = _next_deadline(state, now)
	return state


static func _next_deadline(state: Dictionary, now: int) -> int:
	var step: int = state["options"]["stepSeconds"]
	if step <= 0 or now <= 0:
		return 0
	return now + step * 1000


# ---------------------------------------------------------------------------
# Queries
# ---------------------------------------------------------------------------

## Coins the seat must place onto the Market to draw from the Supply.
static func draw_cost(state: Dictionary, seat: int) -> int:
	var cost := 0
	for slot in state["market"]:
		if state["tokens"][slot["card"]["company"]] != seat:
			cost += 1
	return cost


static func can_take_market_card(state: Dictionary, seat: int, card: Dictionary) -> bool:
	return state["tokens"][card["company"]] != seat


static func _find_in_hand(seat_state: Dictionary, card_id: int) -> int:
	var hand: Array = seat_state["hand"]
	for i in hand.size():
		if hand[i]["id"] == card_id:
			return i
	return -1


static func _find_in_market(state: Dictionary, card_id: int) -> int:
	var market: Array = state["market"]
	for i in market.size():
		if market[i]["card"]["id"] == card_id:
			return i
	return -1


static func legal_actions(state: Dictionary, seat: int) -> Array:
	var out := []
	if state["phase"] == "ended" or seat != state["active"]:
		return out
	if seat < 0 or seat >= state["seats"].size():
		return out
	var me: Dictionary = state["seats"][seat]
	if state["phase"] == "take":
		if state["supply"].size() > 0 and me["bronze"] >= draw_cost(state, seat):
			out.append({"type": "take_supply"})
		for slot in state["market"]:
			if can_take_market_card(state, seat, slot["card"]):
				out.append({"type": "take_market", "cardId": slot["card"]["id"]})
	else:
		for card in me["hand"]:
			out.append({"type": "play_portfolio", "cardId": card["id"]})
			if card["company"] != state["tookCompany"]:
				out.append({"type": "play_market", "cardId": card["id"]})
	return out


static func is_legal(state: Dictionary, seat: int, action: Dictionary) -> bool:
	for a in legal_actions(state, seat):
		if a["type"] != action.get("type"):
			continue
		if a["type"] == "take_supply":
			return true
		if action.has("cardId") and a["cardId"] == action["cardId"]:
			return true
	return false


# ---------------------------------------------------------------------------
# Apply
# ---------------------------------------------------------------------------

## Applies an action for a seat. Returns {"state", "events"} with a new state
## (the input is not changed), or {"error": ...} for an illegal action.
static func apply_action(input: Dictionary, seat: int, action: Dictionary, now: int = 0, auto: bool = false) -> Dictionary:
	if not is_legal(input, seat, action):
		return {"error": "illegal action %s for seat %d in phase %s" % [action.get("type"), seat, input["phase"]]}
	var state: Dictionary = input.duplicate(true)
	var events := []
	var me: Dictionary = state["seats"][seat]

	match action["type"]:
		"take_supply":
			# Market shares that took a coin, so clients animate only those
			# (none lands on a share of a company whose regulator token you hold).
			var paid := []
			for slot in state["market"]:
				if state["tokens"][slot["card"]["company"]] != seat:
					slot["coins"] += 1
					paid.append(slot["card"]["id"])
			var cost := paid.size()
			me["bronze"] -= cost
			var card = state["supply"].pop_back()
			me["hand"].append(card)
			# A drawn share may be sold to the Market this turn (D22).
			state["tookCompany"] = null
			events.append({"type": "took_supply", "seat": seat, "cost": cost, "paid": paid})
		"take_market":
			var idx := _find_in_market(state, action["cardId"])
			var slot: Dictionary = state["market"].pop_at(idx)
			me["bronze"] += slot["coins"]
			me["hand"].append(slot["card"])
			state["tookCompany"] = slot["card"]["company"]
			events.append({"type": "took_market", "seat": seat, "card": slot["card"], "coins": slot["coins"]})
		"play_portfolio":
			var card = me["hand"].pop_at(_find_in_hand(me, action["cardId"]))
			me["portfolio"].append(card)
			events.append({"type": "played", "seat": seat, "card": card, "to": "portfolio"})
		"play_market":
			var card = me["hand"].pop_at(_find_in_hand(me, action["cardId"]))
			state["market"].append({"card": card, "coins": 0})
			events.append({"type": "played", "seat": seat, "card": card, "to": "market"})

	state["seq"] += 1

	if state["phase"] == "take":
		state["phase"] = "play"
		state["deadline"] = _next_deadline(state, now)
		events.append({"type": "step", "seat": seat, "phase": "play", "turn": state["turn"]})
		return {"state": state, "events": events}

	# End of the play step: tokens, then either end the game or the turn.
	me["autoMoves"] = me["autoMoves"] + 1 if auto else 0
	_update_tokens(state, events)
	state["tookCompany"] = null

	if state["supply"].is_empty():
		_end_game(state, events)
		return {"state": state, "events": events}

	state["active"] = (state["active"] + 1) % state["seats"].size()
	state["phase"] = "take"
	state["turn"] += 1
	state["deadline"] = _next_deadline(state, now)
	events.append({"type": "step", "seat": state["active"], "phase": "take", "turn": state["turn"]})
	return {"state": state, "events": events}


static func portfolio_count(seat_state: Dictionary, company: int) -> int:
	var n := 0
	for c in seat_state["portfolio"]:
		if c["company"] == company:
			n += 1
	return n


## Seat with strictly the most Portfolio shares of a company, or null.
static func strict_leader(state: Dictionary, company: int) -> Variant:
	var best := -1
	var best_count := 0
	var tied := false
	for s in state["seats"].size():
		var n := portfolio_count(state["seats"][s], company)
		if n > best_count:
			best_count = n
			best = s
			tied = false
		elif n == best_count and n > 0:
			tied = true
	if best < 0 or tied:
		return null
	return best


static func _update_tokens(state: Dictionary, events: Array) -> void:
	for c in COMPANY_COUNT:
		var leader = strict_leader(state, c)
		var holder = state["tokens"][c]
		if leader != null and leader != holder:
			state["tokens"][c] = leader
			events.append({"type": "token_moved", "company": c, "from": holder, "to": leader})


# ---------------------------------------------------------------------------
# End of game and dividends
# ---------------------------------------------------------------------------

static func _end_game(state: Dictionary, events: Array) -> void:
	var hands := []
	for s in state["seats"]:
		hands.append(s["hand"].duplicate())
		s["portfolio"].append_array(s["hand"])
		s["hand"] = []
	events.append({"type": "hands_revealed", "hands": hands})
	state["phase"] = "ended"
	state["deadline"] = 0
	state["result"] = compute_dividends(state)
	events.append({"type": "game_ended", "result": state["result"]})


## Simultaneous dividend resolution (rules-spec section 6). Changes the
## seats' coins and returns the breakdown.
static func compute_dividends(state: Dictionary) -> Dictionary:
	var seats: Array = state["seats"]
	var n := seats.size()
	var companies := []
	var owed := []  # owed[from][to]
	for i in n:
		var row := []
		row.resize(n)
		row.fill(0)
		owed.append(row)

	for c in COMPANY_COUNT:
		var majority = strict_leader(state, c)
		var payments := []
		if majority != null:
			for s in n:
				if s == majority:
					continue
				var shares := portfolio_count(seats[s], c)
				if shares > 0:
					payments.append({"from": s, "to": majority, "coins": shares})
					owed[s][majority] += shares
		companies.append({"company": c, "majority": majority, "payments": payments})

	# Pay from bronze only, using pre-dividend balances; shortfalls are
	# resolved in creditor (seat) order, one coin at a time.
	var received := []
	received.resize(n)
	received.fill(0)
	for from in n:
		var seat: Dictionary = seats[from]
		var budget: int = seat["bronze"]
		var row: Array = owed[from]
		var remaining := 0
		for to in n:
			remaining += row[to]
		while remaining > 0 and budget > 0:
			for to in n:
				if budget <= 0:
					break
				if row[to] > 0:
					row[to] -= 1
					remaining -= 1
					budget -= 1
					received[to] += 1
		seat["bronze"] = budget
	for i in n:
		seats[i]["gold"] += received[i]

	# Scores and ranks. Tie-breaks: more gold, then fewer Portfolio shares.
	var scores := []
	for i in n:
		var s: Dictionary = seats[i]
		scores.append({"seat": i, "bronze": s["bronze"], "gold": s["gold"],
			"score": s["bronze"] + s["gold"] * GOLD_VALUE, "rank": 0})
	var order := _sorted_scores(scores, seats)
	var rank := 0
	for i in order.size():
		var cur: Dictionary = order[i]
		var same_as_prev := false
		if i > 0:
			var prev: Dictionary = order[i - 1]
			same_as_prev = prev["score"] == cur["score"] and prev["gold"] == cur["gold"] \
				and seats[prev["seat"]]["portfolio"].size() == seats[cur["seat"]]["portfolio"].size()
		if not same_as_prev:
			rank = i + 1
		cur["rank"] = rank
	return {"companies": companies, "scores": scores}


## A stable sort, best first, as JavaScript's Array.sort is.
## WHY not sort_custom: it is not stable. Equal entries share a rank either
## way, but a stable sort keeps the two engines easy to compare.
static func _sorted_scores(scores: Array, seats: Array) -> Array:
	var out := []
	for s in scores:
		var at := out.size()
		while at > 0 and _score_before(s, out[at - 1], seats):
			at -= 1
		out.insert(at, s)
	return out


static func _score_before(a: Dictionary, b: Dictionary, seats: Array) -> bool:
	if a["score"] != b["score"]:
		return a["score"] > b["score"]
	if a["gold"] != b["gold"]:
		return a["gold"] > b["gold"]
	return seats[a["seat"]]["portfolio"].size() < seats[b["seat"]]["portfolio"].size()
