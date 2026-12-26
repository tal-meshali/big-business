package com.talmeshali.bigbusiness.store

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
 * has the same methods and signals; every signal carries one JSON object.
 * Godot calls from its own thread, the SDK wants the main one. Built by
 * tools/android-store.sh; see docs/store-setup.md.
 */
class BBStore(godot: Godot) : GodotPlugin(godot) {
    /** The products behind the prices on screen: Play sells a product object, not an id. */
    private val products = HashMap<String, StoreProduct>()

    override fun getPluginName() = "BBStore"

    override fun getPluginSignals() = setOf(
        SignalInfo("prices", String::class.java),
        SignalInfo("bought", String::class.java),
        SignalInfo("restored", String::class.java),
    )

    private fun onMain(work: () -> Unit) {
        activity?.runOnUiThread(work)
    }

    private fun sendBought(result: String, error: String = "") {
        emitSignal("bought", JSONObject().put("result", result).put("error", error).toString())
    }

    private fun sendRestored(ok: Boolean, error: String = "") {
        emitSignal("restored", JSONObject().put("ok", ok).put("error", error).toString())
    }

    @UsedByGodot
    fun start(key: String, user_id: String) {
        onMain {
            val context = activity
            if (context != null && !Purchases.isConfigured) {
                Purchases.configure(PurchasesConfiguration.Builder(context, key).appUserID(user_id).build())
            }
        }
    }

    @UsedByGodot
    fun switch_user(user_id: String) {
        onMain {
            if (Purchases.isConfigured) {
                Purchases.sharedInstance.logIn(user_id, object : LogInCallback {
                    override fun onReceived(customerInfo: CustomerInfo, created: Boolean) {}
                    override fun onError(error: PurchasesError) {
                        Log.w("BBStore", "switching player failed: ${error.message}")
                    }
                })
            }
        }
    }

    @UsedByGodot
    fun load_prices(ids: String) {
        onMain {
            if (Purchases.isConfigured) askPrices(ids.split(",")) else emitSignal("prices", "{}")
        }
    }

    private fun askPrices(ids: List<String>) {
        Purchases.sharedInstance.getProducts(ids, object : GetStoreProductsCallback {
            override fun onReceived(storeProducts: List<StoreProduct>) {
                val prices = JSONObject()
                for (p in storeProducts) {
                    // A subscription's id comes as "id:base plan".
                    val id = p.id.substringBefore(':')
                    products[id] = p
                    prices.put(id, p.price.formatted)
                }
                emitSignal("prices", prices.toString())
            }

            override fun onError(error: PurchasesError) {
                Log.w("BBStore", "prices failed: ${error.message} ${error.underlyingErrorMessage}")
                emitSignal("prices", "{}")
            }
        })
    }

    @UsedByGodot
    fun buy(product_id: String) {
        onMain {
            val product = products[product_id]
            val screen = activity
            if (product == null || screen == null || !Purchases.isConfigured) {
                sendBought("failed", "no such product")
            } else {
                Purchases.sharedInstance.purchase(PurchaseParams.Builder(screen, product).build(), object : PurchaseCallback {
                    override fun onCompleted(storeTransaction: StoreTransaction, customerInfo: CustomerInfo) {
                        sendBought("bought")
                    }

                    override fun onError(error: PurchasesError, userCancelled: Boolean) {
                        when {
                            userCancelled -> sendBought("cancelled")
                            error.code == PurchasesErrorCode.PaymentPendingError -> sendBought("pending", error.message)
                            else -> sendBought("failed", "${error.message} ${error.underlyingErrorMessage ?: ""}")
                        }
                    }
                })
            }
        }
    }

    @UsedByGodot
    fun restore() {
        onMain {
            if (!Purchases.isConfigured) {
                sendRestored(false, "not started")
            } else {
                Purchases.sharedInstance.restorePurchases(object : ReceiveCustomerInfoCallback {
                    override fun onReceived(customerInfo: CustomerInfo) = sendRestored(true)
                    override fun onError(error: PurchasesError) = sendRestored(false, error.message)
                })
            }
        }
    }
}
