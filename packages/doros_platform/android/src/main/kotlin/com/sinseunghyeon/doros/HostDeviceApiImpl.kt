package com.sinseunghyeon.doros

import android.content.Context
import android.content.Intent
import android.provider.Settings

/** 모든 빌드에 등록되는 기기 정보 API (Pigeon HostDeviceApi) */
class HostDeviceApiImpl(
    private val ctx: Context,
    private val host: PlatformHost,
) : HostDeviceApi {

    override fun capabilities(): CapabilitiesDto = CapabilitiesDto(
        deviceTzControl = FlavorBridge.isCrew,
        platform = "android",
        flavor = FlavorBridge.flavorName,
    )

    override fun currentDeviceTz(): DeviceTzDto = deviceTz(ctx)

    override fun openDateSettings() {
        val act = host.activity
        val intent = Intent(Settings.ACTION_DATE_SETTINGS)
        if (act != null) {
            act.startActivity(intent)
        } else {
            ctx.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        }
    }

    /** 네이티브 진단 버퍼를 꺼내고 비운다. 원본 로그는 Dart(DiagnosticLogRepository) */
    override fun drainNativeLog(): List<String> = Prefs(ctx).drainLog()

    companion object {
        /** 지금 기기 시간대 (HostDeviceApi.currentDeviceTz 와 시간대 이벤트가 같이 쓴다) */
        fun deviceTz(ctx: Context): DeviceTzDto {
            val zone = SysTz.current()
            val auto = DeviceSettings.autoTimeZone(ctx)
            return DeviceTzDto(
                zoneId = zone,
                offsetMinutes = ((Zones.offsetMsOf(zone) ?: 0) / 60_000).toLong(),
                autoTimeZone = if (auto < 0) null else auto.toLong(),
            )
        }
    }
}

/** 시스템 설정 읽기 도우미 */
object DeviceSettings {
    /** 1 = 자동, 0 = 수동, -1 = 알 수 없음 */
    fun autoTimeZone(ctx: Context): Int = try {
        Settings.Global.getInt(ctx.contentResolver, Settings.Global.AUTO_TIME_ZONE, -1)
    } catch (_: Throwable) {
        -1
    }
}
