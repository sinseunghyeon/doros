package com.sinseunghyeon.doros

/*
 * crew 전용 네이티브 상태 (M6: 공용 Prefs 에서 옮김).
 * 같은 `ship_time` 파일·같은 키를 쓰므로 기존 사용자 값은 그대로다. store APK 에는 이 코드가 없다.
 * 바뀌면 DeviceEvents.crewChanged() 로 Dart 의 crew 상태 스트림에 알린다.
 */

/** 기기 시간대 적용 상태 (위젯·crew 상태 스트림의 lastApply*) */
object ApplyState {
    const val NONE = 0
    const val OK = 1
    const val FAIL = 2
    const val PENDING = 3
    const val WAITING = 4
}

/** "Wi-Fi 없이도 동작"(TCP 5555) 기본값. M5 보안 수정으로 끔 */
const val DEFAULT_ADB_NO_WIFI = false

private const val K_AUTO_ADB = "auto_adb"
private const val K_ADB_EVER = "adb_ever_connected"
private const val K_ADB_NO_WIFI = "adb_no_wifi"
private const val K_PENDING_APPLY = "pending_apply"
private const val K_USB_BY_APP = "usb_debug_by_app"
private const val K_STATUS_STATE = "status_state"
private const val K_STATUS_TEXT = "status_text"

var Prefs.autoAdb: Boolean
    get() = sp.getBoolean(K_AUTO_ADB, true)
    set(v) { sp.edit().putBoolean(K_AUTO_ADB, v).commit(); DeviceEvents.crewChanged() }

var Prefs.adbEverConnected: Boolean
    get() = sp.getBoolean(K_ADB_EVER, false)
    set(v) { sp.edit().putBoolean(K_ADB_EVER, v).commit(); DeviceEvents.crewChanged() }

/**
 * "Wi-Fi 없이도 동작" (TCP 5555). M5 보안 수정: 기본값 **끔**.
 * 켜면 adbd 가 5555 에서 대기해 같은 Wi-Fi 의 다른 기기도 ADB 접속을 시도할 수 있다 (설정 화면에서 경고 후에만 켬).
 */
var Prefs.adbNoWifi: Boolean
    get() = sp.getBoolean(K_ADB_NO_WIFI, DEFAULT_ADB_NO_WIFI)
    set(v) { sp.edit().putBoolean(K_ADB_NO_WIFI, v).commit(); DeviceEvents.crewChanged() }

/** 권한 경로가 없어 적용하지 못한 오프셋이 있음 → 연결되면 [ShipTimeController.reapply] */
var Prefs.pendingApply: Boolean
    get() = sp.getBoolean(K_PENDING_APPLY, false)
    set(v) { sp.edit().putBoolean(K_PENDING_APPLY, v).commit(); DeviceEvents.crewChanged() }

var Prefs.usbDebugByApp: Boolean
    get() = sp.getBoolean(K_USB_BY_APP, false)
    set(v) { sp.edit().putBoolean(K_USB_BY_APP, v).commit() }

val Prefs.statusState: Int get() = sp.getInt(K_STATUS_STATE, ApplyState.NONE)
val Prefs.statusText: String get() = sp.getString(K_STATUS_TEXT, "") ?: ""

fun Prefs.setStatus(state: Int, text: String) {
    sp.edit().putInt(K_STATUS_STATE, state).putString(K_STATUS_TEXT, text).commit()
    DeviceEvents.crewChanged()
}

/** 남은 시간 예산 (위젯 브로드캐스트는 goAsync 로 약 10초 제한) */
class Deadline(budgetMs: Long) {
    private val end = System.currentTimeMillis() + budgetMs
    fun remaining(): Long = (end - System.currentTimeMillis()).coerceAtLeast(0)
    val expired get() = remaining() <= 0
    fun cap(ms: Long) = minOf(ms, remaining()).coerceAtLeast(1)
}
