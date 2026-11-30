import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_widget/home_widget.dart';

import 'app.dart';
import 'app/providers.dart';
import 'background/widget_callback.dart';
import 'core/crash/crash_reporter.dart';
import 'data/diagnostic_log_repository.dart';
import 'data/settings_repository.dart';
import 'platform/device_platform_factory.dart';
import 'platform/ship_bridge.dart';
import 'platform/widget_bridge.dart';

final ShipBridge _bridge = PigeonShipBridge();

/// 크래시·치명 오류만 보낸다 (M5: Sentry 대체, Firebase Crashlytics).
/// google-services.json 이 아직 없으면 initialize 가 조용히 실패하고 아무것도 보내지 않는다.
final CrashReporter crashReporter = CrashReporter();

void main() {
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    await crashReporter.initialize();

    // 기기에서: adb logcat -s flutter 로 "SHIPTIME-ERR" 를 찾으세요.
    FlutterError.onError = (FlutterErrorDetails details) {
      FlutterError.presentError(details);
      debugPrint('════════ SHIPTIME-ERR ════════');
      debugPrint('예외: ${details.exceptionAsString()}');
      if (details.library != null) debugPrint('라이브러리: ${details.library}');
      if (details.context != null) debugPrint('상황: ${details.context}');
      debugPrint('── 스택 ──');
      debugPrintStack(stackTrace: details.stack, maxFrames: 40);
      debugPrint('══════════════════════════════');
      unawaited(crashReporter.recordFlutterError(details));
    };
    // 프레임워크 밖(플랫폼 채널 콜백 등)에서 처리되지 않은 비동기 예외 → 치명
    PlatformDispatcher.instance.onError = (Object e, StackTrace st) {
      debugPrint('════════ SHIPTIME-PLATFORM-ERR ════════\n$e');
      unawaited(crashReporter.recordFatal(e, st));
      return true;
    };

    // crew → CrewDevicePlatform, store·iOS → GuideDevicePlatform
    final platform = await createDevicePlatform();
    // 설정 원본(M4): 처음이면 기존 네이티브 ship_time prefs 를 한 번 옮긴다
    SettingsRepository settings;
    try {
      settings = await SharedPreferencesSettingsRepository.open(
          legacy: _bridge.readLegacy);
    } catch (e, st) {
      // prefs 를 못 열어도 앱은 뜬다 (이번 실행만 메모리, 다음 실행에 다시 시도)
      debugPrint('설정 저장소 열기 실패 — 메모리로 시작: $e');
      unawaited(crashReporter.recordCritical(e, st, reason: 'settings open'));
      settings = InMemorySettingsRepository();
    }
    // 진단 로그 원본(M5): 이 기기에만 저장. 네이티브 버퍼는 화면이 복귀·이벤트 때 가져온다
    DiagnosticLogRepository log;
    try {
      log = await SharedPreferencesDiagnosticLogRepository.open();
    } catch (e) {
      debugPrint('진단 로그 저장소 열기 실패 — 메모리로 시작: $e');
      log = InMemoryDiagnosticLogRepository();
    }
    final widgets = createWidgetBridge();
    await _registerWidgetCallback();
    runApp(ProviderScope(
      overrides: [
        devicePlatformProvider.overrideWithValue(platform),
        settingsRepositoryProvider.overrideWithValue(settings),
        diagnosticLogRepositoryProvider.overrideWithValue(log),
        widgetBridgeProvider.overrideWithValue(widgets),
        shipBridgeProvider.overrideWithValue(_bridge),
      ],
      child: const ShipTimeApp(),
    ));
  }, (e, st) {
    debugPrint('════════ SHIPTIME-ZONE-ERR ════════');
    debugPrint('$e');
    debugPrintStack(stackTrace: st, maxFrames: 40);
    unawaited(crashReporter.recordFatal(e, st));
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
