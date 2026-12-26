class_name StoreWords
## What the player reads when a payment ends, the same in the shop and on
## the Founder page. Never says money was taken when it may not have been,
## or the other way round.

const OPENING := "Opening the store…"
const PAID := "Paid. Getting it from the server…"
const PAID_OFFLINE := "Paid, but our server didn't answer. It arrives by itself as soon as it does; you won't pay twice."


## For every ending but BOUGHT.
static func ending(result: Purchases.Result) -> String:
	match result:
		Purchases.Result.CANCELLED:
			return "Nothing was bought."
		Purchases.Result.PENDING:
			return "Waiting for approval. It arrives here by itself once the store says yes."
	return "The store couldn't finish this. If you were charged, Restore purchases brings it in."
