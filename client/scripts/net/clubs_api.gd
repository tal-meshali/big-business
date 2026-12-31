class_name ClubsApi
## Club RPCs (server/src/match/rpc_clubs.ts) for the Clubs panel. Like
## DesignerApi, every call answers {} when offline or refused, with the
## server's message in `last_error`.

## A club's name is typed by its founder. The server owns the rules
## (server/src/match/names.ts, at most CLUB_NAME_MAX in clubs.ts); the field
## takes no more than this, and the button waits for two characters.
const NAME_MAX := 20
## Under the field before anything is wrong. One line, so an error in its
## place does not move the form.
const NAME_NOTE := "Everyone sees it, and you can't change it later."
const OFFLINE := "Connect to start a club."
const BUSY := "Too many tries. Wait a minute and try again."
const FAILED := "Could not start the club. Try again."
## The server's answer to a player who is already in a club.
const IN_A_CLUB := "leave your club first"

static var last_error: String = ""


static func _call(id: String, body: Dictionary) -> Dictionary:
	var res: Dictionary = await DesignerApi._call(id, body)
	last_error = DesignerApi.last_error
	return res


## {club: null | {id, name, crest, role, members: [{userId, name, role, week}], rank, score}, league: [...], max}.
static func state() -> Dictionary:
	return await _call("club_state", {})


## {clubs: [{id, name, crest, count, max}], cursor}.
static func list() -> Dictionary:
	return await _call("club_list", {})


## Starts a club. When refused, `last_error` is the sentence to show under
## the name, or IN_A_CLUB.
static func create(club_name: String, crest: int) -> Dictionary:
	var res := await _call("club_create", {"name": NamesApi.clean(club_name), "crest": crest})
	if res.is_empty() and last_error != IN_A_CLUB:
		last_error = NamesApi.sentence(last_error, OFFLINE, BUSY, FAILED)
	return res


static func join(club_id: String) -> Dictionary:
	return await _call("club_join", {"clubId": club_id})


static func leave() -> bool:
	return not (await _call("club_leave", {})).is_empty()


static func kick(user_id: String) -> bool:
	return not (await _call("club_kick", {"userId": user_id})).is_empty()
