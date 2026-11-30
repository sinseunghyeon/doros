package com.sinseunghyeon.doros

import android.content.Context
import io.flutter.plugin.common.BinaryMessenger

/**
 * store flavor: 기기 시간대 제어 없음 (표시 전용, Dart 는 GuideDevicePlatform).
 * 공용 코드가 부르는 훅만 빈 구현으로 둔다. ADB·숨김 API·보안 설정·루트·Device Owner 코드는 crew 소스셋에만 있다.
 */
object FlavorBridge {
    const val isCrew: Boolean = false
    const val flavorName: String = "store"

    /** store 는 CrewControlApi 를 등록하지 않는다 */
    @Suppress("UNUSED_PARAMETER")
    fun registerCrewApi(messenger: BinaryMessenger, ctx: Context, host: PlatformHost) {}

    @Suppress("UNUSED_PARAMETER")
    fun unregisterCrewApi(messenger: BinaryMessenger) {}

    fun rootVerified(): Boolean? = null

    @Suppress("UNUSED_PARAMETER")
    fun onAppStart(ctx: Context) {}

    @Suppress("UNUSED_PARAMETER")
    fun onWidgetUpdate(ctx: Context) {}

    @Suppress("UNUSED_PARAMETER")
    fun onSettingsMirrored(ctx: Context, offsetMin: Int, sync: Boolean) {}

    @Suppress("UNUSED_PARAMETER")
    fun sysProp(key: String): String? = null

    @Suppress("UNUSED_PARAMETER")
    fun setUseRoot(ctx: Context, value: Boolean) {}
}
