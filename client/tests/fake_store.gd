extends Node
## Stand-in for the BBStore plugin (see net/purchases.gd) in tests: the same
## methods and signals, answering a few frames later as the real one does.
## `next` decides how the next payment sheet ends.

signal started(json: String)
signal prices(json: String)
signal bought(json: String)
signal restored(json: String)

const PRICES := {
	"bb_coins_pocket": "$0.99", "bb_coins_stack": "$2.49", "bb_coins_briefcase": "$5.99",
	"bb_coins_vault": "$14.99", "bb_founder": "$4.99", "bb_plus_monthly": "$1.99",
}

## "bought", "cancelled", "pending" or "failed".
var next := "bought"
## Product ids this store does not know.
var missing: Array = []
var user := ""
## Signing the player in fails, as without a network.
var refuse_player := false
## Signing in never answers.
var silent := false
## Restoring fails.
var refuse_restore := false
## Every purchase asked for, in order.
var asked: Array = []
## Called with the product id once a payment went through, before the app
## hears of it (e2e_shop.gd tells RevenueCat's stand-in).
var paid := Callable()
## Frames before an answer.
var delay := 3


func start(_key: String, user_id: String) -> void:
	if silent:
		return
	await _wait()
	if not refuse_player:
		user = user_id
	started.emit(JSON.stringify({"for": user_id, "ok": not refuse_player, "error": "no network" if refuse_player else ""}))


func load_prices(ids: String) -> void:
	await _wait()
	var found := {}
	for id in ids.split(","):
		if PRICES.has(id) and not missing.has(id):
			found[id] = PRICES[id]
	prices.emit(JSON.stringify({"for": ids, "prices": found}))


func buy(id: String, who: String) -> void:
	if who != user:
		await _wait()
		bought.emit(JSON.stringify({"for": id, "result": "failed", "error": "wrong player"}))
		return
	asked.append(id)
	await _wait()
	if next == "bought" and paid.is_valid():
		await paid.call(id)
	bought.emit(JSON.stringify({"for": id, "result": next, "error": "" if next != "failed" else "Store problem."}))


func restore(_who: String) -> void:
	await _wait()
	restored.emit(JSON.stringify({"ok": not refuse_restore, "error": ""}))


func _wait() -> void:
	for i in delay:
		await get_tree().process_frame
