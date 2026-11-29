import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_widget/home_widget.dart';

import 'app.dart';
import 'app/providers.dart';
import 'background/widget_callback.dart';
import 'data/settings_repository.dart';
import 'platform/device_platform_factory.dart';
import 'platform/ship_bridge.dart';
import 'platform/widget_bridge.dart';

final ShipBridge _errorBridge = PigeonShipBridge();

void main() {
  // 크래시 원인을 정확히 잡기 위한 상세 로깅.
  // 기기에서: adb logcat -s flutter 로 "SHIPTIME-ERR" 를 찾으세요.
  // release + Sentry DSN 이 있으면 같은 내용을 네이티브가 Sentry 로 보낸다.
  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    debugPrint('════════ SHIPTIME-ERR ════════');
    debugPrint('예외: ${details.exceptionAsString()}');
    if (details.library != null) debugPrint('라이브러리: ${details.library}');
    if (details.context != null) debugPrint('상황: ${details.context}');
    final info = details.informationCollector?.call();
    if (info != null) {
      for (final node in info) {
        debugPrint('  · $node');
      }
    }
    debugPrint('── 스택 ──');
    debugPrintStack(stackTrace: details.stack, maxFrames: 40);
    debugPrint('══════════════════════════════');
    _report(details.exceptionAsString(), details.stack);
  };

  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    // crew → CrewDevicePlatform, store·iOS → GuideDevicePlatform
    final platform = await createDevicePlatform();
    // 설정 원본(M4): 처음이면 기존 네이티브 ship_time prefs 를 한 번 옮긴다
    SettingsRepository settings;
    try {
      settings = await SharedPreferencesSettingsRepository.open(
          legacy: _errorBridge.readLegacy);
    } catch (e, st) {
      // prefs 를 못 열어도 앱은 뜬다 (이번 실행만 메모리, 다음 실행에 다시 시도)
      debugPrint('설정 저장소 열기 실패 — 메모리로 시작: $e');
      _report('settings open: $e', st);
      settings = InMemorySettingsRepository();
    }
    final widgets = createWidgetBridge();
    await _registerWidgetCallback();
    runApp(ProviderScope(
      overrides: [
        devicePlatformProvider.overrideWithValue(platform),
        settingsRepositoryProvider.overrideWithValue(settings),
        widgetBridgeProvider.overrideWithValue(widgets),
        shipBridgeProvider.overrideWithValue(_errorBridge),
      ],
      child: const ShipTimeApp(),
    ));
  }, (e, st) {
    debugPrint('════════ SHIPTIME-ZONE-ERR ════════');
    debugPrint('$e');
    debugPrintStack(stackTrace: st, maxFrames: 40);
    _report('$e', st);
  });
}

/// 위젯 ± 버튼 → Dart 백그라운드 콜백 (Android). 이전(migration) 뒤에 등록해야
/// 네이티브 위젯이 콜백 경로로 넘어간다 (등록 전에는 기존 Kotlin 경로로 동작).
Future<void> _registerWidgetCallback() async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
  try {
    await HomeWidget.registerInteractivityCallback(
        dorosWidgetBackgroundCallback);
  } catch (e) {
    debugPrint('위젯 콜백 등록 실패: $e');
  }
}

void _report(String message, StackTrace? stack) {
  unawaited(_errorBridge.reportError(message, stack?.toString()).then<void>(
        (_) {},
        onError: (Object error, StackTrace trace) {},
      ));
}
