package com.sinseunghyeon.doros

import android.app.Application

/** 위젯 갱신 훅만 연결한다. 오류 보고는 Dart CrashReporter(Crashlytics, M5)가 맡는다. */
class DorosApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        DorosPlatformHooks.onWidgetUpdate = { ctx -> WidgetUpdater.updateAll(ctx) }
    }
}
