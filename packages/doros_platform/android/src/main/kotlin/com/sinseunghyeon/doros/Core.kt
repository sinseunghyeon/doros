package com.sinseunghyeon.doros

import android.content.Context
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone

/**
 * 선박 시간은 30분 단위 UTC 오프셋(분)으로 다룬다. (-12:00 ~ +14:00)
 * 정시 값은 Etc/GMT±N 으로, 30분 값은 DST 없는 실제 시간대가 있을 때만 시스템에 적용한다.
 */
object Zones {
    const val MIN = -12 * 60
    const val MAX = 14 * 60
    const val STEP = 30

    /** 범위 안으로 자르고 30분 단위로 반올림 */
    fun clamp(min: Int): Int {
        val c = min.coerceIn(MIN, MAX)
        return Math.floorDiv(c + STEP / 2, STEP) * STEP
    }

    /**
     * 30분 오프셋 중 DST 없이 고정된 tzdata 시간대 (2026 기준).
     * 나머지 30분 값(+1:30 등)은 시스템 시간대가 없어 표시 전용이다.
     */
    private val HALF_HOUR = mapOf(
        -570 to "Pacific/Marquesas",
        210 to "Asia/Tehran",
        270 to "Asia/Kabul",
        330 to "Asia/Kolkata",
        390 to "Asia/Yangon",
        570 to "Australia/Darwin",
    )

    /**
     * 시스템에 적용할 시간대 ID. 없으면 null (표시 전용).
     * POSIX 규칙상 Etc/GMT 의 부호는 반대다. UTC+9 → "Etc/GMT-9"
     * tzdata 에 Etc/GMT-14 ~ Etc/GMT+12 가 모두 존재한다.
     */
    fun zoneId(min: Int): String? {
        if (min % 60 != 0) {
            val id = HALF_HOUR[min] ?: return null
            return id.takeIf { offsetMsOf(it) == min * 60_000 }
        }
        val h = min / 60
        return when {
            h == 0 -> "Etc/GMT"
            h > 0 -> "Etc/GMT-$h"
            else -> "Etc/GMT+${-h}"
        }
    }

    /** 위젯 TextClock 표시용. 시스템 시간대가 없으면 java.util.TimeZone 사용자 지정 ID("GMT+01:30") */
    fun displayZoneId(min: Int): String = zoneId(min) ?: run {
        val a = Math.abs(min)
        String.format(Locale.US, "GMT%s%02d:%02d", if (min < 0) "-" else "+", a / 60, a % 60)
    }

    fun label(min: Int): String {
        val sign = if (min < 0) "-" else "+"
        val a = Math.abs(min)
        return if (a % 60 == 0) "UTC$sign${a / 60}" else "UTC$sign${a / 60}:${(a % 60).toString().padStart(2, '0')}"
    }

    fun offsetMsOf(zoneId: String?): Int? {
        if (zoneId.isNullOrBlank()) return null
        return TimeZone.getTimeZone(zoneId).getOffset(System.currentTimeMillis())
    }

    /** 현재 시스템 오프셋을 분 단위로 (30분 단위 반올림) */
    fun systemOffsetMinutes(): Int {
        val ms = offsetMsOf(SysTz.current()) ?: TimeZone.getDefault().getOffset(System.currentTimeMillis())
        return clamp(ms / 60_000)
    }
}

/** 디데이: 선박 시간 기준 오늘부터 목표일까지 남은 날 수 */
object Dday {
    /** "yyyy-MM-dd" → 남은 날 수 (오늘 = 0, 지났으면 음수). 형식이 틀리면 null */
    fun daysLeft(date: String, offsetMin: Int, nowMs: Long = System.currentTimeMillis()): Long? {
        val target = epochDay(date) ?: return null
        val today = Math.floorDiv(nowMs + offsetMin * 60_000L, 86_400_000L)
        return target - today
    }

    /** 0 → "D-Day", 12 → "D-12", -3 → "D+3" */
    fun label(days: Long): String = when {
        days == 0L -> "D-Day"
        days > 0 -> "D-$days"
        else -> "D+${-days}"
    }

    /** 다음 선박 시간 자정 (위젯 디데이 갱신 시각) */
    fun nextMidnightMs(offsetMin: Int, nowMs: Long = System.currentTimeMillis()): Long {
        val off = offsetMin * 60_000L
        return (Math.floorDiv(nowMs + off, 86_400_000L) + 1) * 86_400_000L - off
    }

    private fun epochDay(date: String): Long? {
        val m = Regex("""(\d{4})-(\d{2})-(\d{2})""").matchEntire(date.trim()) ?: return null
        val (y, mo, d) = m.destructured
        val cal = java.util.Calendar.getInstance(TimeZone.getTimeZone("UTC")).apply {
            isLenient = false
            clear()
            set(y.toInt(), mo.toInt() - 1, d.toInt())
        }
        return try {
            Math.floorDiv(cal.timeInMillis, 86_400_000L)
        } catch (_: IllegalArgumentException) {
            null
        }
    }
}

/** 현재 시스템 시간대 조회 */
object SysTz {
    fun current(): String =
        FlavorBridge.sysProp("persist.sys.timezone")?.takeIf { it.isNotBlank() }
            ?: TimeZone.getDefault().id
}

class Prefs(ctx: Context) {
    private val sp = ctx.applicationContext.getSharedPreferences("ship_time", Context.MODE_PRIVATE)

    var offsetMinutes: Int
        get() = when {
            sp.contains(K_OFFSET_MIN) -> Zones.clamp(sp.getInt(K_OFFSET_MIN, 540))
            sp.contains(K_OFFSET_HOURS) -> Zones.clamp(sp.getInt(K_OFFSET_HOURS, 9) * 60)
            else -> Zones.systemOffsetMinutes()
        }
        set(v) {
            val c = Zones.clamp(v)
            sp.edit().putInt(K_OFFSET_MIN, c).remove(K_OFFSET_HOURS).commit()
        }

    var ddayTitle: String
        get() = sp.getString(K_DDAY_TITLE, "") ?: ""
        set(v) { sp.edit().putString(K_DDAY_TITLE, v.trim()).commit() }

    var ddayDate: String?
        get() = sp.getString(K_DDAY_DATE, null)?.takeIf { it.isNotBlank() }
        set(v) {
            if (v.isNullOrBlank()) sp.edit().remove(K_DDAY_DATE).commit()
            else sp.edit().putString(K_DDAY_DATE, v.trim()).commit()
        }

    fun setDday(title: String, date: String?) {
        val e = sp.edit()
        if (date.isNullOrBlank()) {
            e.remove(K_DDAY_TITLE).remove(K_DDAY_DATE)
        } else {
            e.putString(K_DDAY_TITLE, title.trim()).putString(K_DDAY_DATE, date.trim())
        }
        e.commit()
    }

    var widgetOpacity: Int
        get() = sp.getInt(K_WIDGET_OPACITY, 90).coerceIn(0, 100)
        set(v) { sp.edit().putInt(K_WIDGET_OPACITY, v.coerceIn(0, 100)).commit() }

    var sync: Boolean
        get() = sp.getBoolean(K_SYNC, true)
        set(v) { sp.edit().putBoolean(K_SYNC, v).commit() }

    var useRoot: Boolean
        get() = sp.getBoolean(K_ROOT, false)
        set(v) { sp.edit().putBoolean(K_ROOT, v).commit() }

    var autoAdb: Boolean
        get() = sp.getBoolean(K_AUTO_ADB, true)
        set(v) { sp.edit().putBoolean(K_AUTO_ADB, v).commit(); DeviceEvents.crewChanged() }

    var adbEverConnected: Boolean
        get() = sp.getBoolean(K_ADB_EVER, false)
        set(v) { sp.edit().putBoolean(K_ADB_EVER, v).commit(); DeviceEvents.crewChanged() }

    /**
     * "Wi-Fi 없이도 동작" (TCP 5555). M5 보안 수정: 기본값 **끔**.
     * 켜면 adbd 가 5555 에서 대기해 같은 Wi-Fi 의 다른 기기도 ADB 접속을 시도할 수 있다 (설정 화면에서 경고 후에만 켬).
     */
    var adbNoWifi: Boolean
        get() = sp.getBoolean(K_ADB_NO_WIFI, DEFAULT_ADB_NO_WIFI)
        set(v) { sp.edit().putBoolean(K_ADB_NO_WIFI, v).commit(); DeviceEvents.crewChanged() }

    var pendingApply: Boolean
        get() = sp.getBoolean(K_PENDING_APPLY, false)
        set(v) { sp.edit().putBoolean(K_PENDING_APPLY, v).commit(); DeviceEvents.crewChanged() }

    var usbDebugByApp: Boolean
        get() = sp.getBoolean(K_USB_BY_APP, false)
        set(v) { sp.edit().putBoolean(K_USB_BY_APP, v).commit() }

    val statusState: Int get() = sp.getInt(K_STATUS_STATE, STATE_NONE)
    val statusText: String get() = sp.getString(K_STATUS_TEXT, "") ?: ""

    fun setStatus(state: Int, text: String) {
        sp.edit().putInt(K_STATUS_STATE, state).putString(K_STATUS_TEXT, text).commit()
        DeviceEvents.crewChanged()
    }

    /**
     * 네이티브 진단 버퍼 (M5). 원본 로그는 Dart(DiagnosticLogRepository) 이고, 여기에는 앱이 꺼져 있을 때
     * (부팅·Wi-Fi 복귀·위젯·crew 적용) 쌓인 줄만 Dart 가 [drainLog] 로 가져갈 때까지 둔다.
     * 페어링 코드처럼 6자리 숫자는 저장 전에 가린다. 외부로 보내지 않는다 (Sentry 제거).
     */
    val log: String get() = sp.getString(K_LOG, "") ?: ""

    fun appendLog(lines: List<String>) {
        if (lines.isEmpty()) return
        synchronized(LOG_LOCK) {
            val ts = SimpleDateFormat("MM-dd HH:mm:ss", Locale.US).format(Date())
            val prev = log.lines().filter { it.isNotBlank() }
            val merged = (prev + "─── $ts ───" + lines.map { redactLine(it) })
                .takeLast(MAX_LOG_LINES)
            sp.edit().putString(K_LOG, merged.joinToString("\n")).commit()
        }
        DeviceEvents.crewChanged()
    }

    /** 버퍼를 줄 단위로 꺼내고 비운다 (Dart drainNativeLog) */
    fun drainLog(): List<String> = synchronized(LOG_LOCK) {
        val lines = log.lines().filter { it.isNotBlank() }
        if (lines.isNotEmpty()) sp.edit().remove(K_LOG).commit()
        lines
    }

    fun clearLog() {
        synchronized(LOG_LOCK) { sp.edit().remove(K_LOG).commit() }
    }

    companion object {
        const val STATE_NONE = 0
        const val STATE_OK = 1
        const val STATE_FAIL = 2
        const val STATE_PENDING = 3
        const val STATE_WAITING = 4

        /** "Wi-Fi 없이도 동작"(TCP 5555) 기본값. M5 보안 수정으로 false */
        const val DEFAULT_ADB_NO_WIFI = false

        private val LOG_LOCK = Any()
        private val SIX_DIGITS = Regex("""(?<!\d)\d{6}(?!\d)""")

        /** 6자리 숫자(페어링 코드)를 가린다 */
        fun redactLine(line: String): String = SIX_DIGITS.replace(line, "******")

        private const val K_OFFSET_HOURS = "offset"
        private const val K_OFFSET_MIN = "offset_min"
        private const val K_DDAY_TITLE = "dday_title"
        private const val K_DDAY_DATE = "dday_date"
        private const val K_WIDGET_OPACITY = "widget_opacity"
        private const val K_SYNC = "sync"
        private const val K_ROOT = "use_root"
        private const val K_AUTO_ADB = "auto_adb"
        private const val K_ADB_EVER = "adb_ever_connected"
        private const val K_ADB_NO_WIFI = "adb_no_wifi"
        private const val K_PENDING_APPLY = "pending_apply"
        private const val K_USB_BY_APP = "usb_debug_by_app"
        private const val K_STATUS_STATE = "status_state"
        private const val K_STATUS_TEXT = "status_text"
        private const val K_LOG = "log"
        private const val MAX_LOG_LINES = 400
    }
}

/** 남은 시간 예산 (위젯 브로드캐스트는 goAsync 로 약 10초 제한) */
class Deadline(budgetMs: Long) {
    private val end = System.currentTimeMillis() + budgetMs
    fun remaining(): Long = (end - System.currentTimeMillis()).coerceAtLeast(0)
    val expired get() = remaining() <= 0
    fun cap(ms: Long) = minOf(ms, remaining()).coerceAtLeast(1)
}
