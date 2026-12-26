extends Node
## Stand-in for the BBStore plugin (see net/purchases.gd) in tests: the same
## methods and signals, answering a few frames later as the real one does.
## `next` decides how the next payment sheet ends.

signal prices(json: String)
signal bought(json: String)
signal restored(json: String)

const PRICES := {
	"bb_coins_pocket": "$0.99", "bb_coins_stack": "$2.99", "bb_coins_briefcase": "$6.99",
	"bb_coins_vault": "$14.99", "bb_founder": "$4.99", "bb_plus_monthly": "$1.99",
}

## "bought", "cancelled", "pending" or "failed".
var next := "bought"
## Product ids this store does not know.
var missing: Array = []
var user := ""
## Every purchase asked for, in order.
var asked: Array = []
## Called with the product id once a payment went through, before the app
## hears of it (e2e_shop.gd tells RevenueCat's stand-in).
var paid := Callable()
## Frames before an answer.
var delay := 3


func start(_key: String, user_id: String) -> void:
	user = user_id


func switch_user(user_id: String) -> void:
	user = user_id


func load_prices(ids: String) -> void:
	await _wait()
	var found := {}
	for id in ids.split(","):
		if PRICES.has(id) and not missing.has(id):
			found[id] = PRICES[id]
	prices.emit(JSON.stringify(found))


func buy(id: String) -> void:
	asked.append(id)
	await _wait()
	if next == "bought" and paid.is_valid():
		await paid.call(id)
	bought.emit(JSON.stringify({"result": next, "error": "" if next != "failed" else "Store problem."}))


func restore() -> void:
	await _wait()
	restored.emit(JSON.stringify({"ok": true, "error": ""}))


func _wait() -> void:
	for i in delay:
		await get_tree().process_frame
