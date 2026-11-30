package com.sinseunghyeon.doros

import android.content.Context

/**
 * 앱 모듈(DorosApplication)이 등록하는 훅. 플러그인이 앱 위젯 코드에 직접 기대지 않게 한다.
 *
 * M5: Sentry 를 없앴다. 네이티브 오류는 외부로 보내지 않고 logcat 과 네이티브 진단 버퍼에만 남긴다
 * (Dart 가 drainNativeLog 로 가져가 DiagnosticLogRepository 에 붙인다). 크래시 보고는 Dart CrashReporter
 * (firebase_crashlytics)가 맡고, 네이티브 치명 크래시는 Crashlytics SDK 가 설정됐을 때 스스로 잡는다.
 */
object DorosPlatformHooks {
    @Volatile var onWidgetUpdate: ((Context) -> Unit)? = null

    fun updateWidgets(ctx: Context) {
        onWidgetUpdate?.invoke(ctx)
    }

    /** 네이티브에서 잡은 예외. 개발자에게 보내지 않는다 (진단 로그에만) */
    fun reportFailure(where: String, error: Throwable? = null) {
        android.util.Log.w("ShipTime", where, error)
    }
}
