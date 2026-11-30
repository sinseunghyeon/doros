package com.sinseunghyeon.doros

import android.app.Activity
import android.content.Context
import io.flutter.plugin.common.BinaryMessenger

/**
 * store flavor 스텁: 기기 시간대 제어 없음 (표시 전용).
 * 무선 디버깅·숨김 API·보안 설정 권한 코드는 crew 소스셋에만 있다.
 */
object FlavorBridge {
    const val isCrew: Boolean = false
    const val flavorName: String = "store"

    /** store 는 CrewControlApi 를 등록하지 않는다 → Dart 는 GuideDevicePlatform 을 쓴다 */
    @Suppress("UNUSED_PARAMETER")
    fun registerCrewApi(messenger: BinaryMessenger, ctx: Context, host: PlatformHost) {}

    @Suppress("UNUSED_PARAMETER")
    fun unregisterCrewApi(messenger: BinaryMessenger) {}

    fun rootVerified(): Boolean? = null

    fun onAppStart(ctx: Context) {}
    fun onWidgetUpdate(ctx: Context) {}
    fun onWaitingApply(ctx: Context) {}
    fun sysProp(key: String): String? = null
    fun setUseRoot(ctx: Context, value: Boolean) {}

    fun adbConnect(ctx: Context): Map<String, Any?> =
        mapOf("adbConnectOk" to false, "adbError" to "스토어판에서는 지원하지 않아요")

    fun adbDisconnect(ctx: Context, revokeSecureSettings: Boolean) {}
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
