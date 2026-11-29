package com.sinseunghyeon.doros

import android.app.Application

class DorosApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        DorosPlatformHooks.onWidgetUpdate = { ctx -> WidgetUpdater.updateAll(ctx) }
        DorosPlatformHooks.onDiagnosticLog = { lines -> ErrorReport.diagnostic(lines) }
        DorosPlatformHooks.onReportError = { where, err -> ErrorReport.failure(where, err) }
        DorosPlatformHooks.isSentryEnabled = { !BuildConfig.DEBUG && BuildConfig.SENTRY_DSN.isNotEmpty() }
    }
}
