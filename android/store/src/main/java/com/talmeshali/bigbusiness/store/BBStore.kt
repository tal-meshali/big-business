package com.talmeshali.bigbusiness.store

import android.app.Activity
import android.util.Log
import com.revenuecat.purchases.CustomerInfo
import com.revenuecat.purchases.PurchaseParams
import com.revenuecat.purchases.Purchases
import com.revenuecat.purchases.PurchasesConfiguration
import com.revenuecat.purchases.PurchasesError
import com.revenuecat.purchases.PurchasesErrorCode
import com.revenuecat.purchases.interfaces.GetStoreProductsCallback
import com.revenuecat.purchases.interfaces.LogInCallback
import com.revenuecat.purchases.interfaces.PurchaseCallback
import com.revenuecat.purchases.interfaces.ReceiveCustomerInfoCallback
import com.revenuecat.purchases.models.StoreProduct
import com.revenuecat.purchases.models.StoreTransaction
import org.godotengine.godot.Godot
import org.godotengine.godot.plugin.GodotPlugin
import org.godotengine.godot.plugin.SignalInfo
import org.godotengine.godot.plugin.UsedByGodot
import org.json.JSONObject

/**
 * Google Play purchases for the game, through RevenueCat's SDK.
 *
 * GDScript side: client/scripts/net/purchases.gd. The iOS plugin (ios/store)
 * has the same methods and signals; every signal carries one JSON object,
 * with what was asked about in "for".
 * Godot calls from its own thread, the SDK wants the main one. Built by
 * tools/android-store.sh; see docs/store-setup.md.
 */
class BBStore(godot: Godot) : GodotPlugin(godot) {
    /** The products behind the prices on screen: Play sells a product object, not an id. */
    private val products = HashMap<String, StoreProduct>()

    override fun getPluginName() = "BBStore"

    override fun getPluginSignals() = setOf(
        SignalInfo("started", String::class.java),
        SignalInfo("prices", String::class.java),
        SignalInfo("bought", String::class.java),
        SignalInfo("restored", String::class.java),
    )

    /** Runs `work` with the screen on the main thread, or `gone` when the app has none now. */
    private fun onMain(gone: (String) -> Unit, work: (Activity) -> Unit) {
        val screen = activity
        if (screen == null) gone("the app is closing") else screen.runOnUiThread { work(screen) }
    }

    private fun sendStarted(user: String, ok: Boolean, error: String = "") {
        emitSignal("started", JSONObject().put("for", user).put("ok", ok).put("error", error).toString())
    }

    private fun sendPrices(ids: String, prices: JSONObject = JSONObject()) {
        emitSignal("prices", JSONObject().put("for", ids).put("prices", prices).toString())
    }

    private fun sendBought(product: String, result: String, error: String = "") {
        emitSignal("bought", JSONObject().put("for", product).put("result", result).put("error", error).toString())
    }

    private fun sendRestored(ok: Boolean, error: String = "") {
        emitSignal("restored", JSONObject().put("ok", ok).put("error", error).toString())
    }

    /** The first call sets the SDK up; later ones switch the player. */
    @UsedByGodot
    fun start(key: String, user_id: String) {
        onMain({ sendStarted(user_id, false, it) }) { screen ->
            if (!Purchases.isConfigured) {
                Purchases.configure(PurchasesConfiguration.Builder(screen, key).appUserID(user_id).build())
                sendStarted(user_id, true)
            } else {
                Purchases.sharedInstance.logIn(user_id, object : LogInCallback {
                    override fun onReceived(customerInfo: CustomerInfo, created: Boolean) = sendStarted(user_id, true)
                    override fun onError(error: PurchasesError) = sendStarted(user_id, false, error.message)
                })
            }
        }
    }

    @UsedByGodot
    fun load_prices(ids: String) {
        onMain({ sendPrices(ids) }) {
            if (Purchases.isConfigured) askPrices(ids) else sendPrices(ids)
        }
    }

    private fun askPrices(ids: String) {
        Purchases.sharedInstance.getProducts(ids.split(","), object : GetStoreProductsCallback {
            override fun onReceived(storeProducts: List<StoreProduct>) {
                val prices = JSONObject()
                for (p in storeProducts) {
                    // A subscription's id comes as "id:base plan".
                    val id = p.id.substringBefore(':')
                    products[id] = p
                    prices.put(id, p.price.formatted)
                }
                sendPrices(ids, prices)
            }

            override fun onError(error: PurchasesError) {
                Log.w("BBStore", "prices failed: ${error.message} ${error.underlyingErrorMessage}")
                sendPrices(ids)
            }
        })
    }

    /**
     * WHY: a sign-in the game gave up on may still have gone through since,
     * and a payment must not go to another player.
     */
    private fun holds(user: String) = Purchases.isConfigured && Purchases.sharedInstance.appUserID == user

    @UsedByGodot
    fun buy(product_id: String, user_id: String) {
        onMain({ sendBought(product_id, "failed", it) }) { screen ->
            val product = products[product_id]
            if (!holds(user_id)) {
                sendBought(product_id, "failed", "wrong player")
            } else if (product == null) {
                sendBought(product_id, "failed", "no such product")
            } else {
                Purchases.sharedInstance.purchase(PurchaseParams.Builder(screen, product).build(), object : PurchaseCallback {
                    override fun onCompleted(storeTransaction: StoreTransaction, customerInfo: CustomerInfo) {
                        sendBought(product_id, "bought")
                    }

                    override fun onError(error: PurchasesError, userCancelled: Boolean) {
                        when {
                            userCancelled -> sendBought(product_id, "cancelled")
                            error.code == PurchasesErrorCode.PaymentPendingError -> sendBought(product_id, "pending", error.message)
                            else -> sendBought(product_id, "failed", "${error.message} ${error.underlyingErrorMessage ?: ""}")
                        }
                    }
                })
            }
        }
    }

    @UsedByGodot
    fun restore(user_id: String) {
        onMain({ sendRestored(false, it) }) {
            if (!holds(user_id)) {
                sendRestored(false, "wrong player")
            } else {
                Purchases.sharedInstance.restorePurchases(object : ReceiveCustomerInfoCallback {
                    override fun onReceived(customerInfo: CustomerInfo) = sendRestored(true)
                    override fun onError(error: PurchasesError) = sendRestored(false, error.message)
                })
            }
        }
    }
}
