package com.sinseunghyeon.doros

import android.content.Context
import android.os.Build

/**
 * 기존 `ship_time` prefs 브리지 (Pigeon ShipBridgeApi, 모든 flavor).
 *
 * 설정·오프셋·디데이·위젯 상태의 원본은 Dart 다 (SettingsRepository + WidgetBridge + ShipTimeService).
 * M6 이후 여기 남은 것은 아래뿐이다.
 * - [readLegacyPrefs]: 기존 사용자 값 1회 이전
 * - [mirrorLegacyPrefs]: Dart 설정을 비춰 둔다. crew 의 앱 밖 재연결(WirelessAdb.onAdbReady → 적용 대기)과
 *   스냅샷이 아직 없을 때의 위젯 폴백, crewDebug 훅이 같은 값을 보게 한다
 * - [getDeviceInfo], [setUseRoot]: 기기 정보와 루트 옵션 (루트·Device Owner 경로는 승현 님 결정으로 유지)
 */
class ShipBridgeApiImpl(
    private val ctx: Context,
    private val host: PlatformHost,
) : ShipBridgeApi {

    override fun readLegacyPrefs(): LegacyPrefsDto {
        val p = Prefs(ctx)
        return LegacyPrefsDto(
            offsetMinutes = p.offsetMinutes.toLong(),
            hasOffset = p.hasOffset,
            ddayTitle = p.ddayTitle,
            ddayDate = p.ddayDate,
            widgetOpacity = p.widgetOpacity.toLong(),
            sync = p.sync,
            useRoot = p.useRoot,
        )
    }

    override fun mirrorLegacyPrefs(prefs: LegacyPrefsDto) {
        val p = Prefs(ctx)
        val o = Zones.clamp(prefs.offsetMinutes.toInt())
        p.offsetMinutes = o
        p.sync = prefs.sync
        p.widgetOpacity = prefs.widgetOpacity.toInt()
        p.setDday(prefs.ddayTitle, prefs.ddayDate)
        FlavorBridge.onSettingsMirrored(ctx, o, prefs.sync)
    }

    override fun getDeviceInfo(): DeviceInfoDto = deviceInfo()

    override fun setUseRoot(enabled: Boolean, callback: (Result<DeviceInfoDto>) -> Unit) =
        host.async(callback) {
            FlavorBridge.setUseRoot(ctx, enabled)
            deviceInfo()
        }

    private fun deviceInfo(): DeviceInfoDto = DeviceInfoDto(
        sdk = Build.VERSION.SDK_INT.toLong(),
        release = Build.VERSION.RELEASE ?: "",
        device = "${Build.MANUFACTURER} ${Build.MODEL}",
        useRoot = Prefs(ctx).useRoot,
        rootVerified = FlavorBridge.rootVerified(),
    )
}
