class_name SwagTier
extends RefCounted
## The swag tiers (decision D32) as data: which tiers exist and how to read
## one from an account's metadata. Drawing lives in ui/swag.gd; this sits
## in the game layer so Net can use it without depending on the UI.

const FOUNDER := "founder"
const DESIGNER := "designer"


## Only the tiers this client can draw; anything else shows no swag.
static func normalize(tier: String) -> String:
	return tier if tier == FOUNDER or tier == DESIGNER else ""


## The tier in an account's metadata JSON (Nakama ApiUser.metadata), "" for none.
static func from_metadata(meta: String) -> String:
	if meta.is_empty():
		return ""
	# WHY JSON.new(): parse_string logs an error on bad input; metadata is
	# the server's, but a bad row must stay quiet and show no swag.
	var json := JSON.new()
	if json.parse(meta) != OK or typeof(json.data) != TYPE_DICTIONARY:
		return ""
	return normalize(String(json.data.get("swag", "")))
