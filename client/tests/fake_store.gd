extends Node
## Stand-in for the store plugin (see net/purchases.gd) in tests: the same
## methods and signals, answering a few frames later as the real one does.
## `next` decides how the next payment sheet ends.

signal products(data: Dictionary)
signal purchase_result(data: Dictionary)
signal restore_finished(data: Dictionary)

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
## Frames before an answer.
var delay := 3


func initialize(_key: String, user_id: String, _debug: bool) -> void:
	user = user_id


func login(user_id: String) -> void:
	user = user_id


func fetch_products(ids: Array) -> void:
	await _wait()
	var list := []
	for id in ids:
		if PRICES.has(id) and not missing.has(id):
			list.append({"id": id, "title": id, "description": "", "price": PRICES[id], "amount": 1.0})
	products.emit({"products": list, "error": ""})


func purchase(id: String) -> void:
	asked.append(id)
	await _wait()
	var error: String = {"pending": "The payment is pending.", "failed": "Store problem."}.get(next, "")
	purchase_result.emit({"cancelled": next == "cancelled", "error": error, "product_id": id,
		"transaction_id": "t%d" % asked.size(), "active_entitlements": []})


func restore_purchases() -> void:
	await _wait()
	restore_finished.emit({"success": true, "error": ""})


func _wait() -> void:
	for i in delay:
		await get_tree().process_frame
