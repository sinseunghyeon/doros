// 도로스 플랫폼 계약 (Pigeon). 생성물은 직접 수정하지 마세요.
//
// 다시 생성: dart run pigeon --input pigeons/doros_platform.dart
//
// - HostDeviceApi: 모든 빌드 (Android crew·store, iOS)
// - CrewControlApi: Android crew 빌드만 등록 (store·iOS는 등록하지 않음)
// - ShipBridgeApi: 이행용 잔여 브리지 (M4). 설정·오프셋·디데이·위젯 상태의 원본은 이제 Dart
//   (SettingsRepository + WidgetBridge). 남은 것은 기존 ship_time prefs 1회 읽기·미러,
//   기기 정보, 루트 옵션, 진단 로그뿐이며 M5(로그 Dart화)·M6(죽은 Kotlin 삭제)에서 없앤다.

import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(PigeonOptions(
  dartPackageName: 'doros',
  dartOut: 'lib/platform/pigeon/doros_platform.g.dart',
  dartOptions: DartOptions(),
  kotlinOut:
      'packages/doros_platform/android/src/main/kotlin/com/sinseunghyeon/doros/DorosPlatformPigeon.g.kt',
  kotlinOptions: KotlinOptions(package: 'com.sinseunghyeon.doros'),
  swiftOut: 'packages/doros_platform/ios/Classes/DorosPlatformPigeon.g.swift',
  swiftOptions: SwiftOptions(),
))

// ───────────────────────── HostDeviceApi ─────────────────────────

class CapabilitiesDto {
  CapabilitiesDto({
    required this.deviceTzControl,
    required this.platform,
    required this.flavor,
  });

  /// 기기 시간대를 직접 바꿀 수 있음 (Android crew만 true)
  bool deviceTzControl;

  /// "android" | "ios"
  String platform;

  /// "crew" | "store" | "ios"
  String flavor;
}

class DeviceTzDto {
  DeviceTzDto({
    required this.zoneId,
    required this.offsetMinutes,
    this.autoTimeZone,
  });

  String zoneId;
  int offsetMinutes;

  /// 1 자동, 0 수동, null 모름
  int? autoTimeZone;
}

@HostApi()
abstract class HostDeviceApi {
  CapabilitiesDto capabilities();

  DeviceTzDto currentDeviceTz();

  void openDateSettings();
}

// ───────────────────────── CrewControlApi ─────────────────────────

enum ControlPhaseDto { idle, connecting, needsPairing, ready, waiting, failed }

class ControlStatusDto {
  ControlStatusDto({
    required this.phase,
    required this.supported,
    this.via,
    required this.viaLoopback,
    this.message,
    required this.wifiConnected,
    this.pendingZoneId,
    required this.autoReconnect,
    required this.noWifiMode,
    required this.secureSettingsGranted,
    required this.everConnected,
    required this.wirelessDebuggingEnabled,
    required this.deviceOwner,
  });

  ControlPhaseDto phase;

  /// 이 기기에서 무선 디버깅 제어를 쓸 수 있음 (Android 11+)
  bool supported;

  /// 연결 경로 ("127.0.0.1:5555" 등). 미연결이면 null
  String? via;

  /// 루프백으로 연결됨 = Wi-Fi 없이도 동작 중
  bool viaLoopback;

  /// 마지막 오류 원문
  String? message;

  bool wifiConnected;

  /// 연결되면 적용할 시간대 (적용 대기 중일 때만)
  String? pendingZoneId;

  /// 재부팅/꺼짐 시 자동으로 다시 연결
  bool autoReconnect;

  /// Wi-Fi 없이도 동작 (TCP 5555)
  bool noWifiMode;

  /// 보안 설정 쓰기 권한을 가짐 (첫 연결 때 스스로 부여)
  bool secureSettingsGranted;

  bool everConnected;

  bool wirelessDebuggingEnabled;

  bool deviceOwner;
}

class ApplyResultDto {
  ApplyResultDto({
    required this.ok,
    required this.waiting,
    required this.message,
    required this.logLines,
  });

  bool ok;
  bool waiting;
  String message;
  List<String> logLines;
}

class PairingStartDto {
  PairingStartDto({required this.started, this.reason});

  bool started;

  /// notification_denied | no_activity | superseded | 예외 메시지
  String? reason;
}

@HostApi()
abstract class CrewControlApi {
  /// 현재 연결 상태 (M5에서 controlStatusChanged 이벤트로 대체)
  @async
  ControlStatusDto status();

  @async
  ApplyResultDto apply(String zoneId, int budgetMs);

  @async
  ControlStatusDto connect();

  @async
  void disconnect(bool revokeSecureSettings);

  @async
  PairingStartDto startNotificationPairing();

  @async
  int? discoverPairingPort();

  @async
  ControlStatusDto pairManual(int port, String code);

  /// noWifiMode 변경은 TCP 모드를 켜고 끄느라 수 초 걸릴 수 있어 비동기로 둔다
  @async
  void setOptions(bool? autoReconnect, bool? noWifiMode);

  void openWirelessDebugging();

  void openDeveloperSettings();

  List<String> drainNativeLog();
}

// ───────────────────────── ShipBridgeApi (M4 잔여 이행용) ─────────────────────────

/// 기존 네이티브 SharedPreferences(`ship_time`) 값. 첫 실행 이전(migration)과 미러에 쓴다.
class LegacyPrefsDto {
  LegacyPrefsDto({
    required this.offsetMinutes,
    required this.hasOffset,
    required this.ddayTitle,
    this.ddayDate,
    required this.widgetOpacity,
    required this.sync,
    required this.useRoot,
  });

  /// 선박 시간 UTC 오프셋 (분). 저장된 값이 없으면 기기 오프셋 (기존 Prefs 동작)
  int offsetMinutes;

  /// 저장된 오프셋이 실제로 있었음 (없으면 [offsetMinutes] 는 기기 오프셋)
  bool hasOffset;

  String ddayTitle;

  /// "yyyy-MM-dd". 없으면 null
  String? ddayDate;

  /// 위젯 배경 불투명도 0~100 %
  int widgetOpacity;
  bool sync;
  bool useRoot;
}

/// 로그·진단 화면에 보이는 기기 정보
class DeviceInfoDto {
  DeviceInfoDto({
    required this.sdk,
    required this.release,
    required this.device,
    required this.sentryEnabled,
    required this.useRoot,
    this.rootVerified,
  });

  int sdk;
  String release;
  String device;

  /// release 이고 Sentry DSN 이 있을 때만 true (M5 에서 Crashlytics 로 교체)
  bool sentryEnabled;
  bool useRoot;
  bool? rootVerified;
}

@HostApi()
abstract class ShipBridgeApi {
  /// 기존 `ship_time` prefs 를 한 번 읽는다 (Dart prefs 에 doros.migrated_v1 이 없을 때만)
  LegacyPrefsDto readLegacyPrefs();

  /// Dart 가 원본인 설정을 기존 `ship_time` prefs 에 비춰 둔다.
  /// crew 네이티브 재연결(적용 대기 zone)·디버그 훅·위젯 폴백이 같은 값을 보도록 하는 이행용.
  void mirrorLegacyPrefs(LegacyPrefsDto prefs);

  DeviceInfoDto getDeviceInfo();

  @async
  DeviceInfoDto setUseRoot(bool enabled);

  String getLog();

  void clearLog();

  /// Dart 쪽 진단 줄을 같은 로그에 붙인다 (M5 에서 Dart 로그로 이전)
  void appendLog(List<String> lines);

  void reportError(String message, String? stack);
}
