// 도로스 플랫폼 계약 (Pigeon). 생성물은 직접 수정하지 마세요.
//
// 다시 생성: dart run pigeon --input pigeons/doros_platform.dart
//
// - HostDeviceApi: 모든 빌드 (Android crew·store, iOS)
// - CrewControlApi: Android crew 빌드만 등록 (store·iOS는 등록하지 않음)
// - ShipBridgeApi: M3 이행용. 설정·위젯 상태가 Dart로 옮겨지는 M4에서 제거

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

// ───────────────────────── ShipBridgeApi (M3 이행용) ─────────────────────────

class ShipSnapshotDto {
  ShipSnapshotDto({
    required this.offsetMinutes,
    required this.label,
    this.zoneId,
    required this.systemSupported,
    required this.ddayTitle,
    this.ddayDate,
    this.ddayDays,
    this.ddayLabel,
    required this.widgetOpacity,
    required this.sync,
    required this.useRoot,
    this.rootVerified,
    required this.statusState,
    required this.statusText,
    required this.systemZone,
    required this.systemOffsetMinutes,
    required this.autoTimeZone,
    required this.pendingApply,
    required this.sentryEnabled,
    required this.sdk,
    required this.release,
    required this.device,
    this.lastOk,
    this.lastMessage,
  });

  /// 선박 시간 UTC 오프셋 (분, 30분 단위)
  int offsetMinutes;
  String label;

  /// 시스템에 적용할 시간대. 없으면 null (표시 전용)
  String? zoneId;
  bool systemSupported;

  String ddayTitle;

  /// "yyyy-MM-dd". 없으면 null
  String? ddayDate;
  int? ddayDays;
  String? ddayLabel;

  /// 위젯 배경 불투명도 0~100 %
  int widgetOpacity;
  bool sync;
  bool useRoot;
  bool? rootVerified;

  /// 0 none, 1 ok, 2 fail, 3 pending, 4 waiting
  int statusState;
  String statusText;

  String systemZone;
  int systemOffsetMinutes;

  /// 1 자동, 0 수동, -1 모름
  int autoTimeZone;

  /// 시스템에 아직 적용하지 못한 변경이 있음
  bool pendingApply;

  bool sentryEnabled;
  int sdk;
  String release;
  String device;

  /// 직전 동작(adjust/setOffset/reapply) 결과. 그 외에는 null
  bool? lastOk;
  String? lastMessage;
}

@HostApi()
abstract class ShipBridgeApi {
  @async
  ShipSnapshotDto getSnapshot();

  @async
  ShipSnapshotDto adjustOffset(int deltaMinutes);

  @async
  ShipSnapshotDto setOffset(int offsetMinutes);

  @async
  ShipSnapshotDto reapply();

  @async
  ShipSnapshotDto adoptSystemOffset();

  @async
  ShipSnapshotDto setSync(bool enabled);

  /// [date] 가 null 이면 디데이 삭제
  @async
  ShipSnapshotDto setDday(String title, String? date);

  @async
  ShipSnapshotDto setWidgetOpacity(int percent);

  @async
  ShipSnapshotDto setUseRoot(bool enabled);

  String getLog();

  void clearLog();

  void reportError(String message, String? stack);
}
