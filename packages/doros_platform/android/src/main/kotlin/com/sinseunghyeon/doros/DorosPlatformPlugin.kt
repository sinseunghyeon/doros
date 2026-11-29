package com.sinseunghyeon.doros

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry
import java.util.concurrent.Executors

class DorosPlatformPlugin :
    FlutterPlugin,
    MethodChannel.MethodCallHandler,
    ActivityAware,
    PluginRegistry.RequestPermissionsResultListener {

    private var channel: MethodChannel? = null
    private var appContext: Context? = null
    private var activity: Activity? = null
    private var activityBinding: ActivityPluginBinding? = null
    private val io = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private var pendingPairResult: MethodChannel.Result? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        appContext = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, CHANNEL).also {
            it.setMethodCallHandler(this)
        }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel?.setMethodCallHandler(null)
        channel = null
        appContext = null
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activity = binding.activity
        activityBinding = binding
        binding.addRequestPermissionsResultListener(this)
    }

    override fun onDetachedFromActivityForConfigChanges() {
        activityBinding?.removeRequestPermissionsResultListener(this)
        activityBinding = null
        activity = null
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        onAttachedToActivity(binding)
    }

    override fun onDetachedFromActivity() {
        activityBinding?.removeRequestPermissionsResultListener(this)
        activityBinding = null
        activity = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val ctx = appContext
        if (ctx == null) {
            result.error("detached", "Plugin not attached", null)
            return
        }
        val p = Prefs(ctx)
        when (call.method) {
            "getState" -> background(result) { state(ctx) }
            "adjust" -> background(result) {
                val o = ShipTimeController.adjust(ctx, call.argument<Int>("deltaMinutes") ?: 0, 15000)
                state(ctx) + mapOf("lastOk" to o.ok, "lastMessage" to o.message)
            }
            "setOffset" -> background(result) {
                val o = ShipTimeController.setOffset(ctx, call.argument<Int>("offsetMinutes") ?: 0, 15000)
                state(ctx) + mapOf("lastOk" to o.ok, "lastMessage" to o.message)
            }
            "reapply" -> background(result) {
                val o = ShipTimeController.reapply(ctx)
                state(ctx) + mapOf("lastOk" to o.ok, "lastMessage" to o.message)
            }
            "adoptSystemOffset" -> background(result) {
                p.offsetMinutes = Zones.systemOffsetMinutes()
                p.setStatus(Prefs.STATE_NONE, "")
                DorosPlatformHooks.updateWidgets(ctx)
                state(ctx)
            }
            "setSync" -> background(result) {
                p.sync = call.argument<Boolean>("value") ?: true
                p.setStatus(Prefs.STATE_NONE, "")
                DorosPlatformHooks.updateWidgets(ctx)
                state(ctx)
            }
            "setDday" -> background(result) {
                val date = call.argument<String>("date")
                if (date != null && date.isNotBlank() && Dday.daysLeft(date, 0) == null) {
                    throw IllegalArgumentException("날짜 형식 오류: $date")
                }
                p.setDday(call.argument<String>("title") ?: "", date)
                DorosPlatformHooks.updateWidgets(ctx)
                state(ctx)
            }
            "setWidgetOpacity" -> background(result) {
                p.widgetOpacity = call.argument<Int>("value") ?: 90
                DorosPlatformHooks.updateWidgets(ctx)
                state(ctx)
            }
            "setUseRoot" -> background(result) {
                val v = call.argument<Boolean>("value") ?: false
                FlavorBridge.setUseRoot(ctx, v)
                state(ctx)
            }
            "adbConnect" -> background(result) {
                val extra = FlavorBridge.adbConnect(ctx)
                state(ctx) + extra
            }
            "adbDisconnect" -> background(result) {
                FlavorBridge.adbDisconnect()
                state(ctx)
            }
            "adbDiscoverPairingPort" -> background(result) {
                mapOf("port" to FlavorBridge.adbDiscoverPairingPort(ctx))
            }
            "adbPair" -> background(result) {
                val port = call.argument<Int>("port") ?: 0
                val code = call.argument<String>("code") ?: ""
                val extra = FlavorBridge.adbPair(ctx, port, code)
                state(ctx) + extra
            }
            "openDateSettings" -> {
                ctx.startActivity(Intent(Settings.ACTION_DATE_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                result.success(true)
            }
            "openDeveloperSettings" -> {
                try {
                    ctx.startActivity(
                        Intent(Settings.ACTION_APPLICATION_DEVELOPMENT_SETTINGS)
                            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                    )
                    result.success(true)
                } catch (_: Throwable) {
                    result.success(false)
                }
            }
            "startNotificationPairing" -> {
                val act = activity
                if (act == null) {
                    result.success(mapOf("started" to false, "reason" to "no_activity"))
                    return
                }
                FlavorBridge.startNotificationPairing(
                    activity = act,
                    reqCode = REQ_NOTIF,
                    onPending = { pendingPairResult?.success(mapOf("started" to false, "reason" to "superseded")); pendingPairResult = result },
                    onDone = { map -> result.success(map) },
                )
            }
            "openWirelessDebugging" -> {
                FlavorBridge.openWirelessDebugging(activity ?: ctx)
                result.success(true)
            }
            "setAdbNoWifi" -> background(result) {
                val v = call.argument<Boolean>("value") ?: true
                FlavorBridge.setAdbNoWifi(ctx, v)
                state(ctx)
            }
            "setAutoAdb" -> background(result) {
                p.autoAdb = call.argument<Boolean>("value") ?: true
                state(ctx)
            }
            "getLog" -> result.success(p.log)
            "clearLog" -> {
                p.clearLog()
                result.success(true)
            }
            "reportError" -> {
                val message = call.argument<String>("message") ?: "flutter"
                val stack = call.argument<String>("stack")
                val text = if (stack.isNullOrBlank()) message else "$message\n$stack"
                DorosPlatformHooks.reportFailure(text)
                result.success(true)
            }
            else -> result.notImplemented()
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray): Boolean {
        if (requestCode != REQ_NOTIF) return false
        val r = pendingPairResult ?: return false
        pendingPairResult = null
        val act = activity
        if (act == null) {
            r.success(mapOf("started" to false, "reason" to "no_activity"))
            return true
        }
        r.success(FlavorBridge.onNotificationPermissionResult(act, grantResults))
        return true
    }

    private fun background(result: MethodChannel.Result, block: () -> Any?) {
        io.execute {
            try {
                val v = block()
                main.post { result.success(v) }
            } catch (t: Throwable) {
                main.post { result.error("native", t.message ?: t.javaClass.simpleName, null) }
            }
        }
    }

    private fun state(ctx: Context): Map<String, Any?> {
        val p = Prefs(ctx)
        val sysZone = SysTz.current()
        val autoTz = try {
            Settings.Global.getInt(ctx.contentResolver, Settings.Global.AUTO_TIME_ZONE, -1)
        } catch (_: Throwable) {
            -1
        }
        val o = p.offsetMinutes
        val ddayDate = p.ddayDate
        val base = mapOf<String, Any?>(
            "flavor" to FlavorBridge.flavorName,
            "deviceTzControl" to FlavorBridge.isCrew,
            "offsetMinutes" to o,
            "label" to Zones.label(o),
            "zoneId" to Zones.zoneId(o),
            "systemSupported" to (Zones.zoneId(o) != null),
            "ddayTitle" to p.ddayTitle,
            "ddayDate" to ddayDate,
            "ddayDays" to ddayDate?.let { Dday.daysLeft(it, o) },
            "ddayLabel" to ddayDate?.let { Dday.daysLeft(it, o) }?.let { Dday.label(it) },
            "widgetOpacity" to p.widgetOpacity,
            "sync" to p.sync,
            "useRoot" to p.useRoot,
            "statusState" to p.statusState,
            "statusText" to p.statusText,
            "systemZone" to sysZone,
            "systemOffsetMinutes" to ((Zones.offsetMsOf(sysZone) ?: 0) / 60000),
            "autoTimeZone" to autoTz,
            "adbNoWifi" to p.adbNoWifi,
            "pendingApply" to p.pendingApply,
            "autoAdb" to p.autoAdb,
            "adbEverConnected" to p.adbEverConnected,
            "sentryEnabled" to DorosPlatformHooks.sentryEnabled(),
            "sdk" to Build.VERSION.SDK_INT,
            "release" to Build.VERSION.RELEASE,
            "device" to "${Build.MANUFACTURER} ${Build.MODEL}",
        )
        return base + FlavorBridge.stateExtras(ctx)
    }

    companion object {
        private const val CHANNEL = "shiptime/native"
        private const val REQ_NOTIF = 4213
    }
}
