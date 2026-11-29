package com.sinseunghyeon.doros

import android.app.Activity
import android.content.Context

/**
 * Store flavor stub: no ADB, no hidden API, no WRITE_SECURE_SETTINGS.
 */
object FlavorBridge {
    const val isCrew: Boolean = false
    const val flavorName: String = "store"

    fun onAppStart(ctx: Context) {}
    fun onWidgetUpdate(ctx: Context) {}
    fun onWaitingApply(ctx: Context) {}
    fun sysProp(key: String): String? = null
    fun setUseRoot(ctx: Context, value: Boolean) {}

    fun adbConnect(ctx: Context): Map<String, Any?> =
        mapOf("adbConnectOk" to false, "adbError" to "스토어판에서는 지원하지 않아요")

    fun adbDisconnect() {}
    fun adbDiscoverPairingPort(ctx: Context): Int? = null

    fun adbPair(ctx: Context, port: Int, code: String): Map<String, Any?> =
        mapOf("adbPairOk" to false, "adbError" to "스토어판에서는 지원하지 않아요")

    fun startNotificationPairing(
        activity: Activity,
        reqCode: Int,
        onPending: () -> Unit,
        onDone: (Map<String, Any?>) -> Unit,
    ) {
        onDone(mapOf("started" to false, "reason" to "unsupported_flavor"))
    }

    fun onNotificationPermissionResult(activity: Activity, grantResults: IntArray): Map<String, Any?> =
        mapOf("started" to false, "reason" to "unsupported_flavor")

    fun openWirelessDebugging(ctx: Context) {}
    fun setAdbNoWifi(ctx: Context, value: Boolean) {}

    fun stateExtras(ctx: Context): Map<String, Any?> = mapOf(
        "rootVerified" to false,
        "adbSupported" to false,
        "adbConnected" to false,
        "adbNeedsPairing" to false,
        "adbError" to null,
        "adbVia" to null,
        "adbViaLoopback" to false,
        "wifiConnected" to false,
        "deviceOwner" to false,
        "secureSettings" to false,
        "adbWifiEnabled" to false,
    )

    fun applySystemZone(ctx: Context, offset: Int, target: String, budgetMs: Long): ShipTimeController.Outcome =
        ShipTimeController.Outcome(true, "선박 시간 ${Zones.label(offset)} (표시 전용)")
}
