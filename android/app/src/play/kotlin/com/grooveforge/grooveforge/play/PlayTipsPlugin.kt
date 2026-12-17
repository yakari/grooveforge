package com.grooveforge.grooveforge.play

import android.app.Activity
import android.os.Handler
import android.os.Looper
import android.util.Log
import com.android.billingclient.api.BillingClient
import com.android.billingclient.api.BillingClient.BillingResponseCode
import com.android.billingclient.api.BillingClient.ProductType
import com.android.billingclient.api.BillingClientStateListener
import com.android.billingclient.api.BillingFlowParams
import com.android.billingclient.api.BillingResult
import com.android.billingclient.api.ConsumeParams
import com.android.billingclient.api.PendingPurchasesParams
import com.android.billingclient.api.ProductDetails
import com.android.billingclient.api.Purchase
import com.android.billingclient.api.PurchasesUpdatedListener
import com.android.billingclient.api.QueryProductDetailsParams
import com.android.billingclient.api.QueryPurchasesParams
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Optional tips through Google Play Billing, for the Play Store build only.
 *
 * Google Play does not allow a link to an outside donation page, so on Play a
 * tip is a "consumable" in-app product: it unlocks nothing, and consuming it
 * right after the purchase lets the same person tip again later.
 *
 * This file lives under src/play, which only the Play build compiles (see
 * play.gradle). F-Droid deletes the folder before building, because the
 * billing library is not free software. MainActivity finds this class by
 * name, so the other builds do not need it to exist.
 *
 * Dart talks to it on [CHANNEL]:
 * - `products(ids)`: the tips Play can sell to this user, with their price in
 *   the user's currency. Empty when billing is unavailable (no Play Store
 *   account, app not installed from Play, products not set up yet).
 * - `purchase(id)`: opens Play's payment sheet and answers `purchased`,
 *   `pending`, `cancelled` or `failed`.
 */
class PlayTipsPlugin private constructor(
    private val activity: Activity,
) : MethodChannel.MethodCallHandler, PurchasesUpdatedListener {

    companion object {
        private const val TAG = "GrooveForgeTips"

        /** Name of the method channel shared with lib/services/play_tips.dart. */
        const val CHANNEL = "com.grooveforge/play_tips"

        /**
         * Entry point called by MainActivity through reflection, so that the
         * F-Droid and GitHub builds, which do not contain this class, still
         * compile. Kept from R8 shrinking by src/play/proguard-rules.pro.
         */
        @JvmStatic
        fun register(engine: FlutterEngine, activity: Activity) {
            val plugin = PlayTipsPlugin(activity)
            MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL)
                .setMethodCallHandler(plugin)
        }
    }

    private val mainHandler = Handler(Looper.getMainLooper())

    /**
     * Connection to the Play Store app. Automatic reconnection (Play Billing
     * Library 8 and later) re-binds the service if Play drops it, which it
     * does when the app sits in the background.
     */
    private val billingClient: BillingClient = BillingClient.newBuilder(activity)
        .setListener(this)
        .enablePendingPurchases(
            PendingPurchasesParams.newBuilder().enableOneTimeProducts().build()
        )
        .enableAutoServiceReconnection()
        .build()

    /** Product details from the last `products` call, by product id. */
    private val details = mutableMapOf<String, ProductDetails>()

    /**
     * The Dart call waiting for the payment sheet to close. Play reports the
     * outcome to [onPurchasesUpdated], not to launchBillingFlow, so the answer
     * is held here until then. Only one sheet can be open at a time.
     */
    private var pendingPurchase: MethodChannel.Result? = null

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "products" -> {
                val ids = call.argument<List<String>>("ids") ?: emptyList()
                withConnection(onFail = { result.success(emptyList<Any>()) }) {
                    consumeLeftovers()
                    queryProducts(ids, result)
                }
            }
            "purchase" -> {
                val id = call.argument<String>("id")
                if (id == null) {
                    result.success("failed")
                    return
                }
                withConnection(onFail = { result.success("failed") }) {
                    launchPurchase(id, result)
                }
            }
            else -> result.notImplemented()
        }
    }

    // ── Connection ────────────────────────────────────────────────────────

    /**
     * Runs [action] once the billing service is bound, connecting first if
     * needed. [onFail] runs instead when Play is missing or refuses (no Google
     * account, Play Store disabled, app sideloaded on some devices).
     */
    private fun withConnection(onFail: () -> Unit, action: () -> Unit) {
        if (billingClient.isReady) {
            action()
            return
        }
        billingClient.startConnection(object : BillingClientStateListener {
            override fun onBillingSetupFinished(result: BillingResult) {
                mainHandler.post {
                    if (result.responseCode == BillingResponseCode.OK) action() else onFail()
                }
            }

            // With automatic reconnection on, the next call reconnects by
            // itself; nothing to do here.
            override fun onBillingServiceDisconnected() {}
        })
    }

    // ── Products ──────────────────────────────────────────────────────────

    /**
     * Asks Play for [ids] and answers with the ones it knows, each with the
     * price already formatted for the user's country ("1,99 €", "$1.99").
     * Products not created in Play Console yet are simply left out.
     */
    private fun queryProducts(ids: List<String>, result: MethodChannel.Result) {
        if (ids.isEmpty()) {
            result.success(emptyList<Any>())
            return
        }
        val products = ids.map {
            QueryProductDetailsParams.Product.newBuilder()
                .setProductId(it)
                .setProductType(ProductType.INAPP)
                .build()
        }
        val params = QueryProductDetailsParams.newBuilder().setProductList(products).build()
        billingClient.queryProductDetailsAsync(params) { billingResult, queryResult ->
            mainHandler.post {
                if (billingResult.responseCode != BillingResponseCode.OK) {
                    Log.w(TAG, "products: ${billingResult.debugMessage}")
                    result.success(emptyList<Any>())
                    return@post
                }
                // Products Play left out, with the reason: NO_ELIGIBLE_OFFER
                // when no purchase option is active in the user's country,
                // PRODUCT_NOT_FOUND when the id does not exist (yet).
                for (missing in queryResult.unfetchedProductList) {
                    Log.w(TAG, "not fetched: ${missing.productId} (status ${missing.statusCode})")
                }
                val tips = queryResult.productDetailsList.mapNotNull(::describe)
                Log.i(TAG, "products: ${tips.size} of ${ids.size} available")
                result.success(tips)
            }
        }
    }

    /** Remembers [product] and turns it into the map Dart reads, or null if
     *  Play gave it no price (a product with no active purchase option). */
    private fun describe(product: ProductDetails): Map<String, Any>? {
        val offer = offerOf(product) ?: return null
        details[product.productId] = product
        return mapOf(
            "id" to product.productId,
            "price" to offer.formattedPrice,
            "priceMicros" to offer.priceAmountMicros,
        )
    }

    /**
     * The purchase option a tip is sold through. Play marks the first buy
     * option of a product as "backwards compatible" and returns it here; if
     * that flag was turned off in Play Console, fall back to the first
     * eligible option rather than hiding the tip.
     */
    private fun offerOf(product: ProductDetails): ProductDetails.OneTimePurchaseOfferDetails? =
        product.oneTimePurchaseOfferDetails
            ?: product.oneTimePurchaseOfferDetailsList?.firstOrNull()

    // ── Purchase ──────────────────────────────────────────────────────────

    /** Opens Play's payment sheet for tip [id]; [result] is answered when the
     *  sheet closes, in [onPurchasesUpdated]. */
    private fun launchPurchase(id: String, result: MethodChannel.Result) {
        val product = details[id]
        val offer = product?.let(::offerOf)
        if (product == null || offer == null || pendingPurchase != null) {
            result.success("failed")
            return
        }
        val productParams = BillingFlowParams.ProductDetailsParams.newBuilder()
            .setProductDetails(product)
        // A tip has one purchase option. Play Billing 9 may report no token
        // for it, in which case Play picks that default option itself.
        offer.offerToken?.let { productParams.setOfferToken(it) }
        val flowParams = BillingFlowParams.newBuilder()
            .setProductDetailsParamsList(listOf(productParams.build()))
            .build()
        pendingPurchase = result
        val launch = billingClient.launchBillingFlow(activity, flowParams)
        if (launch.responseCode != BillingResponseCode.OK) {
            Log.w(TAG, "launch: ${launch.debugMessage}")
            answerPurchase("failed")
        }
    }

    /** Play's report when the payment sheet closes, and later when a pending
     *  payment (cash at a shop, for example) goes through. */
    override fun onPurchasesUpdated(result: BillingResult, purchases: MutableList<Purchase>?) {
        mainHandler.post {
            when (result.responseCode) {
                BillingResponseCode.OK -> handlePurchases(purchases.orEmpty())
                BillingResponseCode.USER_CANCELED -> answerPurchase("cancelled")
                else -> {
                    Log.w(TAG, "purchase: ${result.debugMessage}")
                    answerPurchase("failed")
                }
            }
        }
    }

    /** Consumes every completed tip and tells Dart how the open sheet ended. */
    private fun handlePurchases(purchases: List<Purchase>) {
        var outcome = "failed"
        for (purchase in purchases) {
            when (purchase.purchaseState) {
                Purchase.PurchaseState.PURCHASED -> {
                    consume(purchase)
                    outcome = "purchased"
                }
                Purchase.PurchaseState.PENDING -> if (outcome != "purchased") outcome = "pending"
            }
        }
        answerPurchase(outcome)
    }

    /** Answers the waiting Dart call, if there is one. A pending payment that
     *  completes later arrives with no call waiting and is only consumed. */
    private fun answerPurchase(outcome: String) {
        pendingPurchase?.success(outcome)
        pendingPurchase = null
    }

    // ── Consumption ───────────────────────────────────────────────────────

    /**
     * Consumes [purchase]. For a tip that is the whole delivery: it tells Play
     * the purchase was received, which it requires within three days or it
     * refunds the user, and lets the same tip be bought again.
     */
    private fun consume(purchase: Purchase) {
        val params = ConsumeParams.newBuilder().setPurchaseToken(purchase.purchaseToken).build()
        billingClient.consumeAsync(params) { result, _ ->
            if (result.responseCode != BillingResponseCode.OK) {
                Log.w(TAG, "consume: ${result.debugMessage}")
            }
        }
    }

    /**
     * Consumes tips that were paid but never consumed: the app was closed
     * before Play answered, or a pending payment completed while it was not
     * running. Checked each time Preferences asks for the products.
     */
    private fun consumeLeftovers() {
        val params = QueryPurchasesParams.newBuilder().setProductType(ProductType.INAPP).build()
        billingClient.queryPurchasesAsync(params) { result, purchases ->
            if (result.responseCode != BillingResponseCode.OK) return@queryPurchasesAsync
            purchases
                .filter { it.purchaseState == Purchase.PurchaseState.PURCHASED }
                .forEach(::consume)
        }
    }
}
