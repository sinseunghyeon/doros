import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/diagnostic_log_repository.dart';
import '../data/settings_repository.dart';
import '../features/watch/application/ship_time_service.dart';
import '../platform/device_platform.dart';
import '../platform/ship_bridge.dart';
import '../platform/widget_bridge.dart';
import '../platform/wifi_status.dart';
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

/// 선박 시간 설정 (원본, M4). `main.dart` 에서 이전(migration)을 마친
/// SharedPreferences 구현으로, 테스트에서 InMemory 로 override 한다.
final settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => throw UnimplementedError(
      'settingsRepositoryProvider 는 main.dart(ProviderScope) 에서 override 해야 합니다'),
);

/// 홈 화면 위젯 스냅샷 쓰기. Android 는 main.dart 가 HomeWidgetBridge 로 override 한다.
final widgetBridgeProvider =
    Provider<WidgetBridge>((ref) => const NoopWidgetBridge());

/// 진단 로그 (M5: 원본은 Dart, 이 기기에만). `main.dart` 가 SharedPreferences 구현으로 override 한다.
final diagnosticLogRepositoryProvider = Provider<DiagnosticLogRepository>(
    (ref) => InMemoryDiagnosticLogRepository());

/// 화면용 Wi-Fi 상태 소스 (`connectivity_plus`). 테스트에서 Fake 로 override 한다.
final wifiStatusSourceProvider =
    Provider<WifiStatusSource>((ref) => ConnectivityWifiStatusSource());

/// 화면용 Wi-Fi 연결 여부 (M5: 폴링 대신 `connectivity_plus` 스트림).
/// crew 네이티브의 백그라운드 적용 판단은 `WirelessAdb.wifiConnected` 그대로.
final wifiConnectedProvider = StreamProvider.autoDispose<bool>(
    (ref) => ref.watch(wifiStatusSourceProvider).watch());

/// 기존 `ship_time` prefs 브리지 (1회 이전·미러·기기 정보·루트 옵션)
final shipBridgeProvider = Provider<ShipBridge>((ref) => PigeonShipBridge());

/// 현재 시각 (epoch ms). 테스트에서 고정한다
final nowMsProvider = Provider<int Function()>(
    (ref) => () => DateTime.now().millisecondsSinceEpoch);

/// 선박 시간 변경의 단일 진입점 (Riverpod 밖 클래스 — 위젯 콜백과 공유)
final shipTimeServiceProvider = Provider<ShipTimeService>(
  (ref) => ShipTimeService(
    settings: ref.watch(settingsRepositoryProvider),
    widgets: ref.watch(widgetBridgeProvider),
    platform: ref.watch(devicePlatformProvider),
    bridge: ref.watch(shipBridgeProvider),
    log: ref.watch(diagnosticLogRepositoryProvider),
    nowMs: ref.watch(nowMsProvider),
  ),
);

/// 앱 전역 선박 시간 상태 (스냅샷·연결 상태·로그·busy)
final shipStateProvider = NotifierProvider<ShipControllerNotifier, ShipUiState>(
    ShipControllerNotifier.new);

/// 스낵바 알림 — 셸이 listen 한다
final toastProvider =
    NotifierProvider<ToastNotifier, ToastMsg?>(ToastNotifier.new);
