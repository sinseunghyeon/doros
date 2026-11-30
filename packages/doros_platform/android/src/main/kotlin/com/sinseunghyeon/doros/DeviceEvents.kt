package com.sinseunghyeon.doros

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel

/**
 * Pigeon DeviceEventsApi (EventChannel) 의 네이티브 쪽 (M5, 5초 폴링 대체).
 *
 * - deviceTzEvents: ACTION_TIMEZONE_CHANGED · TIME_SET · LOCALE_CHANGED 를 받을 때만 지금 기기 시간대를 보낸다.
 *   리시버는 Dart 가 듣는 동안에만 등록한다.
 * - controlStatusEvents: crew 연결·끊김·페어링·적용 대기·적용 결과·옵션이 바뀌면 [crewChanged] 가 불린다.
 *   여러 변화가 한꺼번에 오면 짧게 모아서(디바운스) 한 번만 보낸다. store 는 [crewStatus] 가 null 이라 아무것도 보내지 않는다.
 *
 * 앱이 꺼져 있을 때(위젯·부팅·Wi-Fi 백그라운드)는 듣는 쪽이 없어 아무 일도 하지 않는다.
 */
object DeviceEvents {
    private val main = Handler(Looper.getMainLooper())

    @Volatile private var appCtx: Context? = null
    @Volatile private var tzSink: PigeonEventSink<DeviceTzDto>? = null
    @Volatile private var crewSink: PigeonEventSink<ControlStatusDto>? = null
    private var tzReceiver: BroadcastReceiver? = null

    /** crew 만 설정한다 (FlavorBridge.registerCrewApi). store 는 null → 상태 이벤트 없음 */
    @Volatile var crewStatus: ((Context) -> ControlStatusDto)? = null

    private const val TZ_CHANNEL = "dev.flutter.pigeon.doros.DeviceEventsApi.deviceTzEvents"
    private const val CREW_CHANNEL = "dev.flutter.pigeon.doros.DeviceEventsApi.controlStatusEvents"
    private const val DEBOUNCE_MS = 120L

    private val emitCrew = Runnable {
        val ctx = appCtx ?: return@Runnable
        val sink = crewSink ?: return@Runnable
        val provider = crewStatus ?: return@Runnable
        try {
            sink.success(provider(ctx))
        } catch (t: Throwable) {
            android.util.Log.w("ShipTime", "crew 상태 이벤트 실패", t)
        }
    }

    fun register(messenger: BinaryMessenger, ctx: Context) {
        appCtx = ctx.applicationContext
        DeviceTzEventsStreamHandler.register(messenger, object : DeviceTzEventsStreamHandler() {
            override fun onListen(p0: Any?, sink: PigeonEventSink<DeviceTzDto>) {
                tzSink = sink
                startTzReceiver()
            }

            override fun onCancel(p0: Any?) {
                tzSink = null
                stopTzReceiver()
            }
        })
        ControlStatusEventsStreamHandler.register(messenger, object : ControlStatusEventsStreamHandler() {
            override fun onListen(p0: Any?, sink: PigeonEventSink<ControlStatusDto>) {
                crewSink = sink
                crewChanged() // 듣기 시작하면 지금 상태 1회
            }

            override fun onCancel(p0: Any?) {
                crewSink = null
            }
        })
    }

    fun unregister(messenger: BinaryMessenger) {
        EventChannel(messenger, TZ_CHANNEL).setStreamHandler(null)
        EventChannel(messenger, CREW_CHANNEL).setStreamHandler(null)
        tzSink = null
        crewSink = null
        stopTzReceiver()
    }

    /** crew 상태가 바뀌었을 수 있음 (어느 스레드에서 불러도 된다). 듣는 쪽이 없으면 무시 */
    fun crewChanged() {
        if (crewSink == null || crewStatus == null) return
        main.removeCallbacks(emitCrew)
        main.postDelayed(emitCrew, DEBOUNCE_MS)
    }

    private fun startTzReceiver() {
        main.post {
            val ctx = appCtx ?: return@post
            if (tzReceiver != null) return@post
            val r = object : BroadcastReceiver() {
                override fun onReceive(c: Context, intent: Intent) {
                    val sink = tzSink ?: return
                    try {
                        sink.success(HostDeviceApiImpl.deviceTz(c))
                    } catch (t: Throwable) {
                        android.util.Log.w("ShipTime", "시간대 이벤트 실패", t)
                    }
                }
            }
            val filter = IntentFilter().apply {
                addAction(Intent.ACTION_TIMEZONE_CHANGED)
                addAction(Intent.ACTION_TIME_CHANGED)
                addAction(Intent.ACTION_LOCALE_CHANGED)
            }
            // 시스템 브로드캐스트만 받는다 (다른 앱이 보낼 수 없는 보호된 액션)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                ctx.registerReceiver(r, filter, Context.RECEIVER_NOT_EXPORTED)
            } else {
                ctx.registerReceiver(r, filter)
            }
            tzReceiver = r
        }
    }

    private fun stopTzReceiver() {
        main.post {
            val r = tzReceiver ?: return@post
            tzReceiver = null
            try {
                appCtx?.unregisterReceiver(r)
            } catch (_: Throwable) {
            }
        }
    }
}
