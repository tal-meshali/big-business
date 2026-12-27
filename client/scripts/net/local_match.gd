class_name LocalMatch
extends Node
## Plays the server's part on the phone for a game with no connection: one
## player against bots, or the tutorial (docs/design/offline-play.md 3.2).
## A copy of the timing in server/src/match/handler.ts and actions.ts: the
## get-ready countdown, bot think time, timeout moves at the deadline, a
## player who times out three times in a row handed to a bot, and nothing
## more once the game ends. Net owns it and relays its signals as its own
## view_updated / events_received, so the table cannot tell the difference.

signal view_ready(view: Dictionary)
signal events_ready(seq: int, events: Array)
signal refused(message: String)

## Same numbers as server/src/match/state.ts and actions.ts.
const GET_READY_MS := 4000
const BOT_THINK_MS := 900
const TUTORIAL_BOT_THINK_MS := 1800
const AUTO_MOVES_TO_BOT := 3
## server/src/match/protocol.ts: DEFAULT_PARAMS.stepSeconds and TUTORIAL_SEED.
const STEP_SECONDS := 30
const TUTORIAL_SEED := 20260928
const BOT_NAMES := ["Intern Ivy", "Analyst Avi", "Broker Bo", "Auditor Ada", "CEO Cal", "Investor Ines"]
## The player's seat id; bots are "bot:0", "bot:1"… as on the server.
const PLAYER_ID := "local:player"

var tutorial := false
## Tests only: the turn timer of a bot game, and how many times faster the
## bots think. Set before start() runs (Net.local_overrides).
var step_seconds := STEP_SECONDS
var speed := 1.0
var game: Dictionary = {}
## Epoch ms when the first turn may be played; 0 once play is on.
var _play_starts_at := 0
var _bot_act_at := 0
## The player's seat: wherever the deal put them, 0 in the tutorial.
var _seat := 0
## Moves the player sent, applied on the next frame as the server applies
## them on its next tick: the table never hears back inside its own call.
var _inbox: Array = []
## Bots draw from here (the server uses Math.random for its bots).
var _rng := RandomNumberGenerator.new()
## Epoch ms when the app went to the background; 0 while it is in front.
var _away_since := 0


## Seats the player and `bots` bots and deals. The tutorial ignores `bots`:
## it is always the fixed three-seat game the coach is written against.
func start(bots: int, player_name: String, is_tutorial: bool) -> void:
	tutorial = is_tutorial
	_rng.randomize()
	var defs: Array = [{"id": PLAYER_ID, "name": player_name, "isBot": false}]
	var seat_count := Rules.MIN_SEATS if tutorial else clampi(1 + bots, Rules.MIN_SEATS, Rules.MAX_SEATS)
	for i in seat_count - 1:
		defs.append({"id": "bot:%d" % i, "name": BOT_NAMES[i % BOT_NAMES.size()], "isBot": true})
	# WHY 31 bits: the server's seeds are Math.floor(Math.random() * 0x7fffffff).
	var game_seed := TUTORIAL_SEED if tutorial else _rng.randi_range(1, 0x7FFFFFFE)
	# WHY no countdown in the tutorial: its coach opens with a welcome card.
	var ready_ms := 0 if tutorial else GET_READY_MS
	var first_turn_at := _now() + ready_ms
	game = Rules.create_game(defs, game_seed, {"stepSeconds": 0 if tutorial else step_seconds}, first_turn_at)
	_play_starts_at = first_turn_at if ready_ms > 0 else 0
	# The deal shuffles the seats. WHY rotate in the tutorial: the learner
	# goes first so the coach can explain the opening draw (handler.ts).
	_seat = _player_seat()
	if tutorial and _seat > 0:
		var dealt: Array = game["seats"]
		game["seats"] = dealt.slice(_seat) + dealt.slice(0, _seat)
		_seat = 0
	_bot_act_at = first_turn_at + _think_ms()
	_inbox.clear()
	_send_view()


func _player_seat() -> int:
	var seats: Array = game["seats"]
	for i in seats.size():
		if seats[i]["id"] == PLAYER_ID:
			return i
	return 0


func is_over() -> bool:
	return game.is_empty() or game.get("phase") == "ended"


## A move from the player, applied on the next frame. Like the server's
## input.ts, a move of the wrong shape is refused before the rules see it.
func submit(action: Dictionary) -> void:
	if not _well_formed(action):
		refused.emit.call_deferred("bad action payload")
		return
	_inbox.append(action.duplicate(true))


## input.ts parseAction: one of the four types, with a whole non-negative
## cardId where the type needs one.
static func _well_formed(action: Dictionary) -> bool:
	var type = action.get("type")
	if type is String and type == "take_supply":
		return true
	if not (type is String and type in ["take_market", "play_portfolio", "play_market"]):
		return false
	var id = action.get("cardId")
	if not (id is float or id is int):
		return false
	var f := float(id)
	return is_finite(f) and f >= 0.0 and floorf(f) == f


## The player is the only one at this table, so a game left in the
## background waits for them: on return every clock moves on by the time
## away. WHY unlike the server: there nobody else is kept waiting. WHY not
## on focus loss: the table stays on screen under a notification shade,
## and its timer would run on while the game stood still.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:
		if _away_since == 0:
			_away_since = _now()
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		if _away_since == 0:
			return
		var gap := _now() - _away_since
		_away_since = 0
		if gap <= 0 or is_over():
			return
		_bot_act_at += gap
		if _play_starts_at > 0:
			_play_starts_at += gap
		if int(game["deadline"]) > 0:
			game["deadline"] = int(game["deadline"]) + gap
		_send_view()


func _process(_delta: float) -> void:
	# Nothing moves while the player is away (_notification).
	if is_over() or _away_since > 0:
		return
	var now := _now()
	# Get ready: nobody acts until the countdown ends.
	if _play_starts_at > 0:
		if now < _play_starts_at:
			for _a in _inbox:
				refused.emit("the game has not started yet")
			_inbox.clear()
			return
		_play_starts_at = 0
		_send_view()
	# The player's moves.
	var moves := _inbox
	_inbox = []
	for action in moves:
		if is_over():
			break
		if not _apply(_seat, action, "player"):
			refused.emit("illegal action")
	if is_over():
		return
	# Bots and timeouts.
	var active: Dictionary = game["seats"][game["active"]]
	if active["isBot"] and now >= _bot_act_at:
		# WHY two bots: the tutorial's coach is written against the simple
		# policy with tie-break 0 (handler.ts), real games use the heuristic bot.
		var action := RulesAuto.auto_action(game, 0.0) if tutorial else RulesBot.bot_action(game, _rng.randf)
		if not _apply(game["active"], action, "bot"):
			_stuck(action)
	elif not active["isBot"] and int(game["deadline"]) > 0 and now >= int(game["deadline"]):
		if not _apply(game["active"], RulesAuto.auto_action(game), "timeout"):
			_stuck({})


## A bot or timeout move the rules refused (none should be): try the first
## legal move instead, so the game cannot hang on a frame-by-frame retry.
func _stuck(refused_action: Dictionary) -> void:
	var legal := Rules.legal_actions(game, game["active"])
	push_error("offline game: a %s move was refused; playing the first legal one" % refused_action.get("type", "timeout"))
	if legal.is_empty() or not _apply(game["active"], legal[0], "bot"):
		# Nothing playable: wait a think time rather than spin.
		_bot_act_at = _now() + _think_ms()
		if int(game["deadline"]) > 0:
			game["deadline"] = _now() + step_seconds * 1000


## actions.ts apply(): false when the rules refuse the move.
func _apply(seat: int, action: Dictionary, source: String) -> bool:
	var result := Rules.apply_action(game, seat, action, _now(), source != "player")
	if result.has("error"):
		push_warning("offline game refused %s from seat %d: %s" % [action.get("type", "?"), seat, result["error"]])
		return false
	game = result["state"]
	# A player who keeps timing out is handed to a bot, until they play a
	# turn themselves. A forfeit is final (it never sends another move).
	var me: Dictionary = game["seats"][seat]
	if not me["isBot"] and int(me["autoMoves"]) >= AUTO_MOVES_TO_BOT:
		me["isBot"] = true
	elif me["isBot"] and source == "player":
		me["isBot"] = false
	events_ready.emit(int(game["seq"]), _as_sent(result["events"]))
	_send_view()
	if not is_over():
		_bot_act_at = _now() + _think_ms()
	return true


## views.ts sendViews(): the player's view, with no moves during get-ready.
func _send_view() -> void:
	var view := RulesView.player_view(game, _seat)
	var starts_in := maxi(0, _play_starts_at - _now())
	view["startsInMs"] = starts_in
	if starts_in > 0:
		view["legal"] = []
		view["drawCost"] = null
	view_ready.emit(_as_sent(view))


## WHY the JSON round trip: the table gets exactly the types a server
## message has (every number a float), so there is one code path to test.
## The regulator-chip bug in PR #11 came from that difference.
static func _as_sent(value: Variant) -> Variant:
	return JSON.parse_string(JSON.stringify(value))


func _think_ms() -> int:
	return int((TUTORIAL_BOT_THINK_MS if tutorial else BOT_THINK_MS) / speed)


static func _now() -> int:
	return int(Time.get_unix_time_from_system() * 1000.0)
