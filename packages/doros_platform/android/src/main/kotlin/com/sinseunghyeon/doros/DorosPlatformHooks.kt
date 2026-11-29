package com.sinseunghyeon.doros

import android.content.Context

/**
 * App-level hooks registered by DorosApplication so the platform plugin
 * does not depend directly on app widgets or Sentry BuildConfig.
 */
object DorosPlatformHooks {
    @Volatile var onWidgetUpdate: ((Context) -> Unit)? = null
    @Volatile var onDiagnosticLog: ((List<String>) -> Unit)? = null
    @Volatile var onReportError: ((String, Throwable?) -> Unit)? = null
    @Volatile var isSentryEnabled: (() -> Boolean)? = null

    fun updateWidgets(ctx: Context) {
        onWidgetUpdate?.invoke(ctx)
    }

    fun reportDiagnostic(lines: List<String>) {
        onDiagnosticLog?.invoke(lines)
    }

    fun reportFailure(where: String, error: Throwable? = null) {
        onReportError?.invoke(where, error)
    }

    fun sentryEnabled(): Boolean = isSentryEnabled?.invoke() ?: false
}
