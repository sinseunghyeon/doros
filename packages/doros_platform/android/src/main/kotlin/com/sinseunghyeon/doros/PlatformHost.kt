package com.sinseunghyeon.doros

import android.app.Activity

/**
 * 플러그인이 Pigeon 구현체에 넘겨주는 실행 환경.
 * - 현재 Activity (권한 요청·설정 화면 열기)
 * - 백그라운드 실행기: 블로킹 작업(ADB, su, prefs commit)은 메인 스레드에서 돌리지 않는다
 * - 권한 요청 결과 전달 (crew 알림 페어링)
 */
interface PlatformHost {
    val activity: Activity?

    /** 단일 백그라운드 스레드에서 [block] 실행 */
    fun runInBackground(block: () -> Unit)

    /** 메인(플랫폼) 스레드에서 [block] 실행 */
    fun runOnMain(block: () -> Unit)

    /** requestCode 를 처리했으면 true 를 돌려주는 권한 결과 처리기. null 이면 해제 */
    fun setPermissionResultHandler(handler: ((requestCode: Int, grantResults: IntArray) -> Boolean)?)
}

/**
 * [block] 을 백그라운드에서 실행하고 결과를 메인 스레드에서 Pigeon [callback] 으로 돌려준다.
 * 예외는 FlutterError("native", 메시지) 로 바꿔 Dart 의 PlatformException 이 되게 한다.
 */
internal fun <T> PlatformHost.async(callback: (Result<T>) -> Unit, block: () -> T) {
    runInBackground {
        val r: Result<T> = try {
            Result.success(block())
        } catch (t: Throwable) {
            Result.failure(FlutterError("native", t.message ?: t.javaClass.simpleName, null))
        }
        runOnMain { callback(r) }
    }
}
