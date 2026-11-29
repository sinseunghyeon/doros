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

    override fun currentDeviceTz(): DeviceTzDto {
        val zone = SysTz.current()
        val auto = DeviceSettings.autoTimeZone(ctx)
        return DeviceTzDto(
            zoneId = zone,
            offsetMinutes = ((Zones.offsetMsOf(zone) ?: 0) / 60_000).toLong(),
            autoTimeZone = if (auto < 0) null else auto.toLong(),
        )
    }

    override fun openDateSettings() {
        val act = host.activity
        val intent = Intent(Settings.ACTION_DATE_SETTINGS)
        if (act != null) {
            act.startActivity(intent)
        } else {
            ctx.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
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
