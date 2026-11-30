import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/diagnostic_log_repository.dart';
import '../data/settings_repository.dart';
import '../features/watch/application/ship_time_service.dart';
import '../platform/device_platform.dart';
import '../platform/device_platform_factory.dart';
import '../platform/ship_bridge.dart';
import '../platform/widget_bridge.dart';

/// 위젯 버튼 URI: `doros://widget/adjust?delta=60` (±60, ±30)
const String kWidgetUriScheme = 'doros';
const String kWidgetUriHost = 'widget';

/// 위젯 콜백의 기기 시간대 적용 예산 (브로드캐스트·작업 시간 안에 끝나도록)
const Duration kWidgetApplyBudget = Duration(milliseconds: 8000);

/// 위젯 URI 의 delta(분). 우리 URI 가 아니거나 값이 이상하면 null.
int? parseWidgetAdjustDelta(Uri? uri) {
  if (uri == null) return null;
  if (uri.scheme != kWidgetUriScheme || uri.host != kWidgetUriHost) {
    return null;
  }
  if (uri.path != '/adjust') return null;
  final d = int.tryParse(uri.queryParameters['delta'] ?? '');
  if (d == null || d == 0 || d.abs() > 26 * 60) return null;
  return d;
}

/// 위젯 ± 버튼 처리 (Riverpod 없이 domain/data/platform 을 직접 조립).
/// 테스트는 가짜 구현을 넣어 이 함수를 부른다.
Future<ShipActionResult?> handleWidgetUri(
  Uri? uri, {
  required SettingsRepository settings,
  required WidgetBridge widgets,
  required DevicePlatform platform,
  ShipBridge? bridge,
  DiagnosticLogRepository? log,
  int Function()? nowMs,
}) async {
  final delta = parseWidgetAdjustDelta(uri);
  if (delta == null) return null;
  // 앱(다른 isolate)이 바꾼 값을 먼저 읽는다
  await settings.reload();
  final service = ShipTimeService(
    settings: settings,
    widgets: widgets,
    platform: platform,
    bridge: bridge,
    log: log,
    nowMs: nowMs,
    applyBudget: kWidgetApplyBudget,
  );
  return service.adjust(delta);
}

Future<void> _tail = Future.value();

/// `HomeWidget.registerInteractivityCallback` 으로 등록하는 백그라운드 진입점.
/// Android ± 버튼 → HomeWidgetBackgroundIntent → (별도 isolate) 여기.
/// 빠른 연타로 콜백이 겹치면 오프셋을 덮어쓰지 않도록 하나씩 처리한다.
@pragma('vm:entry-point')
Future<void> dorosWidgetBackgroundCallback(Uri? uri) {
  if (parseWidgetAdjustDelta(uri) == null) return Future.value();
  final run = _tail.then((_) => _handleInBackground(uri));
  _tail = run.then<void>((_) {}, onError: (Object e, StackTrace st) {
    debugPrint('위젯 콜백 실패: $e');
  });
  return _tail;
}

Future<void> _handleInBackground(Uri? uri) async {
  final bridge = PigeonShipBridge();
  final settings =
      await SharedPreferencesSettingsRepository.open(legacy: bridge.readLegacy);
  final platform = await createDevicePlatform();
  // 앱이 복귀할 때 reload 로 이 줄들을 읽는다 (같은 prefs 키)
  DiagnosticLogRepository? log;
  try {
    log = await SharedPreferencesDiagnosticLogRepository.open();
  } catch (_) {}
  await handleWidgetUri(
    uri,
    settings: settings,
    widgets: const HomeWidgetBridge(),
    platform: platform,
    bridge: bridge,
    log: log,
  );
}
