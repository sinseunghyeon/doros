package com.sinseunghyeon.doros

import android.os.Build
import org.lsposed.hiddenapibypass.HiddenApiBypass

/** 숨김 API 접근 도우미 (crew 전용) */
object Hidden {
    @Volatile private var inited = false

    fun init() {
        if (inited) return
        inited = true
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            try {
                HiddenApiBypass.addHiddenApiExemptions("L")
            } catch (_: Throwable) {
            }
        }
    }

    /** 예: txCode("android.app.IAlarmManager", "setTimeZone") → 버전별 트랜잭션 코드 */
    fun txCode(iface: String, method: String): Int? = try {
        init()
        val f = Class.forName("$iface\$Stub").getDeclaredField("TRANSACTION_$method")
        f.isAccessible = true
        f.getInt(null)
    } catch (_: Throwable) {
        null
    }

    fun sysProp(key: String): String? = try {
        init()
        val c = Class.forName("android.os.SystemProperties")
        c.getMethod("get", String::class.java).invoke(null, key) as String
    } catch (_: Throwable) {
        null
    }
}
