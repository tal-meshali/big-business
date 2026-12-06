class_name RulesBot
extends RefCounted
## Heuristic bot for real games (rules-spec section 8), a copy of
## server/src/engine/bot.ts; see that file for how it decides and why each
## tuning constant has its value. Timeouts and the tutorial use RulesAuto.
##
## The bot decides from the acting seat's view only (RulesView), so it
## cannot use hidden cards by accident.
##
## WHY the arithmetic is written out step by step: the server's bot must be
## matched to the last bit of a float, so each sum and product keeps the
## order bot.ts uses, and every division is a float division (GDScript
## divides two ints as ints). shared/golden/ checks the picks.

const FUTURE_FLOW := 1.2
const FUTURE_DISPERSION := 0.5
const SMALL_TABLE := 4
const SMALL_FUTURE_FLOW := 0.8
const SMALL_FUTURE_DISPERSION := 0.25
const HAND_RHO := 0.5
const NOISE := 0.1
const MAX_TERMS := 8
const STALL_RATIO := 3
const STALL_SLACK := 15
const KEEP_PACE := 0.3
const COMMIT_BONUS := 1
const PAIR_BONUS := 0.75


## The bot's move for the active seat. `rng` returns a float in [0, 1) per
## call (RulesRng.next), drawn once for each move the bot scores.
static func bot_action(state: Dictionary, rng: Callable) -> Dictionary:
	return bot_action_from_view(RulesView.player_view(state, state["active"]), rng)


## Decides from the acting seat's view. {} when there is no legal move.
static func bot_action_from_view(view: Dictionary, rng: Callable) -> Dictionary:
	var legal: Array = view["legal"]
	if legal.is_empty():
		return {}
	if legal.size() == 1:
		return legal[0]
	var model := _build_model(view)
	var hand := _hand_of(view)
	var stalled := _is_stalled(view)
	var commit: int = COMMIT_BONUS if _behind_keep_pace(view) else 0

	var scored := []
	if view["phase"] == "take":
		var bronze: int = view["seats"][model["me"]]["bronze"]
		for action in legal:
			if action["type"] == "take_supply":
				# Draw when the table keeps cycling Market shares, so the
				# Supply (and the game) always runs out.
				if stalled:
					return action
				var ev := 0.0
				for c in Rules.COMPANY_COUNT:
					var p: float = float(model["unseen"][c]) / model["unseenTotal"] if model["unseenTotal"] > 0 else 0.0
					if p <= 0:
						continue
					var counts: Array = model["mine"].duplicate()
					counts[c] += 1
					var with_draw := hand.duplicate()
					with_draw.append({"id": -1, "company": c})
					ev += p * _best_play(model, with_draw, counts, -1, false, commit, null)
				var cost: int = 0 if view["drawCost"] == null else view["drawCost"]
				scored.append({"action": action, "value": bronze - cost + ev})
			elif action["type"] == "take_market":
				var slot = null
				for s in view["market"]:
					if s["card"]["id"] == action["cardId"]:
						slot = s
				if slot == null:
					continue
				var counts: Array = model["mine"].duplicate()
				counts[slot["card"]["company"]] += 1
				var with_take := hand.duplicate()
				with_take.append(slot["card"])
				var v := _best_play(model, with_take, counts, slot["card"]["company"], false, commit, null)
				scored.append({"action": action, "value": bronze + slot["coins"] + v})
	else:
		var took: int = -1 if view["tookCompany"] == null else view["tookCompany"]
		# While stalled, keep the Market from growing so a draw becomes affordable.
		_best_play(model, hand, model["mine"].duplicate(), took, stalled, commit, scored)

	var best = null
	var best_value := -INF
	for s in scored:
		var v: float = s["value"] + NOISE * float(rng.call())
		if v > best_value:
			best_value = v
			best = s
	return best["action"] if best != null else legal[0]


# ---------------------------------------------------------------------------
# Model of what the seat can see
# ---------------------------------------------------------------------------

static func _zeros(n: int) -> Array:
	var out := []
	out.resize(n)
	out.fill(0)
	return out


static func _hand_of(view: Dictionary) -> Array:
	var seat: Dictionary = view["seats"][view["you"]]
	return seat["hand"].duplicate() if seat.has("hand") else []


static func _build_model(view: Dictionary) -> Dictionary:
	var n: int = view["seats"].size()
	var me: int = view["you"]
	var port := []
	var hand_count := []
	var mine := _zeros(Rules.COMPANY_COUNT)
	var seen := _zeros(Rules.COMPANY_COUNT)
	var market := _zeros(Rules.COMPANY_COUNT)
	for i in n:
		var row := _zeros(Rules.COMPANY_COUNT)
		var sv: Dictionary = view["seats"][i]
		for card in sv["portfolio"]:
			row[card["company"]] += 1
		for c in Rules.COMPANY_COUNT:
			seen[c] += row[c]
		port.append(row)
		hand_count.append(sv["handCount"])
	for c in Rules.COMPANY_COUNT:
		mine[c] = port[me][c]
	for card in _hand_of(view):
		mine[card["company"]] += 1
		seen[card["company"]] += 1
	for slot in view["market"]:
		market[slot["card"]["company"]] += 1
		seen[slot["card"]["company"]] += 1
	var unseen := _zeros(Rules.COMPANY_COUNT)
	var unseen_total := 0
	for c in Rules.COMPANY_COUNT:
		var u: int = maxi(0, Rules.SHARES[c] - seen[c])
		unseen[c] = u
		unseen_total += u
	var model := {"n": n, "me": me, "port": port, "handCount": hand_count, "mine": mine,
		"unseen": unseen, "unseenTotal": unseen_total, "market": market,
		"supply": view["supplyCount"], "own": [], "plain": []}
	for c in Rules.COMPANY_COUNT:
		# A take can add one share of a company to my holdings.
		var max_k: int = mine[c] + 1
		model["own"].append(_company_table(model, c, max_k, true))
		model["plain"].append(_company_table(model, c, max_k, false))
	return model


## True when Market takes far outnumber draws so far (public counters only).
static func _is_stalled(view: Dictionary) -> bool:
	var initial_supply: int = Rules.TOTAL_SHARES - Rules.REMOVED_SHARES - view["seats"].size() * Rules.HAND_SIZE
	var draws: int = initial_supply - view["supplyCount"]
	var takes: int = view["turn"] - 1 - draws
	return takes > STALL_RATIO * draws + STALL_SLACK


## True when the bot has kept on fewer than KEEP_PACE of its turns so far.
static func _behind_keep_pace(view: Dictionary) -> bool:
	var me: int = view["you"]
	var seat: Dictionary = view["seats"][me]
	# WHY floor of a float: the dividend is negative before the bot's first
	# turn, and GDScript's int division rounds toward zero, not down.
	var turns_played: int = floori(float(view["turn"] - 1 - me) / view["seats"].size()) + 1
	return seat["portfolio"].size() < floori(KEEP_PACE * turns_played)


# ---------------------------------------------------------------------------
# Distributions
# ---------------------------------------------------------------------------

## Binomial(k, p) as a probability array of length k + 1.
static func _binomial(k: int, p: float) -> Array:
	var out: Array = [1]
	for t in k:
		var nxt := _zeros(out.size() + 1)
		for j in out.size():
			var v = out[j]
			nxt[j] = nxt[j] + v * (1 - p)
			nxt[j + 1] = nxt[j + 1] + v * p
		out = nxt
	return out


## Beta-binomial(k, mean p, intra-hand correlation rho).
static func _beta_binomial(k: int, p: float, rho: float) -> Array:
	if rho <= 0 or p <= 0 or p >= 1:
		return _binomial(k, p)
	var scale := 1 / rho - 1
	var a := p * scale
	var b := (1 - p) * scale
	var out := []
	var sum := 0.0
	for x in k + 1:
		var v := 1.0
		for i in x:
			v *= ((a + i) * (k - i)) / (i + 1)
		for j in k - x:
			v *= b + j
		for t in k:
			v /= a + b + t
		out.append(v)
		sum += v
	for x in k + 1:
		out[x] = out[x] / sum
	return out


## Truncated Poisson(mean); the tail mass is folded into the last term.
static func _poisson(mean: float) -> Array:
	var out := []
	var term := exp(-mean)
	var sum := 0.0
	for k in MAX_TERMS:
		if k > 0:
			term = (term * mean) / k
		out.append(term)
		sum += term
	out[MAX_TERMS - 1] = out[MAX_TERMS - 1] + maxf(0.0, 1 - sum)
	return out


## Truncated negative binomial with the given mean and dispersion r.
static func _neg_binomial(mean: float, r: float) -> Array:
	if mean <= 0:
		return _poisson(0.0)
	var out := []
	var p := mean / (r + mean)
	var term := pow(r / (r + mean), r)
	var sum := 0.0
	for k in MAX_TERMS:
		if k > 0:
			term = (term * (k + r - 1) * p) / k
		out.append(term)
		sum += term
	out[MAX_TERMS - 1] = out[MAX_TERMS - 1] + maxf(0.0, 1 - sum)
	return out


static func _convolve(a: Array, b: Array) -> Array:
	var out := _zeros(a.size() + b.size() - 1)
	for i in a.size():
		var ai = a[i]
		if ai == 0:
			continue
		for j in b.size():
			out[i + j] = out[i + j] + ai * b[j]
	return out


# ---------------------------------------------------------------------------
# Company values
# ---------------------------------------------------------------------------

## Expected dividend value of company c for each holding k of mine
## (index k, 0..max_k). See companyTable in bot.ts.
static func _company_table(model: Dictionary, c: int, max_k: int, own_future: bool) -> Array:
	var n: int = model["n"]
	var me: int = model["me"]
	var q: float = float(model["unseen"][c]) / model["unseenTotal"] if model["unseenTotal"] > 0 else 0.0
	var small := n <= SMALL_TABLE
	var flow: float = (SMALL_FUTURE_FLOW if small else FUTURE_FLOW) * (model["supply"] * q + model["market"][c])
	var my_mean: float = flow / n if own_future else 0.0
	var opp_mean: float = (flow - my_mean) / (n - 1) if n > 1 else 0.0
	var future := _neg_binomial(opp_mean, SMALL_FUTURE_DISPERSION if small else FUTURE_DISPERSION)

	# Opponent final-count distributions (index = count) and P(F < k).
	var dists := []
	var by_hand_count := {}
	var size := max_k + MAX_TERMS + 1
	for i in n:
		if i == me:
			continue
		var hc: int = model["handCount"][i]
		if not by_hand_count.has(hc):
			by_hand_count[hc] = _convolve(_beta_binomial(hc, q, HAND_RHO), future)
		var d := _zeros(model["port"][i][c])
		d.append_array(by_hand_count[hc])
		if d.size() > size:
			size = d.size()
		dists.append(d)
	var below := []
	for d in dists:
		while d.size() < size:
			d.append(0)
		var cdf := []
		var acc = 0
		for k in size:
			cdf.append(acc)
			acc = acc + d[k]
		cdf.append(acc)
		below.append(cdf)
	var opp := dists.size()

	# P(some opponent is the unique leader with more than m shares), by m.
	var unique_max := _zeros(size)
	for k in range(1, size):
		var p = 0
		for i in opp:
			var term = dists[i][k]
			var j := 0
			while j < opp and term > 0:
				if j != i:
					term = term * below[j][k]
				j += 1
			p = p + term
		unique_max[k] = p
	var opp_leads_above := _zeros(size + 1)
	var m := size - 1
	while m >= 0:
		opp_leads_above[m] = opp_leads_above[m + 1] + (unique_max[m + 1] if m + 1 < size else 0)
		m -= 1

	# partial[i][m] = E[F_i * 1{F_i < m}]: what opponent i pays me when I lead with m.
	var partial := []
	for i in opp:
		var d: Array = dists[i]
		var row: Array = [0]
		var acc = 0
		for k in size:
			acc = acc + k * d[k]
			row.append(acc)
		partial.append(row)

	var mine := _poisson(my_mean)
	var table := []
	for k in max_k + 1:
		var recv = 0
		var pay = 0
		for f in mine.size():
			var pf: float = mine[f]
			var held := k + f
			recv = recv + pf * _received(held, size, opp, partial, below)
			if held > 0 and held < size:
				pay = pay + pf * held * opp_leads_above[held]
		table.append(Rules.GOLD_VALUE * recv - pay)
	return table


static func _received(m: int, size: int, opp: int, partial: Array, below: Array) -> Variant:
	if m <= 0:
		return 0
	var mm := mini(m, size)
	var total = 0
	for i in opp:
		var term = partial[i][mm]
		var j := 0
		while j < opp and term > 0:
			if j != i:
				term = term * below[j][mm]
			j += 1
		total = total + term
	return total


## Focus company: the one I hold most of (ties: the larger company).
static func _focus_of(counts: Array) -> int:
	var best := 0
	for c in range(1, Rules.COMPANY_COUNT):
		if counts[c] >= counts[best]:
			best = c
	return best


## Value of holding `counts` at game end.
static func _holdings_value(model: Dictionary, counts: Array) -> float:
	var focus := _focus_of(counts)
	var v := 0.0
	for c in Rules.COMPANY_COUNT:
		var t: Array = model["own"][c] if c == focus else model["plain"][c]
		v += t[maxi(0, mini(counts[c], t.size() - 1))]
	return v


## Best play-step value for a 4-card hand (see bestPlay in bot.ts). Pushes
## every candidate into `collect` when it is an Array.
static func _best_play(model: Dictionary, hand: Array, counts: Array, took: int, no_sell: bool, commit: int, collect: Variant) -> float:
	var keep := _holdings_value(model, counts)
	var focus := _focus_of(counts)
	var best := -INF
	for card in hand:
		var c: int = card["company"]
		var k: int = counts[c]
		counts[c] = k - 1
		var sold := _holdings_value(model, counts)
		counts[c] = k
		var pair: float = PAIR_BONUS if k >= 2 else 0.0
		var pv: float = keep + 0.01 * (keep - sold) + (commit if c == focus else 0) + pair
		if collect != null:
			collect.append({"action": {"type": "play_portfolio", "cardId": card["id"]}, "value": pv})
		if pv > best:
			best = pv
		if c == took or no_sell:
			continue
		if collect != null:
			collect.append({"action": {"type": "play_market", "cardId": card["id"]}, "value": sold})
		if sold > best:
			best = sold
	return best
