package com.sinseunghyeon.doros

import android.content.Context

/**
 * crew 네이티브의 기기 시간대 적용 진입점 (M6: 공용에서 crew 로 옮김).
 *
 * 오프셋·동기화 설정의 원본은 Dart(ShipTimeService) 다. 여기는
 * - [applyZone]: Dart 의 CrewControlApi.apply(zoneId)
 * - [reapply]: 앱이 꺼져 있을 때 ADB 가 다시 연결되면(WirelessAdb.onAdbReady) 적용 대기 값을 적용
 * - [adjust]/[setOffset]: crewDebug 의 DebugCommandReceiver (tool/emulator_test.sh) 전용
 * 만 맡는다. 오프셋은 Dart 가 비춰 준 `ship_time` 미러 값을 쓴다.
 */
object ShipTimeController {
    private val lock = Any()

    /** waiting: 권한 경로(ADB)가 없어 적용하지 못함 → 연결되면 자동 적용 */
    data class Outcome(val ok: Boolean, val message: String, val waiting: Boolean = false)

    /** Dart 가 고른 [zoneId] 를 적용한다. 미러 오프셋도 맞춰 둔다 (대기 중 재연결이 같은 zone 을 적용하도록) */
    fun applyZone(ctx: Context, zoneId: String, budgetMs: Long): Outcome? = synchronized(lock) {
        val offsetMs = Zones.offsetMsOf(zoneId) ?: return null
        val app = ctx.applicationContext
        val o = offsetMs / 60_000
        Prefs(app).offsetMinutes = o
        apply(app, o, zoneId, budgetMs)
    }

    fun adjust(ctx: Context, deltaMin: Int, budgetMs: Long = 8000): Outcome = synchronized(lock) {
        setOffset(ctx, Prefs(ctx).offsetMinutes + deltaMin, budgetMs)
    }

    fun setOffset(ctx: Context, newOffsetMin: Int, budgetMs: Long = 8000): Outcome = synchronized(lock) {
        val app = ctx.applicationContext
        val p = Prefs(app)
        val o = Zones.clamp(newOffsetMin)
        p.offsetMinutes = o
        if (!p.sync) {
            displayOnly(app, "표시 전용")
            return Outcome(true, "선박 시간 ${Zones.label(o)} (시스템 미연동)")
        }
        val target = Zones.zoneId(o)
        if (target == null) {
            displayOnly(app, "표시 전용 (시스템 시간대 없음)")
            p.appendLog(listOf("${Zones.label(o)}: 해당하는 시스템 시간대가 없어 표시만 함"))
            return Outcome(true, "선박 시간 ${Zones.label(o)} (시스템 시간대 없음 – 표시 전용)")
        }
        apply(app, o, target, budgetMs)
    }

    fun reapply(ctx: Context, budgetMs: Long = 15000): Outcome = setOffset(ctx, Prefs(ctx).offsetMinutes, budgetMs)

    /** Dart 설정이 미러될 때: 표시 전용이 된 값은 네이티브 재연결 때 예전 zone 을 적용하지 않도록 대기를 푼다 */
    fun onSettingsMirrored(ctx: Context, offsetMin: Int, sync: Boolean) {
        if (!sync || Zones.zoneId(offsetMin) == null) displayOnly(ctx, "표시 전용", updateWidgets = false)
    }

    private fun displayOnly(ctx: Context, text: String, updateWidgets: Boolean = true) {
        val p = Prefs(ctx)
        p.pendingApply = false
        p.setStatus(ApplyState.NONE, text)
        if (updateWidgets) DorosPlatformHooks.updateWidgets(ctx)
    }

    private fun apply(app: Context, offset: Int, target: String, budgetMs: Long): Outcome {
        val p = Prefs(app)
        p.setStatus(ApplyState.PENDING, "적용 중…")
        DorosPlatformHooks.updateWidgets(app)
        val out = FlavorBridge.applySystemZone(app, offset, target, budgetMs)
        p.pendingApply = out.waiting
        if (out.waiting) FlavorBridge.onWaitingApply(app)
        p.setStatus(
            when {
                out.ok -> ApplyState.OK
                out.waiting -> ApplyState.WAITING
                else -> ApplyState.FAIL
            },
            out.message,
        )
        DorosPlatformHooks.updateWidgets(app)
        return out
    }
}
