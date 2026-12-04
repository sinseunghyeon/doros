package com.rimzi.doros

import android.app.admin.DeviceAdminReceiver

/** adb shell dpm set-device-owner com.rimzi.doros.crew/com.rimzi.doros.ShipAdminReceiver 로 등록 시 사용 (선택) */
class ShipAdminReceiver : DeviceAdminReceiver()
