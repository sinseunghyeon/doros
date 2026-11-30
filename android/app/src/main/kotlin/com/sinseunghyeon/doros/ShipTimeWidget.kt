package com.sinseunghyeon.doros

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.net.Uri
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetBackgroundIntent
import es.antonborri.home_widget.HomeWidgetPlugin
import org.json.JSONArray

/**
 * 홈 화면 위젯 (M4).
 *
 * 표시: Dart 가 home_widget 으로 저장한 스냅샷(04-platform §4, `v`=1)을 읽어 그린다.
 *   - 머리글은 `dday_slots` 중 지금 시각의 칸 (7일이 지나면 기존 Prefs 디데이로 계산)
 *   - 상태는 시스템 시간대 오프셋과 `clock_zone` 오프셋이 같은지로 status_match / status_mismatch
 *   - 스냅샷이 아직 없으면(`v` 없음 — 업데이트 직후 앱을 열기 전) 기존 Prefs 경로로 그린다
 * 버튼: `doros://widget/adjust?delta=±60/±30` 를 home_widget 백그라운드 콜백(Dart)으로 보낸다.
 *   Dart 콜백이 아직 등록되지 않았으면(handle 0, 업데이트 후 앱을 열기 전) 버튼이 앱을 연다.
 *   오프셋 계산·적용은 모두 Dart 가 한다 (M6: 위젯의 네이티브 조정 경로 삭제).
 */
open class ShipTimeWidget : AppWidgetProvider() {

    override fun onUpdate(ctx: Context, mgr: AppWidgetManager, ids: IntArray) {
        WidgetUpdater.updateAll(ctx)
        // 앱 업데이트 후에도 불리므로, 풀린 Wi-Fi 감시·연결 유지 작업을 다시 등록한다
        FlavorBridge.onWidgetUpdate(ctx)
    }

    override fun onReceive(ctx: Context, intent: Intent) {
        when (intent.action) {
            ACTION_PLUS, ACTION_MINUS, ACTION_PLUS30, ACTION_MINUS30 -> {
                val delta = when (intent.action) {
                    ACTION_PLUS -> 60
                    ACTION_MINUS -> -60
                    ACTION_PLUS30 -> 30
                    else -> -30
                }
                // 업데이트 전에 그려진 위젯의 예전 버튼: Dart 콜백이 있으면 그쪽으로 넘긴다
                if (WidgetUpdater.hasDartCallback(ctx)) {
                    try {
                        WidgetUpdater.adjustIntent(ctx, delta).send()
                        return
                    } catch (_: Throwable) {
                    }
                }
                // Dart 콜백이 아직 없음(업데이트 후 앱을 한 번도 열지 않음): 네이티브 조정 경로는 M6 에서 없앴다.
                // 다시 그려서 버튼을 "앱 열기"로 바꾼다
                WidgetUpdater.updateAll(ctx)
            }
            Intent.ACTION_TIMEZONE_CHANGED, Intent.ACTION_TIME_CHANGED, ACTION_DAY_TICK -> WidgetUpdater.updateAll(ctx)
            else -> super.onReceive(ctx, intent)
        }
    }

    companion object {
        const val ACTION_PLUS = "com.sinseunghyeon.doros.PLUS"
        const val ACTION_MINUS = "com.sinseunghyeon.doros.MINUS"
        const val ACTION_PLUS30 = "com.sinseunghyeon.doros.PLUS30"
        const val ACTION_MINUS30 = "com.sinseunghyeon.doros.MINUS30"

        /** 선박 시간 자정(디데이 칸 경계)에 위젯을 갱신 */
        const val ACTION_DAY_TICK = "com.sinseunghyeon.doros.DAY_TICK"
    }
}

/** Dart `WidgetSnapshot.toWidgetData()` 의 Kotlin 판 (읽기 전용). */
internal class WidgetSnapshot(
    val offsetLabel: String,
    val clockZone: String,
    val header: String,
    val statusMatch: String,
    val statusMismatch: String,
    val opacity: Int,
    /** (선박 시간 그날 0시 epoch ms, 머리글) — 시간순 */
    val slots: List<Pair<Long, String>>,
) {
    /** 지금 시각의 머리글. 첫 칸 전이면 header, 마지막 칸이 끝났으면 null(호출자가 계산). */
    fun headerAt(nowMs: Long): String? {
        if (slots.isEmpty()) return header
        if (nowMs < slots.first().first) return header
        if (nowMs >= slots.last().first + DAY_MS) return null
        return slots.last { it.first <= nowMs }.second
    }

    /** 다음 칸 경계 (없으면 null) */
    fun nextBoundary(nowMs: Long): Long? = slots.firstOrNull { it.first > nowMs }?.first
        ?: slots.lastOrNull()?.let { it.first + DAY_MS }?.takeIf { it > nowMs }

    companion object {
        const val SCHEMA_VERSION = 1
        const val DAY_MS = 86_400_000L

        fun read(ctx: Context): WidgetSnapshot? = try {
            parse(HomeWidgetPlugin.getData(ctx))
        } catch (_: Throwable) {
            null
        }

        fun parse(sp: SharedPreferences): WidgetSnapshot? {
            val all = sp.all
            val v = intOf(all["v"]) ?: return null
            if (v != SCHEMA_VERSION) return null
            val clock = all["clock_zone"] as? String ?: return null
            return WidgetSnapshot(
                offsetLabel = all["offset_label"] as? String ?: "",
                clockZone = clock,
                header = all["header"] as? String ?: "SHIP TIME",
                statusMatch = all["status_match"] as? String ?: "",
                statusMismatch = all["status_mismatch"] as? String ?: "",
                opacity = (intOf(all["opacity"]) ?: 90).coerceIn(0, 100),
                slots = slotsOf(all["dday_slots"] as? String),
            )
        }

        private fun intOf(o: Any?): Int? = when (o) {
            is Int -> o
            is Long -> o.toInt()
            is String -> o.toIntOrNull()
            else -> null
        }

        private fun slotsOf(json: String?): List<Pair<Long, String>> {
            if (json.isNullOrBlank()) return emptyList()
            return try {
                val a = JSONArray(json)
                (0 until a.length()).mapNotNull { i ->
                    val o = a.optJSONObject(i) ?: return@mapNotNull null
                    if (!o.has("from")) return@mapNotNull null
                    o.getLong("from") to o.optString("label", "")
                }.sortedBy { it.first }
            } catch (_: Throwable) {
                emptyList()
            }
        }
    }
}

object WidgetUpdater {
    fun updateAll(ctx: Context) {
        val mgr = AppWidgetManager.getInstance(ctx)
        val snap = WidgetSnapshot.read(ctx)
        updateProvider(ctx, mgr, ShipTimeWidget::class.java, R.layout.widget_ship_time, snap)
        updateProvider(ctx, mgr, ShipTimeWidgetLarge::class.java, R.layout.widget_ship_time_large, snap)
        scheduleDayTick(ctx, mgr, snap)
    }

    /** Dart 백그라운드 콜백이 등록됐는지 (앱을 한 번이라도 열었는지) */
    fun hasDartCallback(ctx: Context): Boolean = try {
        HomeWidgetPlugin.getHandle(ctx) != 0L && HomeWidgetPlugin.getDispatcherHandle(ctx) != 0L
    } catch (_: Throwable) {
        false
    }

    fun adjustIntent(ctx: Context, delta: Int): PendingIntent =
        HomeWidgetBackgroundIntent.getBroadcast(ctx, Uri.parse("doros://widget/adjust?delta=$delta"))

    /**
     * 디데이가 있고 위젯이 하나라도 있으면 다음 선박 시간 자정(칸 경계)에 갱신 알람을 건다.
     * 정확한 알람 권한 없이 쓰는 비정확 알람이라 Doze 중에는 몇 분 늦을 수 있다.
     */
    private fun scheduleDayTick(ctx: Context, mgr: AppWidgetManager, snap: WidgetSnapshot?) {
        val am = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val pi = actionIntent(ctx, ShipTimeWidget.ACTION_DAY_TICK, REQ_DAY_TICK)
        val p = Prefs(ctx)
        val hasWidget = mgr.getAppWidgetIds(ComponentName(ctx, ShipTimeWidget::class.java)).isNotEmpty() ||
            mgr.getAppWidgetIds(ComponentName(ctx, ShipTimeWidgetLarge::class.java)).isNotEmpty()
        val now = System.currentTimeMillis()
        val next: Long? = when {
            !hasWidget -> null
            snap != null && snap.slots.isNotEmpty() ->
                snap.nextBoundary(now) ?: p.ddayDate?.let { Dday.nextMidnightMs(p.offsetMinutes, now) }
            snap != null -> null
            p.ddayDate != null -> Dday.nextMidnightMs(p.offsetMinutes, now)
            else -> null
        }
        if (next == null) {
            am.cancel(pi)
            return
        }
        // 자정 직후에 깨워 날짜 경계를 확실히 넘긴다
        am.setAndAllowWhileIdle(AlarmManager.RTC, next + 5_000, pi)
    }

    private fun updateProvider(ctx: Context, mgr: AppWidgetManager, cls: Class<*>, layout: Int, snap: WidgetSnapshot?) {
        val ids = mgr.getAppWidgetIds(ComponentName(ctx, cls))
        if (ids.isEmpty()) return
        val views = if (snap != null) buildFromSnapshot(ctx, layout, snap) else buildLegacy(ctx, layout)
        for (id in ids) mgr.updateAppWidget(id, views)
    }

    // ── M4: Dart 스냅샷 ──────────────────────────────────────────────────────

    private fun buildFromSnapshot(ctx: Context, layout: Int, s: WidgetSnapshot): RemoteViews {
        val now = System.currentTimeMillis()
        val v = RemoteViews(ctx.packageName, layout)
        v.setTextViewText(R.id.offset_label, s.offsetLabel)
        v.setString(R.id.ship_clock, "setTimeZone", s.clockZone)
        v.setString(R.id.utc_clock, "setTimeZone", "Etc/UTC")
        v.setTextViewText(R.id.header, s.headerAt(now) ?: headerText(Prefs(ctx), Prefs(ctx).offsetMinutes))
        v.setInt(R.id.widget_bg, "setImageAlpha", s.opacity * 255 / 100)

        val (text, color) = snapshotStatus(s)
        v.setTextViewText(R.id.status, text)
        v.setTextColor(R.id.status, ctx.getColor(color))
        bindButtons(ctx, v, dart = hasDartCallback(ctx))
        return v
    }

    private fun snapshotStatus(s: WidgetSnapshot): Pair<String, Int> {
        val sys = Zones.offsetMsOf(SysTz.current())
        val clock = Zones.offsetMsOf(s.clockZone)
        val match = sys != null && sys == clock
        val text = if (match) s.statusMatch else s.statusMismatch
        val color = when {
            text == "적용 실패" -> R.color.status_fail
            s.statusMatch == s.statusMismatch -> if (text == "표시 전용") R.color.widget_sub else R.color.status_warn
            match -> R.color.status_ok
            else -> R.color.status_warn
        }
        return text to color
    }

    // ── 기존 Prefs 경로 (스냅샷이 없을 때) ────────────────────────────────────

    private fun buildLegacy(ctx: Context, layout: Int): RemoteViews {
        val p = Prefs(ctx)
        val o = p.offsetMinutes
        val v = RemoteViews(ctx.packageName, layout)
        v.setTextViewText(R.id.offset_label, Zones.label(o))
        v.setString(R.id.ship_clock, "setTimeZone", Zones.displayZoneId(o))
        v.setString(R.id.utc_clock, "setTimeZone", "Etc/UTC")
        v.setTextViewText(R.id.header, headerText(p, o))
        v.setInt(R.id.widget_bg, "setImageAlpha", p.widgetOpacity * 255 / 100)

        val (text, color) = statusOf(p, o)
        v.setTextViewText(R.id.status, text)
        v.setTextColor(R.id.status, ctx.getColor(color))
        bindButtons(ctx, v, dart = hasDartCallback(ctx))
        return v
    }

    /** 디데이가 있으면 "D-12 입항", 없으면 "SHIP TIME" */
    private fun headerText(p: Prefs, o: Int): String {
        val date = p.ddayDate ?: return "SHIP TIME"
        val days = Dday.daysLeft(date, o) ?: return "SHIP TIME"
        return listOf(Dday.label(days), p.ddayTitle).filter { it.isNotBlank() }.joinToString(" ")
    }

    /** 스냅샷이 없을 때: 적용 상태는 Dart 가 알므로 시스템 시간대와 맞는지만 본다 */
    private fun statusOf(p: Prefs, o: Int): Pair<String, Int> {
        if (!p.sync) return "표시 전용" to R.color.widget_sub
        if (Zones.zoneId(o) == null) return "표시 전용" to R.color.status_warn
        val sysMs = Zones.offsetMsOf(SysTz.current())
        return if (sysMs == o * 60_000) "시스템 연동" to R.color.status_ok
        else "기기 시계와 다름" to R.color.status_warn
    }

    // ── 공통 ──────────────────────────────────────────────────────────────

    private fun bindButtons(ctx: Context, v: RemoteViews, dart: Boolean) {
        val open = PendingIntent.getActivity(
            ctx,
            3,
            Intent(ctx, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        // Dart 콜백이 없으면(업데이트 후 앱을 열기 전) ± 버튼도 앱을 연다. 열리면 콜백이 등록되고 다시 그려진다
        fun btn(delta: Int): PendingIntent = if (dart) adjustIntent(ctx, delta) else open
        v.setOnClickPendingIntent(R.id.btn_minus, btn(-60))
        v.setOnClickPendingIntent(R.id.btn_plus, btn(60))
        v.setOnClickPendingIntent(R.id.btn_minus30, btn(-30))
        v.setOnClickPendingIntent(R.id.btn_plus30, btn(30))
        v.setOnClickPendingIntent(R.id.clock_area, open)
    }

    private fun actionIntent(ctx: Context, action: String, req: Int): PendingIntent {
        val i = Intent(ctx, ShipTimeWidget::class.java).setAction(action)
        return PendingIntent.getBroadcast(ctx, req, i, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
    }

    private const val REQ_DAY_TICK = 6
}

/** 큰 고양이 위젯 — 동작은 작은 위젯과 동일, 레이아웃만 다르다. */
class ShipTimeWidgetLarge : ShipTimeWidget()
