package com.sinseunghyeon.doros

import android.app.admin.DeviceAdminReceiver

/** adb shell dpm set-device-owner com.sinseunghyeon.doros.crew/com.sinseunghyeon.doros.ShipAdminReceiver 로 등록 시 사용 (선택) */
class ShipAdminReceiver : DeviceAdminReceiver()
