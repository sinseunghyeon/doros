package com.sinseunghyeon.doros

import android.content.Context
import android.content.Intent
import android.provider.Settings

/**
 * crew 전용 기기 시간대 제어 (Pigeon CrewControlApi).
 * 실제 연결·페어링·적용은 기존 FlavorBridge(crew) 로직을 그대로 쓴다.
 * 블로킹 호출은 모두 PlatformHost 백그라운드 실행기에서 돈다.
 */
class CrewControlApiImpl(
    private val ctx: Context,
    private val host: PlatformHost,
) : CrewControlApi {

    /** 알림 권한 요청 중인 페어링 콜백 (권한 결과가 오면 완료) */
    private var pendingPairing: ((Result<PairingStartDto>) -> Unit)? = null

    init {
        host.setPermissionResultHandler { requestCode, grantResults ->
            if (requestCode != REQ_NOTIF) return@setPermissionResultHandler false
            val cb = pendingPairing ?: return@setPermissionResultHandler false
            pendingPairing = null
            val act = host.activity
            val map = if (act == null) {
                mapOf("started" to false, "reason" to "no_activity")
            } else {
                FlavorBridge.onNotificationPermissionResult(act, grantResults)
            }
            cb(Result.success(pairingDto(map)))
            true
        }
    }

    override fun status(callback: (Result<ControlStatusDto>) -> Unit) =
        host.async(callback) { statusDto(ctx, null) }

    override fun apply(zoneId: String, budgetMs: Long, callback: (Result<ApplyResultDto>) -> Unit) =
        host.async(callback) {
            val offsetMs = Zones.offsetMsOf(zoneId)
            if (offsetMs == null) {
                ApplyResultDto(ok = false, waiting = false, message = "알 수 없는 시간대: $zoneId", logLines = emptyList())
            } else {
                val offset = offsetMs / 60_000
                val p = Prefs(ctx)
                // 오프셋 원본은 Dart(M4). 적용 대기 중 네이티브 재연결이 같은 zone 을 적용하도록 비춰 둔다
                p.offsetMinutes = offset
                p.setStatus(Prefs.STATE_PENDING, "적용 중…")
                val out = FlavorBridge.applySystemZone(ctx, offset, zoneId, budgetMs)
                p.pendingApply = out.waiting
                p.setStatus(
                    when {
                        out.ok -> Prefs.STATE_OK
                        out.waiting -> Prefs.STATE_WAITING
                        else -> Prefs.STATE_FAIL
                    },
                    out.message,
                )
                if (out.waiting) FlavorBridge.onWaitingApply(ctx)
                ApplyResultDto(ok = out.ok, waiting = out.waiting, message = out.message, logLines = emptyList())
            }
        }

    override fun connect(callback: (Result<ControlStatusDto>) -> Unit) =
        host.async(callback) {
            val extra = FlavorBridge.adbConnect(ctx)
            statusDto(ctx, extra["adbError"] as String?)
        }

    override fun disconnect(revokeSecureSettings: Boolean, callback: (Result<Unit>) -> Unit) =
        host.async(callback) {
            // revokeSecureSettings 면 끊기 전에 pm revoke … WRITE_SECURE_SETTINGS (M5 보안 수정)
            FlavorBridge.adbDisconnect(ctx, revokeSecureSettings)
        }

    override fun startNotificationPairing(callback: (Result<PairingStartDto>) -> Unit) {
        val act = host.activity
        if (act == null) {
            callback(Result.success(PairingStartDto(started = false, reason = "no_activity")))
            return
        }
        FlavorBridge.startNotificationPairing(
            activity = act,
            reqCode = REQ_NOTIF,
            onPending = {
                pendingPairing?.invoke(Result.success(PairingStartDto(started = false, reason = "superseded")))
                pendingPairing = callback
            },
            onDone = { map -> callback(Result.success(pairingDto(map))) },
        )
    }

    override fun discoverPairingPort(callback: (Result<Long?>) -> Unit) =
        host.async(callback) {
            FlavorBridge.adbDiscoverPairingPort(ctx)?.takeIf { it > 0 }?.toLong()
        }

    override fun pairManual(port: Long, code: String, callback: (Result<ControlStatusDto>) -> Unit) =
        host.async(callback) {
            val extra = FlavorBridge.adbPair(ctx, port.toInt(), code)
            statusDto(ctx, extra["adbError"] as String?)
        }

    override fun setOptions(autoReconnect: Boolean?, noWifiMode: Boolean?, callback: (Result<Unit>) -> Unit) =
        host.async(callback) {
            if (autoReconnect != null) Prefs(ctx).autoAdb = autoReconnect
            if (noWifiMode != null) FlavorBridge.setAdbNoWifi(ctx, noWifiMode)
        }

    override fun openWirelessDebugging() {
        FlavorBridge.openWirelessDebugging(host.activity ?: ctx)
    }

    override fun openDeveloperSettings() {
        val intent = Intent(Settings.ACTION_APPLICATION_DEVELOPMENT_SETTINGS)
        val act = host.activity
        if (act != null) act.startActivity(intent)
        else ctx.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    }

    companion object {
        private const val REQ_NOTIF = 4213

        private fun pairingDto(map: Map<String, Any?>) = PairingStartDto(
            started = map["started"] == true,
            reason = map["reason"]?.toString(),
        )

        /** 현재 연결 상태. [error] 가 있으면 그것을, 없으면 마지막 오류를 message 로 */
        fun statusDto(ctx: Context, error: String?): ControlStatusDto {
            val p = Prefs(ctx)
            val x = FlavorBridge.stateExtras(ctx)
            val connected = x["adbConnected"] == true
            val needsPairing = x["adbNeedsPairing"] == true
            val message = error ?: (x["adbError"] as String?)
            val pending = p.pendingApply
            val phase = when {
                connected -> ControlPhaseDto.READY
                needsPairing -> ControlPhaseDto.NEEDS_PAIRING
                pending -> ControlPhaseDto.WAITING
                !message.isNullOrBlank() -> ControlPhaseDto.FAILED
                else -> ControlPhaseDto.IDLE
            }
            return ControlStatusDto(
                phase = phase,
                supported = x["adbSupported"] == true,
                via = x["adbVia"] as String?,
                viaLoopback = x["adbViaLoopback"] == true,
                message = message,
                wifiConnected = x["wifiConnected"] == true,
                pendingZoneId = if (pending) Zones.zoneId(p.offsetMinutes) else null,
                autoReconnect = p.autoAdb,
                noWifiMode = p.adbNoWifi,
                secureSettingsGranted = x["secureSettings"] == true,
                everConnected = p.adbEverConnected,
                wirelessDebuggingEnabled = x["adbWifiEnabled"] == true,
                deviceOwner = x["deviceOwner"] == true,
                lastApplyOk = when (p.statusState) {
                    Prefs.STATE_OK -> true
                    Prefs.STATE_FAIL -> false
                    else -> null
                },
                lastApplyMessage = p.statusText.takeIf { it.isNotBlank() },
            )
        }
    }
}
