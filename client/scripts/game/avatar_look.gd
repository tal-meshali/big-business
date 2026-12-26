class_name AvatarLook
extends RefCounted
## What an avatar wears, as data: one piece id per slot and one colour index
## per colour, exactly as the server stores it (server/src/match/avatar.ts).
## Drawing is ui/avatar_art.gd. Prices, levels and what the player has come
## from the server; the ids here are the ones this client can draw.

const SLOTS := ["kind", "hair", "top", "pants", "shoes", "hat", "glasses", "item", "frame"]
const PIECES := {
	"kind": ["person", "cat", "fox", "bear", "rabbit", "frog", "owl", "penguin", "bull", "lion", "giraffe", "elephant", "dinosaur"],
	"hair": ["hair_short", "hair_none", "hair_bob", "hair_long", "hair_curly", "hair_bun", "hair_ponytail", "hair_spiky", "hair_scarf"],
	"top": ["top_suit", "top_tee", "top_shirt", "top_blouse", "top_stripes", "top_hoodie", "top_vest", "top_hawaii", "top_tuxedo", "top_space", "top_robe"],
	"pants": ["pants_trousers", "pants_shorts", "pants_skirt", "pants_joggers", "pants_pinstripe", "pants_plaid", "pants_gold"],
	"shoes": ["shoes_sneakers", "shoes_loafers", "shoes_flipflops", "shoes_boots", "shoes_heels", "shoes_bunny", "shoes_skates", "shoes_gold"],
	"hat": ["hat_none", "hat_cap", "hat_beanie", "hat_party", "hat_bowler", "hat_hard", "hat_chef", "hat_cowboy", "hat_headphones", "hat_top", "hat_viking", "hat_halo"],
	"glasses": ["glasses_none", "glasses_round", "glasses_square", "glasses_3d", "glasses_shades", "glasses_hearts", "glasses_monocle", "glasses_visor"],
	"item": ["item_none", "item_coffee", "item_flower", "item_newspaper", "item_balloon", "item_briefcase", "item_magnifier", "item_umbrella", "item_piggy", "item_moneybag", "item_trophy"],
	"frame": ["frame_plain", "frame_copper", "frame_pinstripe", "frame_candy", "frame_silver", "frame_laurel", "frame_diamond"],
}
## Colour keys and how many choices each has.
const COLORS := {"skin": 8, "hairColor": 8, "topColor": 10, "pantsColor": 10, "shoesColor": 10}

## The free pieces a new player's look is drawn from.
const STARTER := {
	"kind": ["person", "cat", "fox", "bear", "rabbit"],
	"hair": ["hair_short", "hair_bob", "hair_long", "hair_curly", "hair_bun", "hair_ponytail", "hair_spiky"],
	"top": ["top_suit", "top_tee", "top_shirt", "top_blouse"],
	"pants": ["pants_trousers", "pants_shorts"],
	"shoes": ["shoes_sneakers", "shoes_loafers"],
}

## The bots are people you come to know: each has a look of its own.
const BOTS := {
	"Intern Ivy": {"kind": "rabbit", "top": "top_hoodie", "topColor": 5, "item": "item_coffee"},
	"Analyst Avi": {"kind": "owl", "top": "top_vest", "topColor": 6, "glasses": "glasses_round", "item": "item_newspaper"},
	"Broker Bo": {"kind": "bear", "top": "top_suit", "topColor": 0, "hat": "hat_bowler", "item": "item_briefcase"},
	"Auditor Ada": {"kind": "person", "skin": 5, "hair": "hair_bun", "hairColor": 0, "top": "top_blouse", "topColor": 3, "glasses": "glasses_square", "item": "item_magnifier"},
	"CEO Cal": {"kind": "bull", "top": "top_tuxedo", "topColor": 9, "glasses": "glasses_monocle", "hat": "hat_top"},
	"Investor Ines": {"kind": "cat", "top": "top_stripes", "topColor": 1, "item": "item_piggy"},
}


## The slot of piece `id`, or "" for one this client cannot draw.
static func slot_of(id: String) -> String:
	for slot in SLOTS:
		if PIECES[slot].has(id):
			return slot
	return ""


## `raw` made whole: a piece this client cannot draw, or a colour out of
## range, becomes the slot's first. {} when `raw` is not a look.
static func normalize(raw: Variant) -> Dictionary:
	if not raw is Dictionary or raw.is_empty():
		return {}
	var out := {}
	for slot in SLOTS:
		var id := String(raw[slot]) if raw.get(slot) is String else ""
		out[slot] = id if PIECES[slot].has(id) else PIECES[slot][0]
	for key in COLORS:
		var v = raw.get(key, 0)
		out[key] = int(v) if (v is int or v is float) and int(v) >= 0 and int(v) < COLORS[key] else 0
	return out


## The look of a player who never dressed: free pieces picked by their id, so
## every device draws the same one.
static func starter(id: String) -> Dictionary:
	var out := normalize({"kind": "person"})
	for slot in STARTER:
		out[slot] = STARTER[slot][_pick(id, slot, STARTER[slot].size())]
	for key in COLORS:
		out[key] = _pick(id, key, COLORS[key])
	# The same colour from collar to shoes would read as an overall.
	if out["pantsColor"] == out["topColor"]:
		out["pantsColor"] = (out["pantsColor"] + 3) % int(COLORS["pantsColor"])
	return out


static func _pick(id: String, salt: String, n: int) -> int:
	return absi((salt + ":" + id).hash()) % n


## The look to draw for a table seat ({id, name, isBot, look?}).
static func of_seat(seat: Dictionary) -> Dictionary:
	var look := normalize(seat.get("look"))
	if not look.is_empty():
		return look
	if seat.get("isBot", false) and BOTS.has(seat.get("name", "")):
		return normalize(BOTS[seat["name"]])
	return starter(String(seat.get("id", seat.get("name", ""))))


## The look in an account's metadata JSON (Nakama ApiUser.metadata), or the
## starter look of `user_id`.
static func from_metadata(meta: String, user_id: String) -> Dictionary:
	var json := JSON.new()
	if not meta.is_empty() and json.parse(meta) == OK and json.data is Dictionary:
		var look := normalize(json.data.get("look"))
		if not look.is_empty():
			return look
	return starter(user_id)
