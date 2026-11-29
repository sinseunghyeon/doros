import '../core/time/zones.dart';

/// 빌드가 할 수 있는 일. Dart 는 [deviceTzControl] 만 보고 구현을 고른다.
final class PlatformCapabilities {
  const PlatformCapabilities({
    required this.deviceTzControl,
    required this.platform,
    required this.flavor,
  });

  /// 기기 시간대를 직접 바꿀 수 있음 (Android crew만 true)
  final bool deviceTzControl;

  /// android | ios
  final String platform;

  /// crew | store | ios
  final String flavor;

  @override
  bool operator ==(Object other) =>
      other is PlatformCapabilities &&
      other.deviceTzControl == deviceTzControl &&
      other.platform == platform &&
      other.flavor == flavor;

  @override
  int get hashCode => Object.hash(deviceTzControl, platform, flavor);
}

final class DeviceTz {
  const DeviceTz({
    required this.zoneId,
    required this.offsetMinutes,
    this.autoTimeZone,
  });

  final String zoneId;
  final OffsetMinutes offsetMinutes;

  /// 1 자동, 0 수동, null 모름
  final int? autoTimeZone;

  @override
  bool operator ==(Object other) =>
      other is DeviceTz &&
      other.zoneId == zoneId &&
      other.offsetMinutes == offsetMinutes &&
      other.autoTimeZone == autoTimeZone;

  @override
  int get hashCode => Object.hash(zoneId, offsetMinutes, autoTimeZone);
}

enum ControlPhase { idle, connecting, needsPairing, ready, waiting, failed }

/// crew 기기 시간대 제어(무선 디버깅) 연결 상태
final class ControlStatus {
  const ControlStatus({
    required this.phase,
    this.supported = true,
    this.via,
    this.viaLoopback = false,
    this.message,
    this.wifiConnected = false,
    this.pendingZoneId,
    this.autoReconnect = true,
    this.noWifiMode = true,
    this.secureSettingsGranted = false,
    this.everConnected = false,
    this.wirelessDebuggingEnabled = false,
    this.deviceOwner = false,
  });

  /// store·iOS 처럼 제어가 없는 빌드에서 화면이 쓰는 기본값
  static const unsupported = ControlStatus(
    phase: ControlPhase.idle,
    supported: false,
  );

  final ControlPhase phase;

  /// 이 기기에서 제어를 쓸 수 있음 (Android 11+)
  final bool supported;

  /// 연결 경로 ("127.0.0.1:5555" / "무선 디버깅 …"). 미연결이면 null
  final String? via;

  /// 루프백(127.0.0.1:5555)으로 연결됨 = Wi-Fi 없이도 동작 중
  final bool viaLoopback;

  /// 마지막 오류 원문
  final String? message;
  final bool wifiConnected;

  /// 연결되면 적용할 시간대 (적용 대기 중일 때만)
  final String? pendingZoneId;

  /// 재부팅/꺼짐 시 무선 디버깅 자동 켜기
  final bool autoReconnect;

  /// Wi-Fi 없이도 동작 (실험)
  final bool noWifiMode;

  /// 보안 설정 쓰기 권한 (첫 연결 때 스스로 부여)
  final bool secureSettingsGranted;
  final bool everConnected;
  final bool wirelessDebuggingEnabled;
  final bool deviceOwner;

  bool get connected => phase == ControlPhase.ready;
  bool get needsPairing => phase == ControlPhase.needsPairing;

  ControlStatus copyWith({
    ControlPhase? phase,
    bool? autoReconnect,
    bool? noWifiMode,
  }) =>
      ControlStatus(
        phase: phase ?? this.phase,
        supported: supported,
        via: via,
        viaLoopback: viaLoopback,
        message: message,
        wifiConnected: wifiConnected,
        pendingZoneId: pendingZoneId,
        autoReconnect: autoReconnect ?? this.autoReconnect,
        noWifiMode: noWifiMode ?? this.noWifiMode,
        secureSettingsGranted: secureSettingsGranted,
        everConnected: everConnected,
        wirelessDebuggingEnabled: wirelessDebuggingEnabled,
        deviceOwner: deviceOwner,
      );
}

final class ApplyResult {
  const ApplyResult({
    required this.ok,
    required this.waiting,
    required this.message,
    this.logLines = const [],
  });

  final bool ok;
  final bool waiting;
  final String message;
  final List<String> logLines;
}

/// 알림 페어링 시작 결과. reason: notification_denied | no_activity | superseded | …
typedef PairingStart = ({bool started, String? reason});

/// 모든 빌드가 가진 기기 접근. 구현: Crew(Android crew) / Guide(store·iOS) / Fake(테스트)
abstract class DevicePlatform {
  PlatformCapabilities get capabilities;

  Future<DeviceTz> currentDeviceTz();

  /// 기기 시간대 변경 이벤트. M3 에서는 비어 있고 앱 복귀 때 [currentDeviceTz] 를 다시 읽는다 (M5에서 이벤트 연결).
  Stream<DeviceTz> get deviceTzChanges;

  Future<void> openDateSettings();

  /// crew 만 non-null
  DeviceTzControl? get control;
}

/// crew 전용 기기 시간대 제어 (무선 디버깅)
abstract class DeviceTzControl {
  /// 연결·끊김·페어링 결과가 있을 때 흘러나오는 상태
  Stream<ControlStatus> get status;

  /// 지금 상태를 한 번 읽는다 (M5 이벤트 전까지 화면 갱신에 사용)
  Future<ControlStatus> currentStatus();

  Future<ApplyResult> apply(String zoneId,
      {Duration budget = const Duration(seconds: 15)});

  Future<ControlStatus> connect();

  Future<void> disconnect({bool revokeSecureSettings = false});

  Future<PairingStart> startNotificationPairing();

  Future<int?> discoverPairingPort();

  Future<ControlStatus> pairManual({required int port, required String code});

  Future<void> setOptions({bool? autoReconnect, bool? noWifiMode});

  Future<void> openWirelessDebugging();

  Future<void> openDeveloperSettings();

  Future<List<String>> drainNativeLog();
}
