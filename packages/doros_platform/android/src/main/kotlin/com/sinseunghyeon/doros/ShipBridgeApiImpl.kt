package com.sinseunghyeon.doros

import android.content.Context
import android.os.Build

/**
 * M4 잔여 이행용 브리지 (Pigeon ShipBridgeApi).
 *
 * 선박 시간 오프셋·디데이·위젯 불투명도·동기화 설정과 적용 순서는 이제 Dart 가 원본이다
 * (SettingsRepository + WidgetBridge + DevicePlatform.control.apply). 여기 남은 것은
 * - 기존 `ship_time` prefs 1회 읽기(이전)와 미러 (crew 네이티브 재연결·디버그 훅·위젯 폴백용)
 * - 기기 정보, 루트 옵션, 진단 로그
 * 뿐이며 M5(로그 Dart화)·M6(죽은 Kotlin 삭제)에서 없앤다.
 */
class ShipBridgeApiImpl(
    private val ctx: Context,
    private val host: PlatformHost,
) : ShipBridgeApi {

    override fun readLegacyPrefs(): LegacyPrefsDto = legacy(ctx)

    override fun mirrorLegacyPrefs(prefs: LegacyPrefsDto) {
        val p = Prefs(ctx)
        val o = Zones.clamp(prefs.offsetMinutes.toInt())
        p.offsetMinutes = o
        p.sync = prefs.sync
        p.widgetOpacity = prefs.widgetOpacity.toInt()
        p.setDday(prefs.ddayTitle, prefs.ddayDate)
        // 표시 전용이 된 값은 네이티브 재연결 때 예전 zone 을 적용하지 않도록 대기를 푼다
        if (!prefs.sync || !FlavorBridge.isCrew || Zones.zoneId(o) == null) {
            p.pendingApply = false
            p.setStatus(Prefs.STATE_NONE, "표시 전용")
        }
    }

    override fun getDeviceInfo(): DeviceInfoDto = deviceInfo(ctx)

    override fun setUseRoot(enabled: Boolean, callback: (Result<DeviceInfoDto>) -> Unit) =
        host.async(callback) {
            FlavorBridge.setUseRoot(ctx, enabled)
            deviceInfo(ctx)
        }

    override fun getLog(): String = Prefs(ctx).log

    override fun clearLog() {
        Prefs(ctx).clearLog()
    }

    override fun appendLog(lines: List<String>) {
        if (lines.isNotEmpty()) Prefs(ctx).appendLog(lines)
    }

    override fun reportError(message: String, stack: String?) {
        val text = if (stack.isNullOrBlank()) message else "$message\n$stack"
        DorosPlatformHooks.reportFailure(text)
    }

    companion object {
        private const val K_OFFSET_MIN = "offset_min"
        private const val K_OFFSET_HOURS = "offset"

        /** 기존 `ship_time` prefs 값 (저장된 오프셋이 없으면 기존 Prefs 처럼 기기 오프셋) */
        fun legacy(ctx: Context): LegacyPrefsDto {
            val p = Prefs(ctx)
            val sp = ctx.applicationContext.getSharedPreferences("ship_time", Context.MODE_PRIVATE)
            return LegacyPrefsDto(
                offsetMinutes = p.offsetMinutes.toLong(),
                hasOffset = sp.contains(K_OFFSET_MIN) || sp.contains(K_OFFSET_HOURS),
                ddayTitle = p.ddayTitle,
                ddayDate = p.ddayDate,
                widgetOpacity = p.widgetOpacity.toLong(),
                sync = p.sync,
                useRoot = p.useRoot,
            )
        }

        fun deviceInfo(ctx: Context): DeviceInfoDto = DeviceInfoDto(
            sdk = Build.VERSION.SDK_INT.toLong(),
            release = Build.VERSION.RELEASE ?: "",
            device = "${Build.MANUFACTURER} ${Build.MODEL}",
            sentryEnabled = DorosPlatformHooks.sentryEnabled(),
            useRoot = Prefs(ctx).useRoot,
            rootVerified = FlavorBridge.rootVerified(),
        )
    }
}
