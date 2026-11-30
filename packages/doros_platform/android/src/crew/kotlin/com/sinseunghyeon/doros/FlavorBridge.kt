package com.sinseunghyeon.doros

import android.Manifest
import android.app.Activity
import android.app.admin.DevicePolicyManager
import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger

/**
 * crew flavor 네이티브: 자기 기기 ADB(무선 디버깅·페어링·TCP 5555), 루트(su), Device Owner 로
 * 시스템 시간대를 바꾼다. 공용 코드(플러그인·위젯)는 이 객체의 훅만 부르고, 나머지는 crew 내부에서만 쓴다.
 */
object FlavorBridge {
    const val isCrew: Boolean = true
    const val flavorName: String = "crew"

    private class Strategy(val name: String, val run: () -> String)

    /** crew 만 CrewControlApi 를 등록한다 */
    fun registerCrewApi(messenger: BinaryMessenger, ctx: Context, host: PlatformHost) {
        CrewControlApi.setUp(messenger, CrewControlApiImpl(ctx.applicationContext, host))
        // crew 상태 이벤트 (M5): 연결·대기·결과가 바뀔 때 DeviceEvents 가 이 함수로 상태를 만든다
        DeviceEvents.crewStatus = { c -> CrewControlApiImpl.statusDto(c, null) }
    }

    fun unregisterCrewApi(messenger: BinaryMessenger) {
        CrewControlApi.setUp(messenger, null)
        DeviceEvents.crewStatus = null
    }

    fun rootVerified(): Boolean? = RootPriv.verified

    fun onAppStart(ctx: Context) {
        AdbPriv.init(ctx)
        if (WirelessAdb.autoAllowed(ctx)) {
            WirelessAdb.watchWifi(ctx)
            AdbKeepAliveJob.schedule(ctx)
        }
    }

    fun onWidgetUpdate(ctx: Context) {
        if (WirelessAdb.autoAllowed(ctx)) {
            WirelessAdb.watchWifi(ctx)
            AdbKeepAliveJob.schedule(ctx)
        }
    }

    fun onWaitingApply(ctx: Context) {
        if (WirelessAdb.autoAllowed(ctx)) {
            WirelessAdb.watchWifi(ctx)
        }
    }

    fun onSettingsMirrored(ctx: Context, offsetMin: Int, sync: Boolean) =
        ShipTimeController.onSettingsMirrored(ctx, offsetMin, sync)

    fun sysProp(key: String): String? = Hidden.sysProp(key)

    fun setUseRoot(ctx: Context, value: Boolean) {
        Prefs(ctx).useRoot = value
        if (value) RootPriv.check()
    }

    fun adbConnect(ctx: Context): Map<String, Any?> {
        AdbPriv.init(ctx)
        val ok = AdbPriv.connect(10_000)
        if (ok) Prefs(ctx).appendLog(WirelessAdb.onAdbReady(ctx))
        return mapOf("adbConnectOk" to ok, "adbError" to AdbPriv.lastError)
    }

    fun adbDisconnect(ctx: Context, revokeSecureSettings: Boolean) {
        AdbPriv.init(ctx)
        val notes = AdbPriv.disconnect(revokeSecureSettings)
        if (notes.isNotEmpty()) Prefs(ctx).appendLog(listOf("연결 해제") + notes)
    }

    fun adbDiscoverPairingPort(ctx: Context): Int? {
        AdbPriv.init(ctx)
        return AdbPriv.discoverPairingPort(20_000)
    }

    fun adbPair(ctx: Context, port: Int, code: String): Map<String, Any?> {
        AdbPriv.init(ctx)
        val ok = AdbPriv.pair(port, code)
        if (ok) Prefs(ctx).appendLog(WirelessAdb.onAdbReady(ctx))
        return mapOf("adbPairOk" to ok, "adbError" to AdbPriv.lastError)
    }

    fun startNotificationPairing(
        activity: Activity,
        reqCode: Int,
        onPending: () -> Unit,
        onDone: (Map<String, Any?>) -> Unit,
    ) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            activity.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            onPending()
            activity.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), reqCode)
            return
        }
        onDone(launchPairing(activity))
    }

    fun onNotificationPermissionResult(activity: Activity, grantResults: IntArray): Map<String, Any?> {
        return if (grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED) {
            launchPairing(activity)
        } else {
            mapOf("started" to false, "reason" to "notification_denied")
        }
    }

    private fun launchPairing(activity: Activity): Map<String, Any?> {
        return try {
            PairingService.start(activity)
            WirelessAdb.openSettings(activity)
            mapOf("started" to true)
        } catch (t: Throwable) {
            mapOf("started" to false, "reason" to (t.message ?: t.javaClass.simpleName))
        }
    }

    fun openWirelessDebugging(ctx: Context) {
        WirelessAdb.openSettings(ctx)
    }

    fun setAdbNoWifi(ctx: Context, value: Boolean) {
        val p = Prefs(ctx)
        p.adbNoWifi = value
        AdbPriv.init(ctx)
        val note = if (value) {
            if (AdbPriv.connected) AdbPriv.ensureTcpMode(10_000) else null
        } else {
            AdbPriv.disableTcpMode(10_000)
        }
        note?.let { p.appendLog(listOf("Wi-Fi 없이도 동작 ${if (value) "켬" else "끔"}: $it")) }
    }

    fun stateExtras(ctx: Context): Map<String, Any?> {
        AdbPriv.init(ctx)
        val dpm = ctx.getSystemService(Context.DEVICE_POLICY_SERVICE) as DevicePolicyManager
        return mapOf(
            "rootVerified" to RootPriv.verified,
            "adbSupported" to AdbPriv.supported(),
            "adbConnected" to AdbPriv.connected,
            "adbNeedsPairing" to AdbPriv.needsPairing,
            "adbError" to AdbPriv.lastError,
            "adbVia" to AdbPriv.via.takeIf { AdbPriv.connected },
            "adbViaLoopback" to AdbPriv.viaLoopback,
            "wifiConnected" to WirelessAdb.wifiConnected(ctx),
            "deviceOwner" to dpm.isDeviceOwnerApp(ctx.packageName),
            "secureSettings" to WirelessAdb.hasSecureSettings(ctx),
            "adbWifiEnabled" to WirelessAdb.isEnabled(ctx),
        )
    }

    fun applySystemZone(ctx: Context, offset: Int, target: String, budgetMs: Long): ShipTimeController.Outcome {
        val p = Prefs(ctx)
        val log = mutableListOf<String>()
        val dl = Deadline(budgetMs)
        val targetMs = offset * 60_000

        fun finish(ok: Boolean, msg: String, waiting: Boolean = false): ShipTimeController.Outcome {
            log += (if (ok) "✓ " else if (waiting) "… " else "✗ ") + msg
            p.appendLog(log)
            return ShipTimeController.Outcome(ok, msg, waiting)
        }

        Hidden.init()
        log += "적용 ${Zones.label(offset)} → $target | Android ${Build.VERSION.RELEASE} (SDK ${Build.VERSION.SDK_INT}) ${Build.MANUFACTURER} ${Build.MODEL}"
        val before = SysTz.current()
        log += "현재 시스템 시간대: $before"
        if (Zones.offsetMsOf(before) == targetMs) {
            return finish(true, "이미 ${Zones.label(offset)} ($before)")
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            val dpm = ctx.getSystemService(Context.DEVICE_POLICY_SERVICE) as DevicePolicyManager
            if (dpm.isDeviceOwnerApp(ctx.packageName)) {
                val admin = ComponentName(ctx, ShipAdminReceiver::class.java)
                log += "▶ DeviceOwner.setTimeZone"
                try {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) dpm.setAutoTimeZoneEnabled(admin, false)
                    log += "  결과: ${dpm.setTimeZone(admin, target)}"
                    if (verify(target, targetMs, dl, log)) return finish(true, "${Zones.label(offset)} 적용 (DeviceOwner)")
                } catch (t: Throwable) {
                    log += "  예외: ${t.javaClass.simpleName}: ${t.message}"
                }
            }
        }

        AdbPriv.init(ctx)
        val priv: Priv? = pickPriv(ctx, p, dl, log)
        if (priv == null) {
            val why = when {
                AdbPriv.needsPairing -> "페어링 필요"
                !WirelessAdb.wifiConnected(ctx) -> "Wi-Fi 없음"
                else -> "무선 디버깅 미연결"
            }
            return finish(false, "${Zones.label(offset)} 적용 대기 – $why (연결되면 자동 적용)", waiting = true)
        }
        log += "권한 주체: ${priv.name}"

        disableAutoTimeZone(ctx, priv, dl, log)

        val code = Hidden.txCode("android.app.IAlarmManager", "setTimeZone")
        log += "IAlarmManager.setTimeZone 트랜잭션 코드: ${code ?: "조회 실패"}"

        val strategies = buildList<Strategy> {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                add(Strategy("cmd time_zone_detector suggest_manual_time_zone") {
                    priv.exec("cmd time_zone_detector suggest_manual_time_zone --zone_id $target", dl.cap(3000)).summary()
                })
            }
            if (code != null) {
                add(Strategy("service call alarm $code") {
                    priv.exec("service call alarm $code s16 $target", dl.cap(3000)).summary()
                })
            }
            if (priv === RootPriv) {
                add(Strategy("setprop + TIMEZONE_CHANGED") {
                    priv.exec(
                        "setprop persist.sys.timezone $target; " +
                            "am broadcast -a android.intent.action.TIMEZONE_CHANGED --es time-zone $target",
                        dl.cap(4000),
                    ).summary()
                })
            }
        }

        for (s in strategies) {
            if (dl.expired) {
                log += "시간 초과로 중단"
                break
            }
            log += "▶ ${s.name}"
            try {
                log += "  ${s.run()}"
            } catch (t: Throwable) {
                val c = (t as? java.lang.reflect.InvocationTargetException)?.targetException ?: t
                log += "  예외: ${c.javaClass.simpleName}: ${c.message}"
                continue
            }
            if (verify(target, targetMs, dl, log)) {
                return finish(true, "${Zones.label(offset)} 적용 (${s.name.substringBefore(' ')})")
            }
        }
        return finish(false, "시스템 시간대 변경 실패 – 로그 확인")
    }

    private fun pickPriv(ctx: Context, p: Prefs, dl: Deadline, log: MutableList<String>): Priv? {
        if (AdbPriv.supported()) {
            if (AdbPriv.ensureConnected(dl.cap(5000))) {
                log += "ADB 연결됨 (${AdbPriv.via ?: "?"})"
                if (p.adbNoWifi && !AdbPriv.tcpModeReady && WirelessAdb.autoAllowed(ctx)) {
                    WirelessAdb.watchWifi(ctx)
                }
                return AdbPriv
            }
            log += "ADB 미연결: ${AdbPriv.lastError ?: "무선 디버깅 확인"}" +
                if (AdbPriv.needsPairing) " (페어링 필요)" else ""
        } else {
            log += "ADB 무선 디버깅: Android 11 미만에서는 미지원"
        }
        if (p.useRoot) {
            if (RootPriv.check(dl.cap(4000))) return RootPriv
            log += "루트(su) 사용 불가"
        }
        return null
    }

    private fun disableAutoTimeZone(ctx: Context, priv: Priv, dl: Deadline, log: MutableList<String>) {
        val cr = ctx.contentResolver
        val cur = try {
            Settings.Global.getInt(cr, Settings.Global.AUTO_TIME_ZONE, 1)
        } catch (_: Throwable) {
            1
        }
        if (cur == 0) {
            log += "자동 시간대: 이미 꺼짐"
            return
        }
        try {
            Settings.Global.putInt(cr, Settings.Global.AUTO_TIME_ZONE, 0)
            log += "자동 시간대 끔 (앱 권한)"
        } catch (_: Throwable) {
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val r = priv.exec("cmd time_zone_detector set_auto_detection_enabled false", dl.cap(3000))
            log += "time_zone_detector auto=false: ${r.summary()}"
        }
        val r2 = priv.exec("settings put global auto_time_zone 0", dl.cap(3000))
        log += "settings auto_time_zone=0: ${r2.summary()}"
    }

    private fun verify(target: String, targetMs: Int, dl: Deadline, log: MutableList<String>): Boolean {
        var now = ""
        repeat(8) {
            now = SysTz.current()
            if (now == target || Zones.offsetMsOf(now) == targetMs) {
                log += "  확인됨: $now"
                return true
            }
            if (dl.remaining() < 200) return@repeat
            Thread.sleep(150)
        }
        log += "  미반영 (현재: $now)"
        return false
    }
}
