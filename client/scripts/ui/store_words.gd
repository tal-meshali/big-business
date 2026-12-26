class_name StoreWords
## What the player reads when a payment ends, the same in the shop and on
## the Founder page. Never says money was taken when it may not have been,
## or the other way round.

const OPENING := "Opening the store…"
const PAID := "Paid. Getting it from the server…"
const RESTORING := "Restoring purchases…"
const PAID_OFFLINE := "Paid, but our server didn't answer. It arrives by itself as soon as it does; you won't pay twice."
const PAID_LATE := "Paid. It is on its way and arrives here by itself in a moment."


## For every ending but BOUGHT.
static func ending(result: Purchases.Result) -> String:
	match result:
		Purchases.Result.CANCELLED:
			return "Nothing was bought."
		Purchases.Result.PENDING:
			return "Waiting for approval. It arrives here by itself once the store says yes."
		Purchases.Result.BUSY:
			return "Another purchase is still open. Finish or close that one first."
	return "The store couldn't finish this. If you were charged, Restore purchases brings it in."


## After a payment, once the server was asked (`res`), when nothing has
## arrived. `coins_up` when the balance grew anyway: the server had said so
## in an answer that got lost.
static func after_paying(res: Dictionary, coins_up: bool) -> String:
	if coins_up:
		return "Paid, and your coins are here. Thank you!"
	return PAID_OFFLINE if res.is_empty() else PAID_LATE


## After Net.restore_purchases. `found` when something came back.
static func restored(res: Dictionary, found: bool) -> String:
	if res.is_empty():
		return "Could not reach our server. Try again in a moment."
	if found:
		return "Your purchases are back."
	if not res.get("configured", false):
		return "Buying opens soon. Nothing to restore yet."
	if not res.get("restored", true):
		return "The store did not answer. Try again in a moment."
	return "Your purchases are up to date."


## The thanks for Net.take_purchase_news(); "" for no news.
static func thanks(news: Dictionary) -> String:
	var words := PackedStringArray()
	if news.get("founder", false):
		words.append("Founder is yours. Welcome!")
	if news.get("plus", false):
		words.append("Welcome to Plus!")
	if int(news.get("coins", 0)) > 0:
		words.append("+%s coins." % CoinPackTile.grouped(int(news["coins"])))
	if news.get("test", false):
		words.append("A test purchase: no money was charged.")
	elif words.size() == 1 and news.has("coins"):
		words.append("Thank you!")
	return " ".join(words)


## Why nothing can be bought in this build.
static func no_store() -> String:
	return "This version of the game cannot sell yet." if OS.has_feature("mobile") else "Buying needs the App Store or Google Play app on a phone."
