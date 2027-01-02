extends Node
## Autoload "Net": owns the Nakama client, session and socket, and turns
## match messages into typed signals. Everything game-related goes through
## here so scenes never touch the Nakama API directly.

signal connected
signal connection_failed(reason: String)
signal lobby_updated(lobby: Dictionary)
signal view_updated(view: Dictionary)
signal events_received(seq: int, events: Array)
signal server_error(message: String)
signal match_left
signal emote_shown(seat: int, emote: String)
signal player_forfeited(seat: int)
## What the finished game paid you; arrives shortly after its last view.
signal earnings_received(earnings: Dictionary)
signal reconnecting(attempt: int)
signal reconnected
## True once quiet reconnects have failed for a while (no network, or the
## server is down); false again when the socket is back. Only the lobby
## shows it: until then a drop is repaired without telling the player.
signal offline_changed(is_offline: bool)
## A friend invited us to a private room, live over the socket or found as a
## persistent notification on connect. Also queued in `pending_invites`.
signal invite_received(from_name: String, code: String)
## Linking a provider found it already belongs to another account (a
## reinstall), so we signed in to that account instead.
signal account_switched(provider_name: String)
## The server's Remote Config arrived and `RemoteConfig` now reflects it.
signal remote_config_updated
## The room's custom deck (CardArt.room_deck) or its pictures changed; cards redraw.
signal custom_deck_changed
## The account's coin balance (`coins`) changed.
signal coins_changed(coins: int)
## A purchase arrived and take_purchase_news() has it. Whichever page the
## player is looking at takes it and thanks them.
signal purchases_arrived
## The account's avatar (`look`) changed.
signal look_changed

## Reconnect attempts made quietly before the lobby says it is offline.
## WHY: a socket dropped while the phone sits idle usually comes back on the
## first or second try; the player should not see that (Tal, 2026-11-28).
const QUIET_TRIES := 4
## Seconds of failed attempts after which the lobby says so, whatever the
## count (the backoff may have started long after a reconnect that just
## got through).
const QUIET_SECONDS := 12.0
## Longest wait between reconnect attempts outside a game, in seconds.
const RECONNECT_MAX_WAIT := 30.0
## Longest wait between attempts in a game, where the table waits on it.
const RECONNECT_MAX_WAIT_IN_GAME := 5.0
## Seconds between socket heartbeats, and how long one may go unanswered.
## WHY: a socket the network dropped silently (Wi-Fi gone to sleep, a NAT
## or proxy forgetting an idle connection) still reads as open, and nothing
## notices until the player taps PLAY. A ping that gets no pong finds it.
const HEARTBEAT_SECONDS := 20.0
const HEARTBEAT_TIMEOUT := 8.0
## Seconds a socket may take to open before the attempt counts as failed.
const SOCKET_CONNECT_TIMEOUT := 8.0
## Seconds a purchase sync may take. WHY longer than Nakama's 3: the server
## asks RevenueCat first and gives it 5.
const STORE_TIMEOUT := 12
## The store products behind the unlocks sold for money.
const UNLOCK_PRODUCTS := {"founder": "bb_founder", "plus": "bb_plus_monthly"}
## Waits before asking again about a payment that may still arrive.
const FOLLOW_SECONDS := [3.0, 6.0, 12.0, 30.0, 60.0, 120.0, 300.0]
## What a tap that needs the server hears when it cannot be reached.
const UNREACHABLE_TEXT := "Could not reach the server. Try again in a moment."
## What the player sees when the server refuses the sign-in itself.
const SIGN_IN_REFUSED_TEXT := "Could not sign in. Try again later."
## The heartbeat's answer time in use (tests shorten it).
var heartbeat_timeout := HEARTBEAT_TIMEOUT
const SETTINGS_PATH := "user://net.cfg"
## The last get_profile answer, with the account it belongs to (cached_profile).
const PROFILE_CACHE_PATH := "user://profile.json"
## A bot game seats the player with 2 to 4 bots (server quick_play botCount).
const MIN_BOTS := 2
const MAX_BOTS := 4
const DEFAULT_BOTS := 2
const DEFAULT_PORT := 7350
## Nakama friend state 3 is "blocked by me".
const FRIEND_STATE_BLOCKED := 3

var host: String = "127.0.0.1"
var port: int = DEFAULT_PORT
var scheme: String = "http"
var server_key: String = "defaultkey"

var client: NakamaClient
## The same server with STORE_TIMEOUT.
var _store_client: NakamaClient
var session: NakamaSession
var socket: NakamaSocket
var match_id: String = ""
## Code of the private room we are in ("" otherwise); the server wants it
## with every join, including a rejoin after a reconnect.
var room_code: String = ""
## The latest view of the current match ({} outside a game).
## WHY: the lobby changes scene on the first view, so the table would
## otherwise miss it and sit empty until the first move, or until the
## timer ran out when you move first.
var last_view: Dictionary = {}
## The earnings receipt of the current match once it has ended ({} before).
## WHY kept: it can arrive while the dividends are still animating, before
## the table is ready to offer it.
var last_earnings: Dictionary = {}
var user_id: String = ""
var display_name: String = ""
## False until the server has said the player picked the account's name
## (it starts with a random one), so nothing shows that name as theirs.
## Set by the lobby from the account's answer and kept in the settings, so
## the next launch and an offline one know it too.
var named: bool = false
## True once the player has been through the welcome screen (WelcomeScreen)
## or has a name, so it shows on a first launch only. Kept in the settings.
var welcomed: bool = false
## True after a tutorial that was played to its end and won. The lobby
## reads it once, to greet the player by it.
var tutorial_won: bool = false
## The account's swag tier (SwagTier.FOUNDER, SwagTier.DESIGNER or ""), from
## get_profile, and from the saved profile until it answers (cached_profile).
var swag: String = ""
## Coins the account can spend, as the server last said. Set through set_coins.
var coins := 0
## What the account owned at the last answer from the store RPCs; null before one.
var _owned = null
var _news := {}
## Coin purchases already in the news, by purchase id: the server repeats
## them for a minute in case an answer got lost.
var _told := {}
## The server's time of the newest store answer: a slow, older one must not
## bring back what was.
var _store_at := 0.0
## Counts sign-ins to another account, whose answers are not for this one.
var _account_no := 0
## Counts the runs of _follow_purchases; only the newest goes on.
var _follow_no := 0
## Counts what AvatarApi writes, at the sending and at the answer.
var avatar_writes := 0
## What the account's avatar wears (AvatarLook). Kept in the settings, so
## the lobby shows it before the server has answered and while offline.
var look: Dictionary = {}
## True while the current match is the tutorial (coach overlay on).
var tutorial_mode: bool = false
## True while the current match is a game against bots (play_bots), so Play
## again can start the same kind of game; bot_count holds its size.
var bots_game: bool = false
## Sign-in provider used last ("apple", "google" or "" for the device id),
## persisted so the next launch tries it first when a token is available.
var provider: String = ""
## How many bots the last bot game had; the picker opens on it.
var bot_count: int = DEFAULT_BOTS
## Players muted locally (user id -> true), saved in SETTINGS_PATH.
var muted: Dictionary = {}
## Players this account has blocked (user id -> true), loaded from the
## server's friends list on connect so blocks survive reinstalls too.
var blocked: Dictionary = {}
var _reconnect_attempts: int = 0
## Counts leave_match calls, so a reconnect can tell the player left the
## game while it was trying.
var _leave_count: int = 0
## A sign_in under way, and whether another was asked for meanwhile.
var _signing_in := false
var _sign_in_again := false
## The match a join was last asked for, and _leave_count at the time: the
## messages of a join the player has since backed out of are not theirs.
var _joining_id: String = ""
var _joining_leaves: int = 0
var _closing: bool = false
var _reconnecting: bool = false
## Set to cut a reconnect's wait short (app resumed, or a tap needs it now).
var _retry_soon: bool = false
## True while the connection is down and quiet retries have run out
## (offline_changed); the lobby shows it.
var offline: bool = false
## The game played on this phone with no server (LocalMatch), or null. While
## it runs, match_id stays empty: nothing reconnects to it or rejoins it.
var local_game: LocalMatch = null
## True once the server could not be reached through the quiet retries,
## or refused the sign-in, until a sign-in gets through: the lobby offers
## games on the phone meanwhile.
var unreachable: bool = false
## Tests only: LocalMatch properties (speed, step_seconds) for the next games.
var local_overrides: Dictionary = {}
## When the last sign-in outside a reconnect started (ticks, ms), and when
## the one that failed did (-1 if none since a connection). keep_trying
## counts its quiet time from there: on a network that hangs, that sign-in
## already waited seconds.
var _sign_in_started := -1
var _failed_since := -1
## The start keep_trying hands to the reconnect it begins; -1 otherwise.
var _quiet_from := -1
## The last sign-in was answered with a refusal (bad key, banned account),
## not lost to the network: retrying will not help.
var last_refused: bool = false
## Counts heartbeat pings, so only the latest one clears _pinging.
var _ping_id: int = 0
## When the last reconnect got through and how many attempts it had taken.
## WHY: a socket that opens and drops at once must not restart the backoff
## at half a second every time.
var _last_reconnect_ms: int = -100000
var _last_attempts: int = 0
## The server address changed while a reconnect ran: its next attempt
## signs in to the new one.
var _new_server: bool = false
var _heartbeat: Timer
## A heartbeat ping is out and not answered yet.
var _pinging: bool = false
## True while the server holds a newer name than the session token carries.
var _identity_stale: bool = false


func _ready() -> void:
	_load_settings()
	CardArt.load_settings()
	connected.connect(_on_connected_social)
	connected.connect(_on_connected_services)
	_heartbeat = Timer.new()
	_heartbeat.wait_time = HEARTBEAT_SECONDS
	_heartbeat.timeout.connect(_beat)
	add_child(_heartbeat)
	_heartbeat.start()


func _load_settings() -> void:
	# Exported apps only: tests and editor runs stay on the local server.
	if OS.has_feature("template") and not AppInfo.SERVER_ADDRESS.is_empty():
		set_server_address(AppInfo.SERVER_ADDRESS)
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		# WHY: a saved server is kept only while the build's default is the
		# one it was saved under. When a new build moves the default (a server
		# move, docs/home-server.md), players follow it instead of staying on
		# the old address they never chose.
		# "" and not null: with null, Godot logs an error for a file saved
		# before this key existed.
		var saved_default: Variant = cfg.get_value("server", "default", "")
		if not OS.has_feature("template") or AppInfo.SERVER_ADDRESS.is_empty() \
				or saved_default == AppInfo.SERVER_ADDRESS:
			host = cfg.get_value("server", "host", host)
			port = cfg.get_value("server", "port", port)
			scheme = cfg.get_value("server", "scheme", scheme)
		display_name = cfg.get_value("player", "name", "")
		named = bool(cfg.get_value("player", "named", false))
		welcomed = bool(cfg.get_value("player", "welcomed", false))
		for id in cfg.get_value("social", "muted", PackedStringArray()):
			muted[String(id)] = true
		provider = String(cfg.get_value("player", "provider", ""))
		look = AvatarLook.normalize(cfg.get_value("player", "look", {}))
		var bots: Variant = cfg.get_value("play", "bots", DEFAULT_BOTS)
		if bots is int or bots is float:
			bot_count = clampi(int(bots), MIN_BOTS, MAX_BOTS)


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("server", "host", host)
	cfg.set_value("server", "port", port)
	cfg.set_value("server", "scheme", scheme)
	cfg.set_value("server", "default", AppInfo.SERVER_ADDRESS)
	cfg.set_value("player", "name", display_name)
	cfg.set_value("player", "named", named)
	cfg.set_value("player", "welcomed", welcomed)
	cfg.set_value("player", "provider", provider)
	cfg.set_value("player", "look", look)
	cfg.set_value("social", "muted", PackedStringArray(muted.keys()))
	cfg.set_value("play", "bots", bot_count)
	cfg.save(SETTINGS_PATH)


## Parses what the player typed in the lobby's server field:
## "127.0.0.1" or "host:7350" (plain http, port 7350 unless given), or a
## URL such as "https://play.example.com" (port 443 unless given), which is
## how the TLS deployment in docs/deploy.md is reached.
static func parse_address(text: String) -> Dictionary:
	var t := text.strip_edges()
	var out := {"scheme": "http", "host": "127.0.0.1", "port": DEFAULT_PORT}
	var sep := t.find("://")
	if sep >= 0:
		out["scheme"] = "https" if t.substr(0, sep).to_lower() == "https" else "http"
		out["port"] = 443 if out["scheme"] == "https" else 80
		t = t.substr(sep + 3)
	var slash := t.find("/")
	if slash >= 0:
		t = t.substr(0, slash)
	var colon := t.rfind(":")
	if colon > 0 and t.substr(colon + 1).is_valid_int():
		out["port"] = int(t.substr(colon + 1))
		t = t.substr(0, colon)
	if not t.is_empty():
		out["host"] = t
	return out


func set_server_address(text: String) -> void:
	var a := parse_address(text)
	scheme = a["scheme"]
	host = a["host"]
	port = a["port"]


## The server as the lobby field shows it: a bare host for the local
## default, a URL otherwise.
func server_address() -> String:
	if scheme == "http" and port == DEFAULT_PORT:
		return host
	var default_port := 443 if scheme == "https" else 80
	return "%s://%s%s" % [scheme, host, "" if port == default_port else ":%d" % port]


func is_connected_to_server() -> bool:
	return socket != null and socket.is_connected_to_host()


## Authenticate with a persistent device id and open the realtime socket.
## `connect_preferred` tries the remembered social provider first.
func connect_to_server() -> bool:
	if not _reconnecting:
		_sign_in_started = Time.get_ticks_msec()
	_make_client()
	var device_id := OS.get_unique_id()
	if device_id.is_empty():
		device_id = _persistent_device_id()
	# WHY no username: a new account gets a random one from the server and
	# the player picks theirs in the name step (NamesApi), under its rules.
	session = await client.authenticate_device_async(device_id, null, true)
	if session.is_exception():
		last_refused = _auth_refused(session.get_exception())
		_fail("auth failed: %s" % session.get_exception().message)
		return false
	# A token issued just now carries the current name.
	_identity_stale = false
	last_refused = false
	return await _open_socket()


## Creates the client for the current host settings.
func _make_client() -> void:
	var key := server_key
	if scheme == "https" and not AppInfo.SERVER_KEY.is_empty():
		key = AppInfo.SERVER_KEY
	# WHY no threads: a threaded HTTPRequest whose server stops answering
	# mid-request spins in its worker, and when the timeout fires the main
	# thread waits for that worker forever (Thread.wait_to_finish), which
	# froze the whole app on iPhone. Polled on the main thread instead, a
	# timeout just closes the connection.
	Nakama.get_client_adapter().use_threads = false
	client = Nakama.create_client(key, host, port, scheme, Nakama.DEFAULT_TIMEOUT, NakamaLogger.LOG_LEVEL.WARNING)
	_store_client = Nakama.create_client(key, host, port, scheme, STORE_TIMEOUT, NakamaLogger.LOG_LEVEL.WARNING)


## Adopts `session` and opens the realtime socket on it. Shared by the
## device-id and social sign-ins so they behave identically after auth.
func _open_socket() -> bool:
	if session.user_id != user_id:
		# What was bought or awaited belongs to the account before.
		Purchases.awaited.clear()
		_account_no += 1
		_store_at = 0.0
		_owned = null
		_news = {}
	user_id = session.user_id
	_drop_other_account_profile()
	# WHY: an existing account keeps its own name whatever the saved one
	# says, and this is the name every other player sees. A stale token
	# still carries the name from before the last change.
	if not _identity_stale:
		display_name = session.username

	var s := Nakama.create_socket_from(client)
	socket = s
	var connected_result: NakamaAsyncResult = await _connect_socket(s)
	if s != socket:
		# WHY: another open replaced it while this one was on its way; that
		# one owns the connection now.
		s.close()
		return false
	if connected_result.is_exception():
		var why := connected_result.get_exception().message
		_fail("socket failed: %s" % (why if not why.is_empty() else "no answer"))
		return false
	s.received_match_state.connect(_on_match_state)
	s.received_match_presence.connect(_on_match_presence)
	# WHY the id, not the socket: a socket bound into its own signal keeps
	# itself (and its adapter node) alive for ever.
	s.closed.connect(_on_socket_closed.bind(s.get_instance_id()))
	_reconnect_attempts = 0
	_pinging = false
	_set_offline(false)
	unreachable = false
	_failed_since = -1
	await _load_blocked()
	connected.emit()
	return true


## Opens `s`, giving up after SOCKET_CONNECT_TIMEOUT or as soon as it has
## closed. WHY not the addon's connect_async alone: a connection refused
## within one frame goes from closed to closed without the addon seeing it
## change, so it never answers and the reconnect waited forever.
func _connect_socket(s: NakamaSocket) -> NakamaAsyncResult:
	var box := {}
	var run := func() -> void:
		box["result"] = await s.connect_async(session, false, int(SOCKET_CONNECT_TIMEOUT))
	run.call()
	var waited := 0.0
	while not box.has("result"):
		var gone: bool = waited >= 0.2 and not s.is_connecting_to_host() and not s.is_connected_to_host()
		if gone or waited >= SOCKET_CONNECT_TIMEOUT + 1.0:
			# Answers the pending connect_async with an error.
			s._connection_error(ERR_TIMEOUT)
			s.close()
			break
		await get_tree().create_timer(0.1).timeout
		waited += 0.1
	if not box.has("result"):
		return NakamaAsyncResult.new(NakamaException.new("could not open the socket"))
	return box["result"]


## Reports a failed sign-in or socket. WHY quiet while reconnecting: each
## failed attempt would otherwise reach the lobby as an error; the
## reconnect decides when the player hears about it (offline_changed).
func _fail(msg: String) -> void:
	push_warning(msg)
	if not _reconnecting:
		# WHY only a refusal: a server not reached yet gets its quiet retries
		# first (keep_trying), as it may be waking up; _set_offline(true)
		# marks it unreachable once they are over.
		if last_refused:
			unreachable = true
		else:
			_failed_since = _sign_in_started
		connection_failed.emit(msg)


## True for an answer that refuses the sign-in itself (bad server key,
## banned or unknown account), as opposed to a server not reached.
static func _auth_refused(e: NakamaException) -> bool:
	if e == null:
		return false
	return e.status_code in [400, 401, 403] or e.grpc_status_code in [3, 7, 16]


func _set_offline(value: bool) -> void:
	if offline == value:
		return
	offline = value
	if value:
		unreachable = true
	offline_changed.emit(value)


## Nakama's realtime "ping": the server answers it with a "pong".
class _Ping extends NakamaAsyncResult:
	func serialize() -> Dictionary:
		return {}

	func get_msg_key() -> String:
		return "ping"


## Pings the server over the socket; a socket that does not answer in
## `timeout` seconds is dead, so it is dropped and a reconnect starts.
func _beat(timeout: float = -1.0) -> void:
	if timeout < 0.0:
		timeout = heartbeat_timeout
	if _pinging or _closing or _reconnecting or socket == null or session == null:
		return
	if socket.is_connecting_to_host():
		# An open under way (a sign-in): not ours to judge.
		return
	if not socket.is_connected_to_host():
		check_connection()
		return
	var pinged := socket
	_ping_id += 1
	var my_ping := _ping_id
	_pinging = true
	var state := {"answered": false}
	var request = pinged._send_async(_Ping.new())
	request.completed.connect(func(result) -> void:
		# A cancelled ping (the socket closed) is not an answer.
		state.answered = not result.is_exception(), CONNECT_ONE_SHOT)
	var waited := 0.0
	while not state.answered and waited < timeout and pinged == socket and pinged.is_connected_to_host():
		await get_tree().create_timer(0.25).timeout
		waited += 0.25
	if _ping_id == my_ping:
		_pinging = false
	if pinged != socket or state.answered or _closing or _reconnecting:
		# Replaced meanwhile (a reconnect or a refresh): nothing to judge.
		return
	push_warning("socket heartbeat: no answer, reconnecting")
	_drop_socket()


## Gives up on the current socket and reconnects. WHY not wait for its
## close: closing a dead connection can take as long as TCP gives up, and
## the close of a replaced socket is ignored anyway (_on_socket_closed).
func _drop_socket() -> void:
	var dead := socket
	if dead != null:
		# WHY: requests waiting on it (a join on its way) would wait until
		# TCP gives up; fail them now. Late packets from it are not live.
		if dead.received_match_state.is_connected(_on_match_state):
			dead.received_match_state.disconnect(_on_match_state)
		if dead.received_match_presence.is_connected(_on_match_presence):
			dead.received_match_presence.disconnect(_on_match_presence)
		dead._clear_requests()
	_try_reconnect()
	if dead != null:
		dead.close()


func _load_blocked() -> void:
	var res = await client.list_friends_async(session, FRIEND_STATE_BLOCKED, 1000)
	if res == null or res.is_exception():
		return
	blocked.clear()
	for f in res.friends:
		blocked[f.user.id] = true


func _persistent_device_id() -> String:
	var path := "user://device_id"
	if FileAccess.file_exists(path):
		return FileAccess.get_file_as_string(path).strip_edges()
	var id := "%s-%d" % [str(randi()).sha256_text().substr(0, 16), Time.get_unix_time_from_system()]
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(id)
	return id


## Ask the server for an open public game (or a new one) and join it.
func quick_play() -> bool:
	var leaves := _leave_count
	if not await _ready_to_play(leaves) or leaves != _leave_count:
		return false
	tutorial_mode = false
	bots_game = false
	var rpc: NakamaAPI.ApiRpc = await client.rpc_async(session, "quick_play", "{}")
	if leaves != _leave_count:
		return false
	if rpc.is_exception():
		server_error.emit("quick play failed: %s" % rpc.get_exception().message)
		return false
	var data: Dictionary = JSON.parse_string(rpc.payload)
	return await _join_match(String(data.get("matchId", "")), "", false, leaves)


## Start a game against `count` bots (MIN_BOTS to MAX_BOTS) right away
## instead of waiting for players. The count the server used is remembered
## for next time.
func play_bots(count: int) -> bool:
	var leaves := _leave_count
	if not await _ready_to_play(leaves) or leaves != _leave_count:
		return false
	tutorial_mode = false
	bots_game = false
	var want := clampi(count, MIN_BOTS, MAX_BOTS)
	var payload := JSON.stringify({"bots": true, "botCount": want})
	var rpc: NakamaAPI.ApiRpc = await client.rpc_async(session, "quick_play", payload)
	if leaves != _leave_count:
		return false
	if rpc.is_exception():
		server_error.emit("bot game failed: %s" % rpc.get_exception().message)
		return false
	var data: Dictionary = JSON.parse_string(rpc.payload)
	# WHY the server's count: a server older than botCount seats two bots.
	bot_count = clampi(int(data.get("botCount", DEFAULT_BOTS)), MIN_BOTS, MAX_BOTS)
	save_settings()
	if not await _join_match(String(data.get("matchId", "")), "", false, leaves):
		return false
	bots_game = true
	return true


## Whether this launch opens on the welcome screen. WHY `named` too: players
## from before there was one have a name, and are not new.
func wants_welcome() -> bool:
	return not welcomed and not named


## Called once the player is past it: the tutorial was played or left, or
## they know the game. WHY not on the tap that deals the tutorial: an app
## closed in the middle of the first game should offer it again.
func finish_welcome() -> void:
	if not welcomed:
		welcomed = true
		save_settings()


## Leaves the finished game and starts the next: a game against bots with
## bot_count of them after one, or else a quick play. False when it could not, or
## when leave_match was called meanwhile (the player backed out).
func play_again() -> bool:
	# WHY read first: leaving the match forgets what kind of game it was.
	var bots := bots_game
	# After an offline game: on the server if it is back, since games there
	# count (D31), else another game on the phone. A player with no name
	# yet stays offline: the lobby asks for one before online play.
	if local_game != null:
		var leaves_local := _leave_count + 1
		await leave_match()
		if _leave_count != leaves_local:
			return false
		if not is_connected_to_server() or _reconnecting or offline or not named:
			return await play_offline(bot_count)
		if await play_bots(bot_count):
			return true
		# The server failed us after all: another game on the phone instead
		# of sending the player home, unless they backed out meanwhile.
		if _leave_count != leaves_local:
			return false
		return await play_offline(bot_count)
	# WHY not awaited: on a connection that went silent the leave below would
	# wait half a minute for its answer; this ping drops it after 3 seconds.
	_beat(3.0)
	var leaves := _leave_count + 1
	await leave_match()
	if _leave_count != leaves:
		return false
	return await play_bots(bot_count) if bots else await quick_play()


## True while the game on the table is played on this phone (no server).
func is_local_game() -> bool:
	return local_game != null


## Starts a game against `count` bots on this phone, for when there is no
## server to play on. It is practice: nothing is sent or earned (D31).
## WHY true at once: there is nobody to wait for; the first view follows
## on the next frame, after the caller has heard back.
func play_offline(count: int) -> bool:
	await leave_match()
	tutorial_won = false
	bot_count = clampi(count, MIN_BOTS, MAX_BOTS)
	save_settings()
	tutorial_mode = false
	bots_game = true
	_start_local(bot_count, false)
	return true


## The tutorial: a short game against two bots, already under way
## (TutorialDeal), with the coach on. WHY always on this phone: a new player
## is playing at once, whether or not the server has answered yet.
func start_tutorial() -> bool:
	# WHY even with no game on: it also calls off a game still being looked
	# for (_leave_count), whose views would land on this table.
	await leave_match()
	tutorial_won = false
	tutorial_mode = true
	bots_game = false
	_start_local(0, true)
	return true


func _start_local(count: int, tutorial: bool) -> void:
	var lm := LocalMatch.new()
	lm.name = "LocalMatch"
	local_game = lm
	add_child(lm)
	# WHY the checks: a game that was left (its node waits to be freed) must
	# not speak for the next one.
	lm.view_ready.connect(func(v: Dictionary) -> void:
		if lm != local_game:
			return
		last_view = v
		if tutorial and v.get("phase") == "ended":
			finish_welcome()
		view_updated.emit(v))
	lm.events_ready.connect(func(seq: int, events: Array) -> void:
		if lm == local_game:
			events_received.emit(seq, events))
	lm.refused.connect(func(m: String) -> void:
		if lm == local_game:
			server_error.emit(m))
	for key in local_overrides:
		lm.set(key, local_overrides[key])
	# The player's own cards and companies, as in a bot game on the server;
	# the tutorial keeps the standard ones its coach talks about.
	if not tutorial:
		var mine: Dictionary = _read_profile().get("tableLook", {})
		if not mine.is_empty():
			_show_room_look(mine, true)
	# An account that never chose a name holds a random one; it is not shown.
	var who := display_name if named and not display_name.is_empty() else "You"
	# WHY not the starter look before the first sign-in: with no account id it
	# comes out as the same rabbit Intern Ivy is.
	lm.look = AvatarLook.normalize({"kind": "person"}) if look.is_empty() and user_id.is_empty() else my_look()
	lm.start.call_deferred(count, who, tutorial)


## Create a private room. Returns the room code, or "" on failure.
func create_room(step_seconds: int = 30, max_seats: int = 7) -> String:
	var leaves := _leave_count
	if not await _ready_to_play(leaves) or leaves != _leave_count:
		return ""
	var payload := JSON.stringify({"stepSeconds": step_seconds, "maxSeats": max_seats})
	var rpc: NakamaAPI.ApiRpc = await client.rpc_async(session, "create_room", payload)
	if leaves != _leave_count:
		return ""
	if rpc.is_exception():
		server_error.emit("create room failed: %s" % rpc.get_exception().message)
		return ""
	var data: Dictionary = JSON.parse_string(rpc.payload)
	var code := String(data.get("code", ""))
	if not await _join_match(String(data.get("matchId", "")), code, false, leaves):
		return ""
	return code


## Join a private room by its 6-character code.
func join_room(code: String) -> bool:
	var leaves := _leave_count
	if not await _ready_to_play(leaves) or leaves != _leave_count:
		return false
	var rpc: NakamaAPI.ApiRpc = await client.rpc_async(session, "join_room", JSON.stringify({"code": code.to_upper().strip_edges()}))
	if leaves != _leave_count:
		return false
	if rpc.is_exception():
		server_error.emit("room not found")
		return false
	var data: Dictionary = JSON.parse_string(rpc.payload)
	return await _join_match(String(data.get("matchId", "")), String(data.get("code", "")), false, leaves)


## Lets a tap that needs the server ride out a quiet reconnect; says so
## when the server still cannot be reached.
## With `leaves` (see _join_match) it stays quiet once the player backed out.
func _ready_to_play(leaves: int = -1) -> bool:
	# WHY: a socket the network dropped silently reads as open until the
	# next heartbeat; one not heard from lately is asked first.
	# WHY every time, not only after a quiet spell: a connection can go
	# silent a second after its last message, and the join that follows
	# would wait on it until the heartbeat gave up. One round trip.
	if is_connected_to_server() and not _reconnecting:
		if _pinging:
			while _pinging:
				await get_tree().create_timer(0.1).timeout
		else:
			await _beat(3.0)
	# Offline already: a short wait for a try now, not the full one.
	if await wait_for_connection(4.0 if offline else QUIET_SECONDS) and client != null and session != null:
		await _fresh_session()
		# WHY the session check: a refused sign-in leaves the old socket
		# open with no usable token.
		if is_connected_to_server() and not session.is_exception():
			return true
	if leaves < 0 or leaves == _leave_count:
		server_error.emit(UNREACHABLE_TEXT)
	return false


## Renews a token about to run out. WHY: RPCs do not renew it themselves,
## and a heartbeat keeps a socket alive for longer than the token lasts,
## so a tap after two idle hours was refused. A refused renewal means a new
## sign-in, which the reconnect makes.
func _fresh_session() -> void:
	if session == null or session.is_exception() or not session.would_expire_in(300):
		return
	if await _renew_session() != RENEW_REFUSED:
		return
	if _reconnecting:
		# The socket dropped meanwhile: that reconnect signs in again.
		await wait_for_connection()
		return
	# A new sign-in, under the reconnect's lock so its failures stay quiet
	# and nothing else opens a socket meanwhile.
	_reconnecting = true
	var old := socket
	var ok := await connect_preferred()
	_reconnecting = false
	if old != null and (old != socket or not ok):
		old.close()
	if not ok:
		if last_refused:
			connection_failed.emit(SIGN_IN_REFUSED_TEXT)
		else:
			_try_reconnect()


## Joins a match. Private rooms need their code: the server refuses a join
## by match id alone, since match ids can be listed by any client.
## `leaves` is _leave_count when the player asked for the game: if they have
## left since, the join is dropped, or undone when it was already on its way.
func _join_match(id: String, code: String = "", watch: bool = false, leaves: int = -1) -> bool:
	if id.is_empty():
		server_error.emit("no match id")
		return false
	# A name saved while the session could not be renewed: renew it before
	# taking a seat under the old one.
	if _identity_stale and match_id.is_empty() and not _reconnecting:
		await refresh_identity()
	if leaves >= 0 and leaves != _leave_count:
		return false
	_joining_id = id
	_joining_leaves = _leave_count
	# WHY before the join: the game's first view can come before its answer,
	# and clearing it then left the table empty until somebody moved.
	last_view = {}
	# WHY not on a rejoin: a connection lost while dividend day plays would take
	# the receipt with it, and a finished match may be gone and never resend it.
	if id != match_id:
		last_earnings = {}
	var metadata = {"code": code} if not code.is_empty() else null
	if watch:
		metadata = {"watch": "1"}
	var joined: NakamaRTAPI.Match = await socket.join_match_async(id, metadata)
	if leaves >= 0 and leaves != _leave_count:
		# WHY the check: the player may have joined this same lobby anew.
		if not joined.is_exception() and (_joining_id != id or _joining_leaves == leaves) and socket != null:
			await socket.leave_match_async(id)
		return false
	if joined.is_exception():
		server_error.emit("join failed: %s" % joined.get_exception().message)
		return false
	match_id = id
	room_code = code
	return true


## Watches a mutual friend's game: the server lets you in for a moment,
## then the first view opens the table without a seat (no hand, no moves).
func watch_friend(target_user_id: String) -> bool:
	if client == null or session == null or not await _ready_to_play():
		return false
	var rpc: NakamaAPI.ApiRpc = await client.rpc_async(session, "watch_friend", JSON.stringify({"userId": target_user_id}))
	if rpc.is_exception():
		# The server's own words: "Error: x at reject (...)" -> "x".
		var m := rpc.get_exception().message.trim_prefix("Error: ")
		server_error.emit(m.substr(0, m.find(" at ")) if m.find(" at ") > 0 else m)
		return false
	var data = JSON.parse_string(rpc.payload)
	if not data is Dictionary:
		return false
	if not match_id.is_empty():
		await leave_match()
	return await _join_match(String(data.get("matchId", "")), "", true)


func leave_match() -> void:
	_leave_count += 1
	if tutorial_mode:
		finish_welcome()
	if local_game != null:
		local_game.set_process(false)
		local_game.queue_free()
		local_game = null
	var left := match_id
	if socket != null and not left.is_empty():
		await socket.leave_match_async(left)
		# Another leave finished first, and a new game may be on already.
		if match_id != left:
			return
	match_id = ""
	room_code = ""
	last_view = {}
	last_earnings = {}
	tutorial_mode = false
	bots_game = false
	_set_room_deck({})
	match_left.emit()


## Give up the current game, then leave it. A bot plays the seat to the end.
func forfeit() -> void:
	# Offline, nobody is left to play on: leaving ends the game.
	if socket != null and local_game == null and not match_id.is_empty():
		await socket.send_match_state_async(match_id, Protocol.OP_FORFEIT, "{}")
	await leave_match()


func send_ready() -> void:
	if match_id.is_empty():
		return
	socket.send_match_state_async(match_id, Protocol.OP_READY, "{}")


## Stop waiting for players: the lobby starts now and bots fill the seats.
func send_start_now() -> void:
	if match_id.is_empty():
		return
	socket.send_match_state_async(match_id, Protocol.OP_START_NOW, "{}")


func send_action(action: Dictionary) -> void:
	if local_game != null:
		local_game.submit(action)
		return
	if match_id.is_empty():
		return
	socket.send_match_state_async(match_id, Protocol.OP_ACTION, JSON.stringify(action))


func send_emote(emote_id: String) -> void:
	# Offline the player's own emote shows; bots never answer one.
	if local_game != null:
		var seat := int(last_view.get("you", -1))
		if seat >= 0 and not local_game.is_over():
			emote_shown.emit.call_deferred(seat, emote_id)
		return
	if match_id.is_empty():
		return
	socket.send_match_state_async(match_id, Protocol.OP_EMOTE, JSON.stringify({"emote": emote_id}))


## Progression: {progress: {...}, dailyAvailable: bool, quests, trackXp,
## unlocked, equipped, track}, or {} on failure. Applies the equipped cosmetics.
func get_profile() -> Dictionary:
	# WHY `who`: the answer belongs to the account that asked; a switch
	# while it was on its way must not save it as the new one's.
	var who := user_id
	var writes := avatar_writes
	var rpc: NakamaAPI.ApiRpc = await client.rpc_async(session, "get_profile", "{}")
	if rpc.is_exception():
		return {}
	var data: Dictionary = JSON.parse_string(rpc.payload)
	Cosmetics.apply_equipped(data.get("equipped", {}))
	swag = SwagTier.normalize(String(data.get("swag", "")))
	# Left out when the server could not read it: keep the one we have.
	if not data.has("tableLook"):
		data["tableLook"] = _read_profile().get("tableLook", {})
	# Not awaited: the pictures are for a later game with no server.
	if data["tableLook"] is Dictionary:
		fetch_card_art(_missing_pictures(data["tableLook"]))
	# Read before a purchase or a new outfit, answered after it: old news.
	if writes == avatar_writes:
		_take_progress(data)
		if who == user_id:
			_save_profile(data, who)
	return data


## The last profile the server sent, kept on the phone so the lobby shows
## the player's level, XP, streak and look at once, before (or without) an
## answer. {} when there is none, or it belongs to another account than the
## one signed in. Applies its equipped cosmetics and swag like get_profile.
func cached_profile() -> Dictionary:
	var data := _read_profile()
	if data.is_empty():
		return {}
	Cosmetics.apply_equipped(data["equipped"])
	swag = SwagTier.normalize(data["swag"])
	var p: Dictionary = data["progress"]
	if p.has("coins"):
		set_coins(p["coins"])
	# WHY not set_look: before the sign-in there is no user id for a
	# starter look, and net.cfg already holds this one.
	if p.get("look") is Dictionary:
		var saved_look := AvatarLook.normalize(p["look"])
		if not saved_look.is_empty():
			look = saved_look
	return data


## Whether this account has a saved profile (no side effects).
func has_saved_profile() -> bool:
	return not _read_profile().is_empty()


## The saved profile, checked and cleaned, with no side effects; {} when
## there is none or it is another account's.
## WHY its own file, not net.cfg: it belongs to one account, net.cfg to the
## phone. WHY only these keys: they are what shows before the server
## answers; the rest (quests, daily gift) goes stale and waits for it.
func _read_profile() -> Dictionary:
	if not FileAccess.file_exists(PROFILE_CACHE_PATH):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(PROFILE_CACHE_PATH))
	if not (parsed is Dictionary) or not (parsed.get("profile") is Dictionary):
		return {}
	# WHY the id: before the sign-in answers there is no user_id yet, and the
	# file is this phone's last account; after it, another account's profile
	# must not show.
	if not user_id.is_empty() and str(parsed.get("user", "")) != user_id:
		return {}
	return _clean_profile(parsed["profile"])


## The keys the lobby reads, of the right types, from a get_profile answer.
static func _clean_profile(raw: Dictionary) -> Dictionary:
	var p: Dictionary = raw.get("progress") if raw.get("progress") is Dictionary else {}
	var progress := {}
	for key in ["level", "xp", "streak", "gamesPlayed", "wins", "bestRank", "coins"]:
		var v = p.get(key)
		if v is float or v is int:
			progress[key] = maxi(1 if key == "level" else 0, int(v))
	if p.get("look") is Dictionary:
		progress["look"] = p["look"]
	var equipped := {}
	if raw.get("equipped") is Dictionary:
		for slot in raw["equipped"]:
			if raw["equipped"][slot] is String:
				equipped[str(slot)] = raw["equipped"][slot]
	return {
		"progress": progress,
		"swag": raw["swag"] if raw.get("swag") is String else "",
		"equipped": equipped,
		"tableLook": _clean_table_look(raw.get("tableLook")),
	}


## The player's own card art and companies (an OP_DECK payload), {} for none.
## Companies.set_room_companies checks the companies themselves.
static func _clean_table_look(raw: Variant) -> Dictionary:
	if not (raw is Dictionary):
		return {}
	var out := {}
	for key in ["owner", "back", "cardBack", "table"]:
		if raw.get(key) is String:
			out[key] = raw[key]
	for key in ["art", "companies"]:
		if raw.get(key) is Array:
			out[key] = raw[key]
	return out


## Saves `data` (a get_profile answer) as account `who`'s profile.
func _save_profile(data: Dictionary, who: String) -> void:
	if who.is_empty():
		return
	var tmp := PROFILE_CACHE_PATH + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({"user": who, "profile": _clean_profile(data)}))
	f.close()
	# WHY write then rename: a write cut short leaves the old file whole.
	if DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(PROFILE_CACHE_PATH)) != OK:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))


## Changes one part of the saved profile ("progress" or "equipped") after an
## answer that carries it, so the file keeps up between get_profile calls.
func _patch_profile(key: String, value: Variant, who: String) -> void:
	if not (value is Dictionary) or who != user_id:
		return
	var saved := _read_profile()
	if saved.is_empty():
		return
	if key == "progress":
		# An answer may carry only part of it (coins, look).
		var merged: Dictionary = saved["progress"].duplicate()
		merged.merge(value, true)
		value = merged
	saved[key] = value
	_save_profile(saved, who)


## Signed in to another account than the saved profile's: it goes, and so
## do the swag and coins it put up (the lobby then waits for this account's).
## WHY coins after the forget: set_coins patches the file it would delete.
func _drop_other_account_profile() -> void:
	if FileAccess.file_exists(PROFILE_CACHE_PATH) and _read_profile().is_empty():
		forget_profile()
		swag = ""
		set_coins(0)


## Forgets the saved profile (another account signed in). WHY not on
## unlinking Apple or Google: the account stays the same.
func forget_profile() -> void:
	for path in [PROFILE_CACHE_PATH, PROFILE_CACHE_PATH + ".tmp"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


## Daily bonus: {claimed: bool, xpAwarded: int, progress: {...}}, or {} on failure.
func claim_daily() -> Dictionary:
	var who := user_id
	var rpc: NakamaAPI.ApiRpc = await client.rpc_async(session, "claim_daily", "{}")
	if rpc.is_exception():
		return {}
	var data: Dictionary = JSON.parse_string(rpc.payload)
	_take_progress(data)
	# The saved profile keeps the new XP and streak too.
	_patch_profile("progress", data.get("progress"), who)
	return data


## The coins and the avatar in an answer that carries `progress`.
func _take_progress(data: Dictionary) -> void:
	var p: Dictionary = data.get("progress", {})
	# A server from before avatars sends neither.
	if not p.has("coins"):
		return
	set_coins(int(p["coins"]))
	set_look(p.get("look"))


## What the player's avatar wears, known or not yet.
func my_look() -> Dictionary:
	return look if not look.is_empty() else AvatarLook.starter(user_id)


func set_coins(value: int) -> void:
	if value == coins:
		return
	coins = value
	_patch_profile("progress", {"coins": value}, user_id)
	coins_changed.emit(coins)


## `raw` is the look the server holds, null for a player who never dressed:
## they get the starter look everybody else sees them in.
func set_look(raw: Variant) -> void:
	var fresh := AvatarLook.normalize(raw)
	if fresh.is_empty():
		fresh = AvatarLook.starter(user_id)
	if fresh == look:
		return
	look = fresh
	save_settings()
	_patch_profile("progress", {"look": fresh}, user_id)
	look_changed.emit()


## Top season records plus the caller's own. Returns [] on failure.
func season_leaderboard(limit: int = 20) -> Array:
	var res: NakamaAPI.ApiLeaderboardRecordList = await client.list_leaderboard_records_async(session, "season", [user_id], null, limit)
	if res.is_exception():
		return []
	var rows: Array = []
	for r in res.records:
		rows.append({"userId": r.owner_id, "name": r.username, "score": int(r.score), "rank": int(r.rank), "wins": int(r.subscore)})
	for r in res.owner_records:
		rows.append({"userId": r.owner_id, "name": r.username, "score": int(r.score), "rank": int(r.rank), "wins": int(r.subscore), "mine": true})
	return rows


## Files a report into the server's moderation queue.
func report_player(target_user_id: String, reason: String, note: String = "") -> bool:
	var payload := JSON.stringify({"userId": target_user_id, "reason": reason, "matchId": match_id, "note": note})
	var rpc: NakamaAPI.ApiRpc = await client.rpc_async(session, "report_player", payload)
	# Reporting the player whose custom deck is on the table reports its art too.
	if CardArt.deck_owner() == target_user_id:
		for h in CardArt.deck_hashes() + Companies.picture_hashes():
			await client.rpc_async(session, "report_card_art", JSON.stringify({"hash": h, "matchId": match_id}))
		# The host's typed company names go to the moderator too.
		if not Companies.room_companies.is_empty():
			await client.rpc_async(session, "report_companies", JSON.stringify({"userId": target_user_id, "matchId": match_id}))
	return not rpc.is_exception()


## Blocks a player server-side (they can no longer friend or message you)
## and hides their emotes from now on.
func block_player(target_user_id: String) -> bool:
	blocked[target_user_id] = true
	if CardArt.deck_owner() == target_user_id:
		_set_room_deck({})
	var res: NakamaAsyncResult = await client.block_friends_async(session, [target_user_id])
	return not res.is_exception()


func mute_player(target_user_id: String, on: bool = true) -> void:
	if on:
		muted[target_user_id] = true
	else:
		muted.erase(target_user_id)
	save_settings()


func is_blocked(target_user_id: String) -> bool:
	return blocked.has(target_user_id)


## True when this player's emotes should be hidden (muted or blocked).
func is_muted(target_user_id: String) -> bool:
	return muted.has(target_user_id) or blocked.has(target_user_id)


func _on_match_state(state: NakamaRTAPI.MatchData) -> void:
	if state.match_id == _joining_id and _joining_leaves != _leave_count:
		return
	var data = JSON.parse_string(state.data)
	if data == null:
		return
	match state.op_code:
		Protocol.OP_VIEW:
			last_view = data
			view_updated.emit(data)
		Protocol.OP_EVENTS:
			events_received.emit(int(data.get("seq", 0)), data.get("events", []))
		Protocol.OP_LOBBY:
			lobby_updated.emit(data)
		Protocol.OP_ERROR:
			server_error.emit(String(data.get("message", "error")))
		Protocol.OP_EMOTE_SHOWN:
			emote_shown.emit(int(data.get("seat", -1)), String(data.get("emote", "")))
		Protocol.OP_FORFEITED:
			player_forfeited.emit(int(data.get("seat", -1)))
		Protocol.OP_EARNINGS:
			if data is Dictionary:
				last_earnings = data
				if data.has("coinsAfter"):
					set_coins(int(data["coinsAfter"]))
				earnings_received.emit(data)
		Protocol.OP_DECK:
			# A Plus member's deck in quick play shows only to players who opted in.
			if data is Dictionary and not is_blocked(String(data.get("owner", ""))) and (not data.get("public", false) or CardArt.show_public):
				_show_room_look(data, String(data.get("owner", "")) == user_id)
				await fetch_card_art(_missing_pictures(data))
				custom_deck_changed.emit()


## Puts a look (an OP_DECK payload) on the table; `own`: it is this player's.
func _show_room_look(data: Dictionary, own: bool) -> void:
	CardArt.own_look = own
	Cosmetics.set_room_skins(String(data.get("cardBack", "")), String(data.get("table", "")))
	Companies.set_room_companies(data.get("companies"))
	_set_room_deck(data)


## The card art and logo pictures a look uses that are not cached yet.
static func _missing_pictures(data: Dictionary) -> Array[String]:
	var hashes: Array = [data.get("back")]
	if data.get("art") is Array:
		hashes.append_array(data["art"])
	if data.get("companies") is Array:
		for c in data["companies"]:
			if c is Dictionary:
				hashes.append(c.get("picture"))
	var out: Array[String] = []
	for h in hashes:
		if h is String and not h.is_empty() and not out.has(h) and CardArt.texture(h) == null:
			out.append(h)
	return out


func _set_room_deck(deck: Dictionary) -> void:
	if deck.is_empty():
		CardArt.own_look = false
		Cosmetics.set_room_skins("", "")
		Companies.clear_room_companies()
		if CardArt.room_deck.is_empty():
			return
	CardArt.set_room_deck(deck)
	custom_deck_changed.emit()


## Fetches pictures by hash into CardArt's cache. Returns how many arrived.
func fetch_card_art(hashes: Array[String]) -> int:
	if hashes.is_empty() or client == null or session == null:
		return 0
	var rpc: NakamaAPI.ApiRpc = await client.rpc_async(session, "get_card_art", JSON.stringify({"hashes": hashes}))
	if rpc.is_exception():
		return 0
	var data = JSON.parse_string(rpc.payload)
	var got := 0
	if data is Dictionary and data.get("art") is Dictionary:
		for h in data["art"]:
			if CardArt.add_art(String(h), String(data["art"][h])):
				got += 1
	return got


func _on_match_presence(_event: NakamaRTAPI.MatchPresenceEvent) -> void:
	pass


func _on_socket_closed(closed_id: int) -> void:
	# A socket replaced by an earlier reconnect may still report its close.
	if _closing or socket == null or closed_id != socket.get_instance_id():
		return
	_try_reconnect()


## WHY: a phone that sleeps with the app in the background may come back
## with a socket the server already dropped, and the close is not always
## reported until the next send. Check on resume and rejoin straight away.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		check_connection()
		# A socket that slept may read as open and be dead: ask it now.
		_beat(heartbeat_timeout / 2.0)
	# Back from a bank app, or after a parent's approval.
	if what == NOTIFICATION_APPLICATION_RESUMED and not Purchases.awaited.is_empty():
		sync_purchases()


## True while a reconnect is under way (the lobby waits for it rather than
## opening a second connection).
func is_reconnecting() -> bool:
	return _reconnecting


## Reconnects (and rejoins the match) if we had a session but the socket is gone.
func check_connection() -> void:
	if _reconnecting:
		# Waiting out a backoff: try again now instead.
		_retry_soon = true
		return
	if _closing or session == null or socket == null:
		return
	if not socket.is_connected_to_host() and not socket.is_connecting_to_host():
		_try_reconnect()


## Keeps trying to connect in the background after a sign-in failed, as
## after a drop: quietly at first, then with offline_changed(true).
func keep_trying() -> void:
	_quiet_from = _failed_since
	_try_reconnect()


## Makes a reconnect under way try now; `new_server` when the address
## changed, so the attempt signs in there.
func reconnect_now(new_server: bool = false) -> void:
	if new_server:
		_new_server = true
	_retry_soon = true
	if not _reconnecting:
		_try_reconnect()


## Waits for a reconnect under way (up to `timeout` seconds, cutting its
## backoff short) and says whether the socket is up. For taps on PLAY and
## the like while a quiet reconnect runs, so they go through instead of
## failing.
func wait_for_connection(timeout: float = 20.0) -> bool:
	# Cut a backoff under way short, once: a tap wants the server now.
	_retry_soon = _reconnecting
	var waited := 0.0
	while waited < timeout:
		if is_connected_to_server() and not _reconnecting:
			return true
		if not _reconnecting:
			# A socket that closed a moment ago may not have said so yet,
			# and a renewal of the name (refresh_identity) may just have
			# given up on it.
			check_connection()
			if not _reconnecting:
				return is_connected_to_server()
		await get_tree().create_timer(0.1).timeout
		waited += 0.1
	return is_connected_to_server() and not _reconnecting


## Reconnect with backoff and rejoin the match we were in; the server keeps
## the seat and sends a fresh view on rejoin. It keeps trying until it gets
## through, the app closes, or (outside a game) the server refuses the
## sign-in: every 5 s at most in a game, every 30 s at most outside one. The first QUIET_TRIES attempts are not shown in the
## lobby; after them it reports offline_changed(true) and keeps going.
## WHY no limit in a game: the table stays dimmed and waits for the network
## to come back, rather than ending on a dead screen (Tal's call, 2026-11-27).
## WHY no limit outside one: a player idle on the home screen should find
## it working again when the network is back, without a button to press.
func _try_reconnect() -> void:
	if _reconnecting:
		return
	_reconnecting = true
	_retry_soon = false
	var previous_match := match_id
	var previous_code := room_code
	var previous_tutorial := tutorial_mode
	var leaves := _leave_count
	var attempt := 0
	if Time.get_ticks_msec() - _last_reconnect_ms < 30000:
		# At most a few: enough to slow a socket that keeps dropping,
		# not so many that a normal second drop waits half a minute.
		attempt = mini(_last_attempts, 3)
	var reason := "disconnected"
	last_refused = false
	# WHY counted apart from `attempt`: the backoff carries over from a
	# reconnect that just got through, but every drop gets its quiet tries.
	var tries := 0
	# WHY from a first sign-in that failed: on a network that hangs it
	# already spent seconds waiting, and those count toward the quiet ones.
	var started := Time.get_ticks_msec() if _quiet_from < 0 else mini(Time.get_ticks_msec(), _quiet_from)
	_quiet_from = -1
	while true:
		attempt += 1
		tries += 1
		# WHY not on the results: the match is over, there is nothing to
		# rejoin (the table keeps the standings up instead).
		var in_game := not previous_match.is_empty() and match_id == previous_match and String(last_view.get("phase", "")) != "ended"
		var quiet_over := tries > QUIET_TRIES or Time.get_ticks_msec() - started > int(QUIET_SECONDS * 1000.0)
		if quiet_over and not in_game:
			_set_offline(true)
		_reconnect_attempts = attempt
		reconnecting.emit(attempt)
		await _backoff(reconnect_delay(attempt, in_game))
		var through := await _reconnect_session(tries % QUIET_TRIES == 0)
		if not through and last_refused and not in_game:
			# The server answered no: say why instead of retrying forever.
			reason = SIGN_IN_REFUSED_TEXT
			break
		if through and not is_connected_to_server():
			# Dropped again while the reconnect was finishing.
			through = false
		if through:
			_last_reconnect_ms = Time.get_ticks_msec()
			_last_attempts = attempt
			_reconnecting = false
			# WHY the match_id check: the player may have left the game while
			# this was trying; do not pull them back into it.
			if not previous_match.is_empty() and match_id == previous_match:
				tutorial_mode = previous_tutorial
				if await _join_match(previous_match, previous_code, false, leaves):
					reconnected.emit()
					return
				# The player left while the join was on its way: it is undone,
				# and their own leave clears the state.
				if _leave_count != leaves:
					return
			match_id = ""
			reconnected.emit()
			return
	_reconnecting = false
	_set_offline(false)
	unreachable = true
	match_id = ""
	connection_failed.emit(reason)


static var _jitter := RandomNumberGenerator.new()


## Seconds to wait before reconnect attempt `attempt` (from 1): half a
## second, then doubling, up to the cap, less up to half at random.
## WHY the random part: after a server restart every phone retries, and
## they should not all arrive in the same instant every time.
static func reconnect_delay(attempt: int, in_game: bool) -> float:
	var cap := RECONNECT_MAX_WAIT_IN_GAME if in_game else RECONNECT_MAX_WAIT
	# WHY its own generator: the global one is seeded by the game and tests.
	return minf(0.5 * pow(2.0, attempt - 1), cap) * _jitter.randf_range(0.5, 1.0)


## Waits `seconds`, or less once something asks to try now (_retry_soon).
func _backoff(seconds: float) -> void:
	var waited := 0.0
	while waited < seconds and not _retry_soon and not _closing:
		await get_tree().create_timer(0.1).timeout
		waited += 0.1
	_retry_soon = false


## Renews the session and reopens the socket, so the name other players
## see at a table follows a change of name at once (set_name on the server).
## False while seated in a match or when the server cannot be reached; the
## name is then marked stale and renewed before the next seat is taken or
## at the next reconnect.
## WHY: the session token carries the username it was issued with.
func refresh_identity() -> bool:
	_identity_stale = true
	if client == null or session == null or session.is_exception() or not match_id.is_empty() or _reconnecting:
		return false
	# WHY held for the whole swap: a resume check in the middle of it would
	# start a reconnect of its own.
	_reconnecting = true
	var fresh: NakamaSession = await client.session_refresh_async(session)
	if fresh.is_exception():
		_reconnecting = false
		if _refresh_refused(fresh) and socket != null:
			# WHY: only a new sign-in gets a token with the new name; the
			# reconnect that follows the close makes one (_reconnect_session).
			socket.close()
		else:
			# A close of the socket during the attempt went unanswered.
			check_connection()
		return false
	session = fresh
	_identity_stale = false
	# The new socket opens before the old one closes, so a failure here
	# leaves a reconnect to run instead of a dead lobby. The old socket's
	# close is ignored: it is no longer `socket`.
	var old := socket
	var opened := await _open_socket()
	if old != null:
		old.close()
	_reconnecting = false
	if not opened:
		_try_reconnect()
	return opened


## True when the server answered a session refresh and refused its token,
## as opposed to not being reached.
static func _refresh_refused(result: NakamaSession) -> bool:
	var e: NakamaException = result.get_exception()
	return e != null and (e.status_code == 401 or e.grpc_status_code == 16)


## Reopens the socket for the account we were signed in as.
## WHY: connect_to_server signs in with the device id, which after an Apple
## or Google sign-in is a different account; rejoining as that account would
## be refused and the seat would time out. The current session is reused
## while valid, otherwise the remembered sign-in runs again.
func _reconnect_session(check_refusal: bool = false) -> bool:
	if _new_server:
		_new_server = false
		return await connect_preferred()
	if session == null or session.is_exception():
		return await connect_preferred()
	# WHY renew first: a stale name needs a token with the new one, and
	# after a long idle the token may have run out; the refresh token
	# renews it without a new sign-in.
	if _identity_stale or session.would_expire_in(300):
		match await _renew_session():
			RENEW_REFUSED:
				return await connect_preferred()
			RENEW_UNREACHED:
				# Server not reached: no use signing in again now.
				return false
	if await _open_socket():
		return true
	if not check_refusal:
		return false
	# WHY ask over HTTP: a socket refused on a token that still looks valid
	# (the server signed it out, or its keys changed) would otherwise be
	# retried on that token until it expires. Asked every QUIET_TRIES
	# attempts only: on a dead network each ask waits out the HTTP timeouts.
	match await _renew_session():
		RENEW_REFUSED:
			return await connect_preferred()
		RENEW_OK:
			return await _open_socket()
	return false


enum { RENEW_OK, RENEW_REFUSED, RENEW_UNREACHED }


## Renews the session with its refresh token: RENEW_OK, RENEW_REFUSED when
## the server said no (or the refresh token has run out), RENEW_UNREACHED
## when it was not reached.
func _renew_session() -> int:
	if session.is_refresh_expired():
		return RENEW_REFUSED
	var renewed: NakamaSession = await client.session_refresh_async(session)
	if not renewed.is_exception():
		session = renewed
		_identity_stale = false
		return RENEW_OK
	return RENEW_REFUSED if _refresh_refused(renewed) else RENEW_UNREACHED


# --- Friends and invites ------------------------------------------------------

## Invites not yet shown by a friends panel ({fromName, code}), so one that
## arrives during a game is still offered back in the lobby.
var pending_invites: Array = []
## Notification ids already surfaced this session, so a persistent invite is
## shown once even across reconnects.
var _seen_invites: Dictionary = {}
## Pages of 100 notifications read at connect when looking for invites.
const NOTIFICATION_PAGES := 5


## Friends in every state except blocked: [{userId, name, online, state}] with
## Nakama's states (0 friends, 1 request sent, 2 request received).
func list_friends() -> Array:
	var rows: Array = []
	if client == null or session == null:
		return rows
	var res = await client.list_friends_async(session, null, 100)
	if res.is_exception():
		return rows
	for f in res.friends:
		if f.user == null or f.state == 3:
			continue
		# WHY the username only: Nakama fills display_name from an Apple or
		# Google profile, which the name rules never saw.
		rows.append({"userId": f.user.id, "name": f.user.username, "online": f.user.online, "state": int(f.state), "swag": SwagTier.from_metadata(f.user.metadata), "look": AvatarLook.from_metadata(f.user.metadata, f.user.id)})
	return rows


## Sends a friend request to a player by username, in any letter case
## (adding back accepts theirs). False when no such player exists.
func add_friend_by_name(username: String) -> bool:
	var rpc: NakamaAPI.ApiRpc = await client.rpc_async(session, "find_player", JSON.stringify({"name": username.strip_edges()}))
	if rpc.is_exception():
		return false
	var data: Dictionary = JSON.parse_string(rpc.payload)
	return await add_friend(String(data.get("userId", "")))


## Sends a friend request by user id, or accepts a received one.
func add_friend(target_user_id: String) -> bool:
	if target_user_id.is_empty():
		return false
	var res: NakamaAsyncResult = await client.add_friends_async(session, [target_user_id])
	return not res.is_exception()


## Removes a friend (or cancels a pending request) both ways.
func remove_friend(target_user_id: String) -> bool:
	var res: NakamaAsyncResult = await client.delete_friends_async(session, PackedStringArray([target_user_id]))
	return not res.is_exception()


## Invites a mutual friend to the private room `code`; the server refuses
## strangers, pending requests and players who blocked us.
func invite_friend(target_user_id: String, code: String) -> bool:
	var payload := JSON.stringify({"userId": target_user_id, "code": code})
	var rpc: NakamaAPI.ApiRpc = await client.rpc_async(session, "invite_friend", payload)
	if rpc.is_exception():
		server_error.emit("invite failed: %s" % rpc.get_exception().message)
		return false
	return true


## Hands over (and clears) invites that arrived while no panel was listening.
func take_pending_invites() -> Array:
	var out := pending_invites
	pending_invites = []
	return out


func _on_connected_social() -> void:
	socket.received_notification.connect(_on_live_notification)
	_fetch_pending_invites()


## An invite pushed over the socket is also stored as a persistent
## notification; once surfaced it is deleted so the next launch does not
## offer it again with a stale room code.
func _on_live_notification(n: NakamaAPI.ApiNotification) -> void:
	_on_notification(n)
	if n.code == Protocol.INVITE_CODE and client != null and session != null:
		await client.delete_notifications_async(session, PackedStringArray([n.id]))


func _on_notification(n: NakamaAPI.ApiNotification) -> void:
	if n.code != Protocol.INVITE_CODE or _seen_invites.has(n.id):
		return
	_seen_invites[n.id] = true
	var content = JSON.parse_string(n.content)
	if not content is Dictionary:
		return
	var from_name := String(content.get("fromName", "A friend"))
	var code := String(content.get("code", ""))
	if code.is_empty():
		return
	# WHY: a listening panel shows it now; otherwise it waits in the queue for
	# the next lobby visit. Never both, or the invite comes back a second time.
	if invite_received.get_connections().is_empty():
		pending_invites.append({"fromName": from_name, "code": code})
	else:
		invite_received.emit(from_name, code)


## Invites sent while we were offline are persistent notifications. Surface
## them once, then delete them server-side.
## WHY: rooms live minutes, so an invite shown once is either used now or
## stale; deleting keeps old codes from reappearing at every launch.
## WHY paging: Nakama's own friend notifications are persistent too and are
## never deleted here, so a first page alone could be all friend notices.
func _fetch_pending_invites() -> void:
	var ids := PackedStringArray()
	var cursor = null
	for page in NOTIFICATION_PAGES:
		var res = await client.list_notifications_async(session, 100, cursor)
		if res.is_exception():
			break
		for n in res.notifications:
			if n.code == Protocol.INVITE_CODE:
				ids.append(n.id)
				_on_notification(n)
		if res.notifications.is_empty() or res.cacheable_cursor.is_empty() or res.cacheable_cursor == cursor:
			break
		cursor = res.cacheable_cursor
	if not ids.is_empty():
		await client.delete_notifications_async(session, ids)


## Claims a completed quest: {ok, progress, trackXp, unlocked}, or {} on failure.
func claim_quest(id: String) -> Dictionary:
	if client == null or session == null:
		return {}
	var who := user_id
	var rpc: NakamaAPI.ApiRpc = await client.rpc_async(session, "claim_quest", JSON.stringify({"id": id}))
	if rpc.is_exception():
		return {}
	var data = JSON.parse_string(rpc.payload)
	if data is Dictionary:
		_take_progress(data)
		_patch_profile("progress", data.get("progress"), who)
	return data


## Equips an unlocked cosmetic ("cardBack" or "table"): {ok, equipped}, or {} on failure.
func equip_cosmetic(slot: String, id: String) -> Dictionary:
	if client == null or session == null:
		return {}
	var who := user_id
	var rpc: NakamaAPI.ApiRpc = await client.rpc_async(session, "equip_cosmetic", JSON.stringify({"slot": slot, "id": id}))
	if rpc.is_exception():
		return {}
	var data: Dictionary = JSON.parse_string(rpc.payload)
	if data.get("ok", false):
		Cosmetics.apply_equipped(data.get("equipped", {}))
		_patch_profile("equipped", data.get("equipped"), who)
	return data


# --- Account linking (Sign in with Apple / Google) -----------------------------
# WHY: a device id is lost on reinstall. Linking a provider to the guest
# account keeps XP, cosmetics and friends; the token itself comes from
# SocialTokens (native plugins, a local step in docs/TODO-local.md E).

## Which sign-in methods the account has, its name and whether the player
## picked that name: {apple, google, device, username, named, nameLocked}; {} when
## offline or on failure.
func get_account_links() -> Dictionary:
	if client == null or session == null:
		return {}
	var rpc: NakamaAPI.ApiRpc = await client.rpc_async(session, "account_links", "{}")
	if rpc.is_exception():
		return {}
	var data = JSON.parse_string(rpc.payload)
	return data if data is Dictionary else {}


## Text for the lobby's account row from an `account_links` result (or {}
## before it arrives): "Guest account (device)" or the linked providers.
static func describe_account_links(links: Dictionary) -> String:
	var names := PackedStringArray()
	if links.get("apple", false):
		names.append("Apple")
	if links.get("google", false):
		names.append("Google")
	if names.is_empty():
		return "Guest account (device)"
	return "Signed in with %s" % " and ".join(names)


## Links an Apple identity token to the current account.
func link_apple(identity_token: String) -> bool:
	if identity_token.is_empty() or client == null or session == null:
		return false
	var res: NakamaAsyncResult = await client.link_apple_async(session, identity_token)
	if res.is_exception():
		# Already linked to another account (typically ours before a
		# reinstall): sign in to that one instead of failing.
		if await _switch_to_social("apple", identity_token):
			return true
		server_error.emit("link failed: %s" % res.get_exception().message)
		return false
	provider = "apple"
	save_settings()
	return true


## Links a Google id token to the current account.
func link_google(id_token: String) -> bool:
	if id_token.is_empty() or client == null or session == null:
		return false
	var res: NakamaAsyncResult = await client.link_google_async(session, id_token)
	if res.is_exception():
		# Already linked to another account (typically ours before a
		# reinstall): sign in to that one instead of failing.
		if await _switch_to_social("google", id_token):
			return true
		server_error.emit("link failed: %s" % res.get_exception().message)
		return false
	provider = "google"
	save_settings()
	return true


## Unlinks Apple. Nakama needs a fresh identity token to prove ownership, so
## one is requested from SocialTokens when none is passed.
func unlink_apple(identity_token: String = "") -> bool:
	var token := identity_token if not identity_token.is_empty() else SocialTokens.request_apple()
	if token.is_empty() or client == null or session == null:
		return false
	var res: NakamaAsyncResult = await client.unlink_apple_async(session, token)
	if res.is_exception():
		server_error.emit("unlink failed: %s" % res.get_exception().message)
		return false
	_forget_provider("apple")
	return true


## Unlinks Google; needs a fresh id token, requested when none is passed.
func unlink_google(id_token: String = "") -> bool:
	var token := id_token if not id_token.is_empty() else SocialTokens.request_google()
	if token.is_empty() or client == null or session == null:
		return false
	var res: NakamaAsyncResult = await client.unlink_google_async(session, token)
	if res.is_exception():
		server_error.emit("unlink failed: %s" % res.get_exception().message)
		return false
	_forget_provider("google")
	return true


func _forget_provider(name: String) -> void:
	if provider == name:
		provider = ""
		save_settings()


## Authenticates with an Apple identity token instead of the device id and
## opens the socket. The account is created if the Apple id is new.
func sign_in_with_apple(identity_token: String) -> bool:
	if identity_token.is_empty():
		connection_failed.emit("auth failed: no Apple token")
		return false
	return await _finish_social_sign_in("apple", await _social_session("apple", identity_token, true))


## Authenticates with a Google id token instead of the device id.
func sign_in_with_google(id_token: String) -> bool:
	if id_token.is_empty():
		connection_failed.emit("auth failed: no Google token")
		return false
	return await _finish_social_sign_in("google", await _social_session("google", id_token, true))


## A Nakama session for a provider token; `create` false only finds an
## existing account.
func _social_session(name: String, token: String, create: bool) -> NakamaSession:
	_make_client()
	if name == "apple":
		return await client.authenticate_apple_async(token, null, create)
	return await client.authenticate_google_async(token, null, create)


func _finish_social_sign_in(name: String, new_session: NakamaSession) -> bool:
	if new_session.is_exception():
		var msg := "auth failed: %s" % new_session.get_exception().message
		push_warning(msg)
		connection_failed.emit(msg)
		return false
	session = new_session
	_identity_stale = false
	if provider != name:
		provider = name
		save_settings()
	return await _open_socket()


## Signs in to the existing account a provider token belongs to, replacing
## the current (guest) session. False when the token has no account.
func _switch_to_social(name: String, token: String) -> bool:
	var found := await _social_session(name, token, false)
	if found.is_exception() or (session != null and found.user_id == session.user_id):
		return false
	_closing = true
	if socket != null:
		socket.close()
	_closing = false
	session = found
	_identity_stale = false
	# Another account: whether it has a name is not known until it says.
	named = false
	swag = ""
	forget_profile()
	set_coins(0)
	look = {}
	provider = name
	save_settings()
	if not await _open_socket():
		return false
	account_switched.emit(name)
	return true


## The first sign-in, as the lobby starts it: answers with `connected` or
## `connection_failed`, and keeps trying on its own after a server that was
## not reached. A refusal keeps its reason on screen instead.
## WHY one at a time: the tutorial can be played and left while it runs, and
## a second one from the new lobby would overwrite its session. A call
## meanwhile (the address changed) signs in again once it is through.
func sign_in() -> void:
	if _signing_in:
		_sign_in_again = true
		return
	_signing_in = true
	var ok := await connect_preferred()
	while _sign_in_again:
		_sign_in_again = false
		ok = await connect_preferred()
	_signing_in = false
	if not ok and not last_refused:
		keep_trying()


func is_signing_in() -> bool:
	return _signing_in


## Connects with the remembered provider when a token provider is available
## on this device, otherwise with the device id. The lobby calls this
## instead of connect_to_server at launch.
## WHY create=false and the fallback: a provider sign-in that fails (server
## misconfigured, provider unlinked on another phone) must not leave the
## player offline or make a new empty account; the device id still reaches
## the account that holds the progress.
func connect_preferred() -> bool:
	var avail: Dictionary = SocialTokens.available()
	var token := ""
	if provider == "apple" and avail.get("apple", false):
		token = SocialTokens.request_apple()
	elif provider == "google" and avail.get("google", false):
		token = SocialTokens.request_google()
	if not token.is_empty():
		var found := await _social_session(provider, token, false)
		if not found.is_exception():
			session = found
			_identity_stale = false
			return await _open_socket()
		push_warning("%s sign-in failed, using the device id: %s" % [provider, found.get_exception().message])
	return await connect_to_server()


# --- Shop, Remote Config and push ----------------------------------------------
# WHY the server decides: purchases are read from RevenueCat on the server
# (decision D5), Remote Config lives in Nakama storage, and push tokens are
# server-only rows. The device-side push plugin is a stub until TODO-local G.

## After every sign-in: switches, the purchase plugin's user, the push token.
func _on_connected_services() -> void:
	Purchases.configure(user_id)
	if not Purchases.awaited.is_empty():
		sync_purchases()
	await get_remote_config()
	await register_push_token()


## Applies and returns the server switches; {} when offline or on failure.
func get_remote_config() -> Dictionary:
	if client == null or session == null:
		return {}
	var rpc: NakamaAPI.ApiRpc = await client.rpc_async(session, "get_remote_config", "{}")
	if rpc.is_exception():
		return {}
	var data = JSON.parse_string(rpc.payload)
	if not data is Dictionary:
		return {}
	RemoteConfig.apply(data)
	remote_config_updated.emit()
	return data


## Calls a store RPC for the signed-in account: its answer, {} when offline
## or on failure, or {error} when the server refused. An answer that comes
## after another account signed in is dropped: it is about the old one.
func _store_rpc(id: String, body := {}) -> Dictionary:
	if client == null or session == null:
		return {"error": "offline"}
	var account := _account_no
	var rpc: NakamaAPI.ApiRpc = await _store_client.rpc_async(session, id, JSON.stringify(body))
	if rpc.is_exception():
		return {"error": rpc.get_exception().message}
	var data = JSON.parse_string(rpc.payload)
	if not data is Dictionary or account != _account_no:
		return {"error": "no answer"}
	var at := float(data.get("at", _store_at))
	if at < _store_at:
		data["coins"] = coins
		data["owned"] = _owned
		return data
	_store_at = at
	set_coins(int(data.get("coins", coins)))
	_note_owned(data.get("owned", []))
	return data


## Takes over what the account owns, and puts an unlock that is new in the
## news. WHY for every store answer: whichever comes first brings it.
func _note_owned(now: Array) -> void:
	var before = _owned
	_owned = now
	if before == null:
		return
	var fresh := false
	for id in UNLOCK_PRODUCTS:
		if now.has(id) and not before.has(id):
			_news[id] = true
			Purchases.awaited.erase(UNLOCK_PRODUCTS[id])
			fresh = true
	if fresh:
		purchases_arrived.emit()


## What the shop sells: {configured, coins, packs: [{productId, name, coins}],
## unlocks: [{id, name, productId, owned}], skins: [{id, slot, name, coins,
## owned}], owned}, or {} when offline or on failure.
func store_catalog() -> Dictionary:
	var data := await _store_rpc("store_catalog")
	return {} if data.has("error") else data


## Asks the server to re-read this account's purchases from RevenueCat:
## {configured, owned, coins, credited: [{id, productId, coins, sandbox}],
## waiting, equipped, unlocked}, or {} on failure. Applies the equipped
## cosmetics (a refunded skin falls back to the default). What arrived goes
## to take_purchase_news().
func sync_purchases() -> Dictionary:
	var data := await _store_rpc("sync_purchases")
	if data.has("error"):
		return {}
	Cosmetics.apply_equipped(data.get("equipped", {}))
	var fresh := false
	for c in data.get("credited", []):
		if _told.has(c.get("id")):
			continue
		_told[c.get("id")] = true
		_news["coins"] = int(_news.get("coins", 0)) + int(c.get("coins", 0))
		_news["test"] = _news.get("test", false) or c.get("sandbox", false)
		Purchases.awaited.erase(String(c.get("productId", "")))
		fresh = true
	if fresh:
		purchases_arrived.emit()
	return data


## What was paid for and arrived since the last call: {coins, test, founder,
## plus}, each only when there is some.
func take_purchase_news() -> Dictionary:
	var news := _news
	_news = {}
	return news


## Opens the payment sheet for one product. The caller syncs for its own
## answer; whatever that misses is asked for again in the background.
func buy(product_id: String) -> Purchases.Result:
	var result := await Purchases.purchase(product_id)
	if result != Purchases.Result.CANCELLED and result != Purchases.Result.BUSY:
		_follow_purchases()
	return result


## Restore purchases: the store resends past purchases to RevenueCat, then
## the server reads them back. Works without the plugin too, because a
## purchase made on another device is already known to RevenueCat. Answers
## as sync_purchases, with `restored` false when the store refused.
func restore_purchases() -> Dictionary:
	var restored := true
	if Purchases.available():
		restored = await Purchases.restore()
	var res := await sync_purchases()
	if not res.is_empty():
		res["restored"] = restored
	return res


## Asks the server again, further and further apart, while a payment may
## still be on its way. A newer payment starts the waits over.
func _follow_purchases() -> void:
	_follow_no += 1
	var run := _follow_no
	for seconds in FOLLOW_SECONDS:
		await get_tree().create_timer(seconds).timeout
		if run != _follow_no or Purchases.awaited.is_empty():
			return
		await sync_purchases()


## Buys a card back or table felt with coins at the price shown: {ok, coins,
## owned, unlocked}, or {error} with the reason.
func buy_skin(id: String, price: int) -> Dictionary:
	return await _store_rpc("buy_skin", {"id": id, "price": price})


## Sends this device's FCM token to the server when there is one. True when
## a token was registered.
func register_push_token() -> bool:
	if client == null or session == null:
		return false
	var token := PushTokens.request_token()
	if token.is_empty():
		return false
	var payload := JSON.stringify({"token": token, "platform": PushTokens.platform()})
	var rpc: NakamaAPI.ApiRpc = await client.rpc_async(session, "register_push_token", payload)
	return not rpc.is_exception()
