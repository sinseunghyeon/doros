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
    this.noWifiMode = kDefaultNoWifiMode,
    this.secureSettingsGranted = false,
    this.everConnected = false,
    this.wirelessDebuggingEnabled = false,
    this.deviceOwner = false,
    this.lastApplyOk,
    this.lastApplyMessage,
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

  /// Wi-Fi 없이도 동작 (실험, TCP 5555). 기본값 끔 ([kDefaultNoWifiMode], M5 보안 수정)
  final bool noWifiMode;

  /// 보안 설정 쓰기 권한 (첫 연결 때 스스로 부여)
  final bool secureSettingsGranted;
  final bool everConnected;
  final bool wirelessDebuggingEnabled;
  final bool deviceOwner;

  /// 마지막 적용 결과 (true 성공, false 실패, null 없음). 대기 zone 이 백그라운드에서 적용되면 바뀐다
  final bool? lastApplyOk;
  final String? lastApplyMessage;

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
        lastApplyOk: lastApplyOk,
        lastApplyMessage: lastApplyMessage,
      );
}

/// "Wi-Fi 없이도 동작"(TCP 5555) 기본값. M5 보안 수정으로 끔 (crew Kotlin `DEFAULT_ADB_NO_WIFI`, CrewPrefs.kt 와 같다).
/// 켜면 adbd 가 5555 에서 대기해 같은 Wi-Fi 의 다른 기기도 ADB 접속을 시도할 수 있어,
/// 설정 화면은 켜기 전에 경고 다이얼로그를 보여 준다.
const bool kDefaultNoWifiMode = false;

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

  /// 기기 시간대 변경 이벤트 (Android: TIMEZONE_CHANGED·TIME_SET·LOCALE_CHANGED, M5).
  /// 앱 복귀 때는 화면이 [currentDeviceTz] 로 한 번 더 확인한다. 이벤트가 없는 플랫폼은 빈 스트림.
  Stream<DeviceTz> get deviceTzChanges;

  Future<void> openDateSettings();

  /// 네이티브(부팅·Wi-Fi·위젯·crew 적용)에서 쌓인 진단 줄을 꺼낸다 (네이티브 버퍼는 비운다).
  /// 원본 로그는 Dart `DiagnosticLogRepository` 다.
  Future<List<String>> drainNativeLog();

  /// crew 만 non-null
  DeviceTzControl? get control;
}

/// crew 전용 기기 시간대 제어 (무선 디버깅)
abstract class DeviceTzControl {
  /// 연결·끊김·페어링·적용 대기·적용 결과·옵션이 바뀔 때만 흘러나오는 상태 (M5: 네이티브 이벤트, 폴링 없음)
  Stream<ControlStatus> get status;

  /// 지금 상태를 한 번 읽는다 (첫 화면·앱 복귀 때)
  Future<ControlStatus> currentStatus();

  Future<ApplyResult> apply(String zoneId,
      {Duration budget = const Duration(seconds: 15)});

  Future<ControlStatus> connect();

  /// [revokeSecureSettings] 면 끊기 전에 첫 연결 때 스스로 부여한 WRITE_SECURE_SETTINGS 를 회수한다
  /// (`pm revoke <pkg> android.permission.WRITE_SECURE_SETTINGS`). 자동 복구도 멈춘다.
  Future<void> disconnect({bool revokeSecureSettings = false});

  Future<PairingStart> startNotificationPairing();

  Future<int?> discoverPairingPort();

  Future<ControlStatus> pairManual({required int port, required String code});

  Future<void> setOptions({bool? autoReconnect, bool? noWifiMode});

  Future<void> openWirelessDebugging();

  Future<void> openDeveloperSettings();
}
