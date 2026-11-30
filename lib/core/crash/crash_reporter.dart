import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';

import '../logging/redact.dart';

/// 크래시 보고 백엔드. 실제는 Firebase Crashlytics, 테스트는 가짜.
abstract class CrashBackend {
  /// 설정(google-services.json / GoogleService-Info.plist)이 없으면 예외를 던진다
  Future<void> initialize();

  Future<void> setCollectionEnabled(bool enabled);

  /// [error] 의 문구와 [reason] 은 이미 가려진 값이다
  Future<void> record(Object error, StackTrace? stack,
      {required bool fatal, String? reason});
}

/// Firebase Crashlytics 백엔드.
/// - 브레드크럼·커스텀 키·사용자 ID·log() 를 쓰지 않는다 (시간대·위치·상태를 붙이지 않음)
class FirebaseCrashBackend implements CrashBackend {
  const FirebaseCrashBackend();

  @override
  Future<void> initialize() async {
    if (Firebase.apps.isEmpty) await Firebase.initializeApp();
  }

  @override
  Future<void> setCollectionEnabled(bool enabled) =>
      FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(enabled);

  @override
  Future<void> record(Object error, StackTrace? stack,
          {required bool fatal, String? reason}) =>
      FirebaseCrashlytics.instance.recordError(
        error,
        stack,
        reason: reason,
        fatal: fatal,
        printDetails: false,
      );
}

/// 가려진 문구만 남긴 예외 (원래 예외의 타입 이름은 유지해 묶음이 깨지지 않게 한다)
@immutable
class RedactedError implements Exception {
  const RedactedError(this.type, this.message);

  final String type;
  final String message;

  @override
  String toString() => message.isEmpty ? type : '$type: $message';
}

/// 앱 크래시 보고 (M5: Sentry 대체, `firebase_crashlytics`).
///
/// 원칙 (dev-plan 5장 ErrorReport 항목):
/// - **치명 크래시와 심각한 오류만** 보낸다. 진단·정보 로그는 보내지 않는다 (진단 로그는 이 기기에만).
/// - 보내기 전에 6자리 페어링 코드·토큰을 가린다 ([redactSensitive]).
/// - 시간대·위치·상태를 브레드크럼/커스텀 키로 붙이지 않는다.
/// - [setEnabled] 로 끌 수 있다 (나중에 Remote Config 플래그를 여기에 연결).
/// - Firebase 설정이 아직 없으면(google-services.json 없음) [initialize] 가 조용히 실패하고 이후 호출은 모두 무시한다.
/// - debug 빌드에서는 보내지 않는다.
class CrashReporter {
  CrashReporter({
    CrashBackend backend = const FirebaseCrashBackend(),
    bool enabled = true,
    bool? debugBuild,
  })  : _backend = backend,
        _enabled = enabled,
        _debug = debugBuild ?? kDebugMode;

  final CrashBackend _backend;
  final bool _debug;
  bool _enabled;
  bool _ready = false;
  Future<void>? _init;

  /// Firebase 가 설정돼 있어 보낼 수 있는 상태
  bool get configured => _ready;

  /// 지금 실제로 보내는지 (설정됨 + 켜짐 + release)
  bool get active => _ready && _enabled && !_debug;

  bool get enabled => _enabled;

  /// 앱 시작 때 한 번. 예외를 밖으로 던지지 않는다.
  Future<void> initialize() => _init ??= _doInit();

  Future<void> _doInit() async {
    try {
      await _backend.initialize().timeout(const Duration(seconds: 5));
      _ready = true;
      await _backend.setCollectionEnabled(_enabled && !_debug);
    } catch (e) {
      _ready = false;
      debugPrint('CrashReporter: Firebase 설정 없음 — 크래시 보고 끔 ($e)');
    }
  }

  /// 원격 플래그(Remote Config 예정)·설정에서 끄고 켠다
  Future<void> setEnabled(bool enabled) async {
    _enabled = enabled;
    if (!_ready) return;
    try {
      await _backend.setCollectionEnabled(enabled && !_debug);
    } catch (_) {}
  }

  /// Flutter 프레임워크 오류 (화면 그리기 등). silent 오류는 보내지 않는다.
  Future<void> recordFlutterError(FlutterErrorDetails details,
      {bool fatal = false}) {
    if (details.silent) return Future.value();
    return _record(details.exception, details.stack,
        fatal: fatal, reason: details.context?.toDescription());
  }

  /// 처리되지 않은 예외 (zone·PlatformDispatcher) → 치명
  Future<void> recordFatal(Object error, StackTrace? stack) =>
      _record(error, stack, fatal: true);

  /// 앱이 계속 돌지만 기능이 망가진 심각한 오류 (예: 설정 저장소 열기 실패)
  Future<void> recordCritical(Object error, StackTrace? stack,
          {String? reason}) =>
      _record(error, stack, fatal: false, reason: reason);

  Future<void> _record(Object error, StackTrace? stack,
      {required bool fatal, String? reason}) async {
    if (!active) return;
    try {
      await _backend.record(
        redactError(error),
        stack,
        fatal: fatal,
        reason: reason == null ? null : redactSensitive(reason),
      );
    } catch (_) {
      // 보고 실패가 또 다른 오류를 만들지 않게 삼킨다
    }
  }

  /// 예외 문구를 가린 사본
  static RedactedError redactError(Object error) {
    final type = error.runtimeType.toString();
    var text = error.toString();
    if (text.startsWith('$type: ')) text = text.substring(type.length + 2);
    if (text == type || text == "Instance of '$type'") text = '';
    final msg = redactSensitive(text);
    return RedactedError(type, msg.length > 1000 ? msg.substring(0, 1000) : msg);
  }
}
