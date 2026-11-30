package com.sinseunghyeon.doros

import android.app.Activity
import android.content.Context
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.PluginRegistry
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/**
 * 도로스 로컬 플러그인. Pigeon API 를 등록한다.
 * - HostDeviceApi, ShipBridgeApi(M4 잔여 이행용: 이전·미러·기기 정보): 모든 flavor
 * - DeviceEventsApi(EventChannel, M5): 시간대 이벤트는 모든 flavor, crew 상태 이벤트는 crew 만 보낸다
 * - CrewControlApi: FlavorBridge.registerCrewApi 가 맡는다 (crew 만 등록, store 는 아무것도 안 함)
 */
class DorosPlatformPlugin :
    FlutterPlugin,
    ActivityAware,
    PluginRegistry.RequestPermissionsResultListener,
    PlatformHost {

    private var activityBinding: ActivityPluginBinding? = null
    private val io: ExecutorService = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private var permissionHandler: ((Int, IntArray) -> Boolean)? = null

    private var currentActivity: Activity? = null

    override val activity: Activity?
        get() = currentActivity

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        val ctx: Context = binding.applicationContext
        val m: BinaryMessenger = binding.binaryMessenger
        HostDeviceApi.setUp(m, HostDeviceApiImpl(ctx, this))
        ShipBridgeApi.setUp(m, ShipBridgeApiImpl(ctx, this))
        DeviceEvents.register(m, ctx)
        FlavorBridge.registerCrewApi(m, ctx, this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        val m = binding.binaryMessenger
        HostDeviceApi.setUp(m, null)
        ShipBridgeApi.setUp(m, null)
        DeviceEvents.unregister(m)
        FlavorBridge.unregisterCrewApi(m)
        permissionHandler = null
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        currentActivity = binding.activity
        activityBinding = binding
        binding.addRequestPermissionsResultListener(this)
    }

    override fun onDetachedFromActivityForConfigChanges() {
        detachActivity()
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        onAttachedToActivity(binding)
    }

    override fun onDetachedFromActivity() {
        detachActivity()
    }

    private fun detachActivity() {
        activityBinding?.removeRequestPermissionsResultListener(this)
        activityBinding = null
        currentActivity = null
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ): Boolean = permissionHandler?.invoke(requestCode, grantResults) ?: false

    // ── PlatformHost ──

    override fun runInBackground(block: () -> Unit) {
        io.execute(block)
    }

    override fun runOnMain(block: () -> Unit) {
        main.post(block)
    }

    override fun setPermissionResultHandler(handler: ((requestCode: Int, grantResults: IntArray) -> Boolean)?) {
        permissionHandler = handler
    }
}
