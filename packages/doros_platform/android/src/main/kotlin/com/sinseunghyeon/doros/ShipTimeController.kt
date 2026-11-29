package com.sinseunghyeon.doros

import android.content.Context

/**
 * 선박 시간 변경의 단일 진입점. 위젯 버튼과 Flutter 앱 모두 여기를 호출한다.
 * 실제 시스템 시간대 적용은 flavor별 FlavorBridge(crew: ADB/DeviceOwner, store: 표시 전용)가 맡는다.
 */
object ShipTimeController {
    private val lock = Any()

    /** waiting: 권한 경로(ADB)가 없어 적용하지 못함 → 연결되면 자동 적용 */
    data class Outcome(val ok: Boolean, val message: String, val waiting: Boolean = false)

    fun adjust(ctx: Context, deltaMin: Int, budgetMs: Long = 8000): Outcome = synchronized(lock) {
        setOffset(ctx, Prefs(ctx).offsetMinutes + deltaMin, budgetMs)
    }

    fun setOffset(ctx: Context, newOffsetMin: Int, budgetMs: Long = 8000): Outcome = synchronized(lock) {
        val app = ctx.applicationContext
        val p = Prefs(app)
        val o = Zones.clamp(newOffsetMin)
        p.offsetMinutes = o
        if (!p.sync || !FlavorBridge.isCrew) {
            p.pendingApply = false
            p.setStatus(Prefs.STATE_NONE, "표시 전용")
            DorosPlatformHooks.updateWidgets(app)
            return Outcome(true, "선박 시간 ${Zones.label(o)} (시스템 미연동)")
        }
        val target = Zones.zoneId(o)
        if (target == null) {
            p.pendingApply = false
            p.setStatus(Prefs.STATE_NONE, "표시 전용 (시스템 시간대 없음)")
            p.appendLog(listOf("${Zones.label(o)}: 해당하는 시스템 시간대가 없어 표시만 함"))
            DorosPlatformHooks.updateWidgets(app)
            return Outcome(true, "선박 시간 ${Zones.label(o)} (시스템 시간대 없음 – 표시 전용)")
        }
        p.setStatus(Prefs.STATE_PENDING, "적용 중…")
        DorosPlatformHooks.updateWidgets(app)
        val out = FlavorBridge.applySystemZone(app, o, target, budgetMs)
        p.pendingApply = out.waiting
        if (out.waiting) FlavorBridge.onWaitingApply(app)
        p.setStatus(
            when {
                out.ok -> Prefs.STATE_OK
                out.waiting -> Prefs.STATE_WAITING
                else -> Prefs.STATE_FAIL
            },
            out.message,
        )
        DorosPlatformHooks.updateWidgets(app)
        out
    }

    fun reapply(ctx: Context, budgetMs: Long = 15000): Outcome = setOffset(ctx, Prefs(ctx).offsetMinutes, budgetMs)
}
