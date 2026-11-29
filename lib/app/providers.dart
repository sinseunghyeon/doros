import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../platform/device_platform.dart';
import '../platform/ship_bridge.dart';
import 'ship_state.dart';

export 'ship_state.dart';

/// 빌드에 맞는 기기 플랫폼. `main.dart` 에서 Crew/Guide 로, 테스트에서 Fake 로 override 한다.
final devicePlatformProvider = Provider<DevicePlatform>(
  (ref) => throw UnimplementedError(
      'devicePlatformProvider 는 main.dart(ProviderScope) 에서 override 해야 합니다'),
);

final capabilitiesProvider = Provider<PlatformCapabilities>(
  (ref) => ref.watch(devicePlatformProvider).capabilities,
);

/// M3 이행용 선박 시간 브리지 (M4 에서 Repository 로 대체)
final shipBridgeProvider = Provider<ShipBridge>((ref) => PigeonShipBridge());

/// 앱 전역 선박 시간 상태 (스냅샷·연결 상태·로그·busy)
final shipStateProvider = NotifierProvider<ShipControllerNotifier, ShipUiState>(
    ShipControllerNotifier.new);

/// 스낵바 알림 — 셸이 listen 한다
final toastProvider =
    NotifierProvider<ToastNotifier, ToastMsg?>(ToastNotifier.new);
