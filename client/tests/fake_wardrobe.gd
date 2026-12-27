extends NakamaClient
## A stand-in for Nakama that answers the avatar RPC from `row`, each call as
## `plan` says: {delay: s, fail: a refusal, lost: done, but the answer never
## arrives}. A call does its work when it is sent and answers after its delay,
## so answers can cross each other as on a slow connection.

class Line extends NakamaSocketAdapter:
	var up := true

	func is_connected_to_host() -> bool:
		return up

	func is_connecting_to_host() -> bool:
		return false


var plan: Array[Dictionary] = []
var row := {}
var catalog: Array = []
var calls: Array[String] = []


func _init() -> void:
	super(Nakama.get_client_adapter(), "key", "http", "nowhere", 1, 1)


func rpc_async(_session: NakamaSession, id: String, body: Variant = null) -> Variant:
	if id != "avatar":
		return NakamaAPI.ApiRpc.new(NakamaException.new("not here"))
	var req: Dictionary = JSON.parse_string(body)
	var how: Dictionary = plan.pop_front() if not plan.is_empty() else {}
	var why := String(how.get("fail", ""))
	calls.append(req["do"])
	if why.is_empty() and req["do"] == "wear":
		row["look"] = AvatarLook.normalize(req["look"])
	if why.is_empty() and req["do"] == "buy":
		row["owned"].append(req["id"])
		row["coins"] -= int(req["price"])
	var items := catalog.map(func(it: Dictionary) -> Dictionary: return it.merged({"owned": it["owned"] or it["id"] in row["owned"]}, true))
	var answer := JSON.stringify({"coins": row["coins"], "level": 5, "look": row["look"], "items": items})
	await Engine.get_main_loop().create_timer(float(how.get("delay", 0.02))).timeout
	if how.get("lost", false):
		why = "timeout"
	if not why.is_empty():
		return NakamaAPI.ApiRpc.new(NakamaException.new(why))
	return NakamaAPI.ApiRpc.create(NakamaAPI, {"payload": answer})
