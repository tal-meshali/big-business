class_name AvatarApi
## The wardrobe RPC (server/src/match/rpc_avatar.ts). Every call answers the
## whole wardrobe {coins, level, look, items: [{id, slot, name, price, level,
## owned}]}, or {} when offline or refused, with the server's word for it in
## `last_error`. An answer updates Net's coins and look on the way.

static var last_error := ""


static func state() -> Dictionary:
	return await _call({"do": "state"})


## `price` is the one the player saw: the server refuses if it has changed.
static func buy(id: String, price: int) -> Dictionary:
	return await _call({"do": "buy", "id": id, "price": price})


static func wear(look: Dictionary) -> Dictionary:
	return await _call({"do": "wear", "look": look})


static func _call(body: Dictionary) -> Dictionary:
	last_error = ""
	if not Net.is_connected_to_server():
		last_error = "offline"
		return {}
	var rpc: NakamaAPI.ApiRpc = await Net.client.rpc_async(Net.session, "avatar", JSON.stringify(body))
	if rpc.is_exception():
		last_error = DesignerApi.clean_error(rpc.get_exception().message)
		return {}
	var data = JSON.parse_string(rpc.payload)
	if not data is Dictionary:
		return {}
	Net.set_coins(int(data.get("coins", 0)))
	Net.set_look(data.get("look"))
	return data
