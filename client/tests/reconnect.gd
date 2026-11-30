extends SceneTree
## A connection that drops while the player sits on the home screen must be
## repaired quietly: the lobby keeps saying "Connected" and its buttons stay
## live. Only a connection that stays down shows the offline line, and the
## lobby comes back by itself when the server does.
## Needs a running Nakama at 127.0.0.1:7350 (the CI e2e job starts one).
## The lobby talks to it through a small proxy here that can cut, freeze or
## refuse connections.
## Run: godot --headless --path client --script res://tests/reconnect.gd

const NAKAMA_PORT := 7350

var _server := TCPServer.new()
## Pairs [client side, server side] being forwarded.
var _pairs: Array = []
## "pass" forwards, "freeze" holds the current pairs without forwarding
## (a connection the network dropped silently), "down" refuses everything.
var _mode := "pass"
var _frozen: Array = []
var _port := 0
var _lobby: Control
var _seen: Dictionary = {}
var _offline_events: Array = []


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	for p in range(47450, 47500):
		if _server.listen(p, "127.0.0.1") == OK:
			_port = p
			break
	if _port == 0:
		_fail("no free port")
		return
	process_frame.connect(_pump)

	var net: Node = root.get_node("Net")
	net.host = "127.0.0.1"
	net.port = _port
	net.scheme = "http"
	net.heartbeat_timeout = 2.0
	net._heartbeat.start(1.0)
	net.offline_changed.connect(func(v: bool) -> void: _offline_events.append(v))

	_lobby = load("res://scenes/main.tscn").instantiate()
	_lobby.keyboard_override = 0.0
	root.add_child(_lobby)
	if not await _until(func() -> bool: return net.is_connected_to_server() and _lobby._connected and not _play_button().disabled, 15.0):
		_fail("the lobby never connected")
		return
	# WHY the wait: "Connected" turns into "Connected as <name>" once the
	# account's answer is in, for an account that has a name.
	await create_timer(1.5).timeout
	var connected_text: String = _lobby._status.text
	print("connected: ", connected_text)

	# 0. A healthy socket survives several heartbeats untouched.
	_seen.clear()
	var steady = net.socket
	await create_timer(4.5).timeout
	if net.socket != steady or not net.is_connected_to_server():
		_fail("a healthy socket was replaced by the heartbeat")
		return
	if not _quiet(connected_text, net):
		return
	print("healthy socket: kept across heartbeats")

	# 1. The server closes the socket (an idle connection dropped by a proxy).
	_seen.clear()
	var before = net.socket
	_cut()
	if not await _until(func() -> bool: return net.socket != before and net.is_connected_to_server(), 10.0):
		_fail("a closed socket was not reopened")
		return
	if not _quiet(connected_text, net):
		return
	print("closed socket: reopened quietly")

	# 2. The connection goes silent but stays open: only the heartbeat sees it.
	_seen.clear()
	before = net.socket
	_freeze()
	if not await _until(func() -> bool: return net.socket != before and net.is_connected_to_server(), 12.0):
		_fail("a silent socket was not noticed and replaced")
		return
	if not _quiet(connected_text, net):
		return
	_frozen.clear()
	print("silent socket: found by the heartbeat and replaced quietly")

	# 3. A tap on Vs bots during a quiet reconnect waits for it and plays.
	_cut()
	await process_frame
	await process_frame
	var played: bool = await net.play_bots(2)
	if not played or net.match_id.is_empty():
		_fail("a bot game started during a reconnect did not go through")
		return
	await net.leave_match()
	print("tap during a reconnect: went through")

	# 3b. A tap just after the connection went silent (heard from a moment
	# ago, so the heartbeat has not looked yet) still gets its game.
	net._heartbeat.start(60.0)
	await create_timer(1.0).timeout
	_freeze()
	var t0 := Time.get_ticks_msec()
	played = await net.play_bots(2)
	if not played or net.match_id.is_empty() or Time.get_ticks_msec() - t0 > 12000:
		_fail("a tap on a silent socket did not get its game soon (%d ms)" % (Time.get_ticks_msec() - t0))
		return
	await net.leave_match()
	_frozen.clear()
	net._heartbeat.start(1.0)
	print("tap on a silent socket: went through in %d ms" % (Time.get_ticks_msec() - t0))

	# 4. The server stays away: the lobby says so after the quiet tries.
	_seen.clear()
	_offline_events.clear()
	_mode = "down"
	_cut()
	if not await _until(func() -> bool: return _lobby._status.text == _lobby.OFFLINE_TEXT, 30.0):
		_fail("a connection that stayed down never showed offline (status '%s')" % _lobby._status.text)
		return
	if _offline_events != [true]:
		_fail("offline_changed should fire once with true, got %s" % [_offline_events])
		return
	if not _play_button().disabled:
		_fail("PLAY should be off while offline")
		return
	# Mid-retry error lines from failed attempts must never show.
	for t in _seen.keys():
		if String(t).begins_with("socket failed") or String(t).begins_with("auth failed") or t == "disconnected":
			_fail("a failed attempt reached the lobby: '%s'" % t)
			return
	print("server down: lobby shows offline after the quiet tries")

	# 5. The server is back; a resume asks for a try now, and the lobby heals.
	_mode = "pass"
	net.check_connection()
	if not await _until(func() -> bool: return _lobby._connected and net.is_connected_to_server(), 10.0):
		_fail("the lobby did not come back when the server did")
		return
	if not await _until(func() -> bool: return not _play_button().disabled, 5.0):
		_fail("PLAY stayed off after the connection came back")
		return
	if net.offline or _offline_events != [true, false]:
		_fail("offline should be cleared once, got %s" % [_offline_events])
		return
	print("server back: lobby connected again")

	# 6. A server that refuses the sign-in (a wrong key) is not retried
	# forever behind an offline line: its reason stays on screen.
	net.server_key = "not-the-key"
	_lobby._on_connect_pressed()
	if not await _until(func() -> bool: return _lobby._status.text == net.SIGN_IN_REFUSED_TEXT, 10.0):
		_fail("a refused sign-in did not say so (status '%s')" % _lobby._status.text)
		return
	await create_timer(2.0).timeout
	if net.is_reconnecting() or net.offline:
		_fail("a refused sign-in kept retrying")
		return
	print("refused sign-in: reason shown, no retry loop")
	_finish()


## The lobby showed only the connected line, nothing went offline, PLAY on.
func _quiet(connected_text: String, net: Node) -> bool:
	for t in _seen.keys():
		if t != connected_text:
			_fail("the lobby showed '%s' during a quiet reconnect" % t)
			return false
	if net.offline:
		_fail("went offline during a quiet reconnect")
		return false
	if _play_button().disabled:
		_fail("PLAY turned off during a quiet reconnect")
		return false
	return true


func _play_button() -> Button:
	return _lobby._buttons[0]


func _pump() -> void:
	if _lobby != null:
		_seen[_lobby._status.text] = true
	while _server.is_connection_available():
		var c := _server.take_connection()
		if _mode == "down":
			c.disconnect_from_host()
			continue
		var s := StreamPeerTCP.new()
		s.connect_to_host("127.0.0.1", NAKAMA_PORT)
		_pairs.append([c, s])
	var alive: Array = []
	for pair in _pairs:
		var a: StreamPeerTCP = pair[0]
		var b: StreamPeerTCP = pair[1]
		a.poll()
		b.poll()
		if a.get_status() == StreamPeerTCP.STATUS_CONNECTED and b.get_status() == StreamPeerTCP.STATUS_CONNECTED:
			_copy(a, b)
			_copy(b, a)
		var dead_a := a.get_status() in [StreamPeerTCP.STATUS_NONE, StreamPeerTCP.STATUS_ERROR]
		var dead_b := b.get_status() in [StreamPeerTCP.STATUS_NONE, StreamPeerTCP.STATUS_ERROR]
		if dead_a or dead_b:
			a.disconnect_from_host()
			b.disconnect_from_host()
		else:
			alive.append(pair)
	_pairs = alive


func _copy(from: StreamPeerTCP, to: StreamPeerTCP) -> void:
	var n := from.get_available_bytes()
	if n > 0:
		var got: Array = from.get_partial_data(n)
		if got[0] == OK:
			to.put_data(got[1])


## Closes every forwarded connection on both ends.
func _cut() -> void:
	for pair in _pairs:
		pair[0].disconnect_from_host()
		pair[1].disconnect_from_host()
	_pairs.clear()


## Stops forwarding the current connections without closing them; new
## connections still go through.
func _freeze() -> void:
	_frozen.append_array(_pairs)
	_pairs.clear()


func _until(cond: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000)
	while Time.get_ticks_msec() < end:
		if cond.call():
			return true
		await process_frame
	return cond.call()


func _fail(msg: String) -> void:
	print("RECONNECT FAILED: ", msg)
	quit(1)


func _finish() -> void:
	print("RECONNECT OK")
	quit(0)
