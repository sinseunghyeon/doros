package com.sinseunghyeon.doros

import android.content.Context
import android.os.Build

/**
 * M3 이행용 브리지 (Pigeon ShipBridgeApi). 설정·상태의 주인이 아직 Kotlin(Prefs)이라
 * M2 까지의 MethodChannel 동작을 타입 있는 DTO 로 그대로 옮겼다.
 * M4 에서 설정·위젯 스냅샷이 Dart 로 옮겨지면 제거한다.
 *
 * 상태를 바꾸는 호출은 모두 백그라운드 실행기에서 돌고, 결과는 메인 스레드로 돌려준다.
 */
class ShipBridgeApiImpl(
    private val ctx: Context,
    private val host: PlatformHost,
) : ShipBridgeApi {

    override fun getSnapshot(callback: (Result<ShipSnapshotDto>) -> Unit) =
        host.async(callback) { snapshot(ctx) }

    override fun adjustOffset(deltaMinutes: Long, callback: (Result<ShipSnapshotDto>) -> Unit) =
        host.async(callback) {
            val o = ShipTimeController.adjust(ctx, deltaMinutes.toInt(), APPLY_BUDGET_MS)
            snapshot(ctx, o.ok, o.message)
        }

    override fun setOffset(offsetMinutes: Long, callback: (Result<ShipSnapshotDto>) -> Unit) =
        host.async(callback) {
            val o = ShipTimeController.setOffset(ctx, offsetMinutes.toInt(), APPLY_BUDGET_MS)
            snapshot(ctx, o.ok, o.message)
        }

    override fun reapply(callback: (Result<ShipSnapshotDto>) -> Unit) =
        host.async(callback) {
            val o = ShipTimeController.reapply(ctx)
            snapshot(ctx, o.ok, o.message)
        }

    override fun adoptSystemOffset(callback: (Result<ShipSnapshotDto>) -> Unit) =
        host.async(callback) {
            val p = Prefs(ctx)
            p.offsetMinutes = Zones.systemOffsetMinutes()
            p.setStatus(Prefs.STATE_NONE, "")
            DorosPlatformHooks.updateWidgets(ctx)
            snapshot(ctx)
        }

    override fun setSync(enabled: Boolean, callback: (Result<ShipSnapshotDto>) -> Unit) =
        host.async(callback) {
            val p = Prefs(ctx)
            p.sync = enabled
            p.setStatus(Prefs.STATE_NONE, "")
            DorosPlatformHooks.updateWidgets(ctx)
            snapshot(ctx)
        }

    override fun setDday(title: String, date: String?, callback: (Result<ShipSnapshotDto>) -> Unit) =
        host.async(callback) {
            if (date != null && date.isNotBlank() && Dday.daysLeft(date, 0) == null) {
                throw IllegalArgumentException("날짜 형식 오류: $date")
            }
            Prefs(ctx).setDday(title, date)
            DorosPlatformHooks.updateWidgets(ctx)
            snapshot(ctx)
        }

    override fun setWidgetOpacity(percent: Long, callback: (Result<ShipSnapshotDto>) -> Unit) =
        host.async(callback) {
            Prefs(ctx).widgetOpacity = percent.toInt()
            DorosPlatformHooks.updateWidgets(ctx)
            snapshot(ctx)
        }

    override fun setUseRoot(enabled: Boolean, callback: (Result<ShipSnapshotDto>) -> Unit) =
        host.async(callback) {
            FlavorBridge.setUseRoot(ctx, enabled)
            snapshot(ctx)
        }

    override fun getLog(): String = Prefs(ctx).log

    override fun clearLog() {
        Prefs(ctx).clearLog()
    }

    override fun reportError(message: String, stack: String?) {
        val text = if (stack.isNullOrBlank()) message else "$message\n$stack"
        DorosPlatformHooks.reportFailure(text)
    }

    companion object {
        private const val APPLY_BUDGET_MS = 15_000L

        /** 지금 상태를 타입 있는 스냅샷으로 */
        fun snapshot(ctx: Context, lastOk: Boolean? = null, lastMessage: String? = null): ShipSnapshotDto {
            val p = Prefs(ctx)
            val sysZone = SysTz.current()
            val o = p.offsetMinutes
            val zoneId = Zones.zoneId(o)
            val ddayDate = p.ddayDate
            val ddayDays = ddayDate?.let { Dday.daysLeft(it, o) }
            return ShipSnapshotDto(
                offsetMinutes = o.toLong(),
                label = Zones.label(o),
                zoneId = zoneId,
                systemSupported = zoneId != null,
                ddayTitle = p.ddayTitle,
                ddayDate = ddayDate,
                ddayDays = ddayDays,
                ddayLabel = ddayDays?.let { Dday.label(it) },
                widgetOpacity = p.widgetOpacity.toLong(),
                sync = p.sync,
                useRoot = p.useRoot,
                rootVerified = FlavorBridge.rootVerified(),
                statusState = p.statusState.toLong(),
                statusText = p.statusText,
                systemZone = sysZone,
                systemOffsetMinutes = ((Zones.offsetMsOf(sysZone) ?: 0) / 60_000).toLong(),
                autoTimeZone = DeviceSettings.autoTimeZone(ctx).toLong(),
                pendingApply = p.pendingApply,
                sentryEnabled = DorosPlatformHooks.sentryEnabled(),
                sdk = Build.VERSION.SDK_INT.toLong(),
                release = Build.VERSION.RELEASE ?: "",
                device = "${Build.MANUFACTURER} ${Build.MODEL}",
                lastOk = lastOk,
                lastMessage = lastMessage,
            )
        }
    }
}
