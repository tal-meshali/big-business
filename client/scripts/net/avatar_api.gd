class_name AvatarApi
## The wardrobe RPC (server/src/match/rpc_avatar.ts). Every call answers the
## whole wardrobe {coins, level, look, items: [{id, slot, name, price, level,
## owned}]}, or {error} when offline or refused, with the server's word for it.
## An answer updates Net's coins and look on the way.


static func state() -> Dictionary:
	return await _call({"do": "state"})


## `price` is the one the player saw: the server refuses if it has changed.
static func buy(id: String, price: int) -> Dictionary:
	return await _call({"do": "buy", "id": id, "price": price})


static func wear(look: Dictionary) -> Dictionary:
	return await _call({"do": "wear", "look": look})


static func _call(body: Dictionary) -> Dictionary:
	if not Net.is_connected_to_server():
		return {"error": "offline"}
	var who := Net.user_id
	var writes: bool = body["do"] != "state"
	if writes:
		Net.avatar_writes += 1
	var rpc: NakamaAPI.ApiRpc = await Net.client.rpc_async(Net.session, "avatar", JSON.stringify(body))
	if writes:
		Net.avatar_writes += 1
	if rpc.is_exception():
		return {"error": DesignerApi.clean_error(rpc.get_exception().message)}
	var data = JSON.parse_string(rpc.payload)
	# The account may have been switched meanwhile: this is not its wardrobe.
	if not data is Dictionary or Net.user_id != who:
		return {"error": "no answer"}
	Net.set_coins(int(data.get("coins", 0)))
	Net.set_look(data.get("look"))
	return data
