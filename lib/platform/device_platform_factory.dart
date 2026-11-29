import 'dart:async';

import 'package:flutter/foundation.dart';

import 'crew_device_platform.dart';
import 'device_platform.dart';
import 'guide_device_platform.dart';
import 'pigeon/doros_platform.g.dart';
import 'pigeon_mappers.dart';

/// 네이티브 capabilities 를 읽어 빌드에 맞는 [DevicePlatform] 을 만든다.
/// - Android crew → [CrewDevicePlatform]
/// - Android store, iOS → [GuideDevicePlatform]
/// 읽기에 실패하면 안전하게 Guide(제어 없음)로 간다.
Future<DevicePlatform> createDevicePlatform({HostDeviceApi? host}) async {
  final api = host ?? HostDeviceApi();
  PlatformCapabilities caps;
  try {
    caps = (await api.capabilities().timeout(const Duration(seconds: 3)))
        .toModel();
  } catch (e) {
    debugPrint('capabilities 조회 실패 — Guide 로 시작: $e');
    final ios = defaultTargetPlatform == TargetPlatform.iOS;
    caps = PlatformCapabilities(
      deviceTzControl: false,
      platform: ios ? 'ios' : 'android',
      flavor: ios ? 'ios' : 'unknown',
    );
  }
  return caps.deviceTzControl
      ? CrewDevicePlatform(caps, host: api)
      : GuideDevicePlatform(caps, host: api);
}
