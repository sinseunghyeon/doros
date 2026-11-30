import 'dart:async';

import '../core/time/zones.dart';
import '../data/settings_repository.dart';
import '../features/watch/domain/ship_settings.dart';
import 'device_platform.dart';
import 'ship_bridge.dart';

/// 테스트·미리보기용 [DevicePlatform]. 네이티브 없이 메모리에서만 동작한다.
class FakeDevicePlatform implements DevicePlatform {
  FakeDevicePlatform({
    this.capabilities = const PlatformCapabilities(
      deviceTzControl: false,
      platform: 'android',
      flavor: 'store',
    ),
    DeviceTz deviceTz = const DeviceTz(
      zoneId: 'Asia/Seoul',
      offsetMinutes: 540,
      autoTimeZone: 1,
    ),
    this.control,
  }) : _deviceTz = deviceTz;

  /// crew 처럼 제어가 있는 가짜 플랫폼
  factory FakeDevicePlatform.crew({
    DeviceTz deviceTz = const DeviceTz(
      zoneId: 'Asia/Seoul',
      offsetMinutes: 540,
      autoTimeZone: 1,
    ),
    FakeDeviceTzControl? control,
  }) {
    final c = control ?? FakeDeviceTzControl();
    late final FakeDevicePlatform p;
    p = FakeDevicePlatform(
      capabilities: const PlatformCapabilities(
        deviceTzControl: true,
        platform: 'android',
        flavor: 'crew',
      ),
      deviceTz: deviceTz,
      control: c,
    );
    // 연결된 가짜 제어가 적용에 성공하면 기기 시간대도 바뀐 것처럼 만든다
    c.onApplied ??= (zoneId) {
      final o = IanaTimeZone(zoneId).fixedOffset;
      if (o != null) {
        p.setDeviceTz(
            DeviceTz(zoneId: zoneId, offsetMinutes: o, autoTimeZone: 0));
      }
    };
    return p;
  }

  @override
  final PlatformCapabilities capabilities;

  @override
  final DeviceTzControl? control;

  DeviceTz _deviceTz;
  final _tzChanges = StreamController<DeviceTz>.broadcast();
  int openDateSettingsCalls = 0;

  /// 테스트에서 기기 시간대가 바뀐 것처럼 만든다
  void setDeviceTz(DeviceTz tz) {
    _deviceTz = tz;
    _tzChanges.add(tz);
  }

  @override
  Future<DeviceTz> currentDeviceTz() async => _deviceTz;

  @override
  Stream<DeviceTz> get deviceTzChanges => _tzChanges.stream;

  @override
  Future<void> openDateSettings() async => openDateSettingsCalls++;
}

/// 테스트용 [DeviceTzControl]. 호출을 [calls] 에 기록한다.
class FakeDeviceTzControl implements DeviceTzControl {
  FakeDeviceTzControl({
    ControlStatus initial = const ControlStatus(phase: ControlPhase.idle),
    this.connectResult,
    this.pairResult,
    this.pairingStart = (started: true, reason: null),
    this.pairingPort,
  }) : _current = initial;

  ControlStatus _current;
  ControlStatus? connectResult;
  ControlStatus? pairResult;
  PairingStart pairingStart;
  int? pairingPort;
  final List<String> calls = [];
  final List<String> nativeLog = [];

  /// 적용에 성공했을 때 (FakeDevicePlatform.crew 가 기기 시간대를 바꾼다)
  void Function(String zoneId)? onApplied;

  /// 다음 apply 에서 던질 예외 (한 번만)
  Object? failNextApply;
  final _status = StreamController<ControlStatus>.broadcast();

  ControlStatus get current => _current;

  ControlStatus _set(ControlStatus s) {
    _current = s;
    _status.add(s);
    return s;
  }

  @override
  Stream<ControlStatus> get status => _status.stream;

  @override
  Future<ControlStatus> currentStatus() async => _current;

  @override
  Future<ApplyResult> apply(String zoneId,
      {Duration budget = const Duration(seconds: 15)}) async {
    calls.add('apply:$zoneId');
    final e = failNextApply;
    if (e != null) {
      failNextApply = null;
      throw e;
    }
    final ok = _current.connected;
    if (ok) onApplied?.call(zoneId);
    return ApplyResult(
      ok: ok,
      waiting: !ok,
      message: ok ? '$zoneId 적용' : '$zoneId 적용 대기',
    );
  }

  @override
  Future<ControlStatus> connect() async {
    calls.add('connect');
    return _set(connectResult ??
        const ControlStatus(phase: ControlPhase.ready, via: '127.0.0.1:5555'));
  }

  @override
  Future<void> disconnect({bool revokeSecureSettings = false}) async {
    calls.add('disconnect:$revokeSecureSettings');
    _set(const ControlStatus(phase: ControlPhase.idle));
  }

  @override
  Future<PairingStart> startNotificationPairing() async {
    calls.add('startNotificationPairing');
    return pairingStart;
  }

  @override
  Future<int?> discoverPairingPort() async {
    calls.add('discoverPairingPort');
    return pairingPort;
  }

  @override
  Future<ControlStatus> pairManual(
      {required int port, required String code}) async {
    calls.add('pairManual:$port:$code');
    return _set(pairResult ?? const ControlStatus(phase: ControlPhase.ready));
  }

  @override
  Future<void> setOptions({bool? autoReconnect, bool? noWifiMode}) async {
    calls.add('setOptions:$autoReconnect:$noWifiMode');
    _set(_current.copyWith(
      autoReconnect: autoReconnect,
      noWifiMode: noWifiMode,
    ));
  }

  @override
  Future<void> openWirelessDebugging() async =>
      calls.add('openWirelessDebugging');

  @override
  Future<void> openDeveloperSettings() async =>
      calls.add('openDeveloperSettings');

  @override
  Future<List<String>> drainNativeLog() async => List.of(nativeLog);
}

/// 테스트용 [ShipBridge] (M4 잔여 이행용 브리지). 호출을 [calls] 에 기록한다.
class FakeShipBridge implements ShipBridge {
  FakeShipBridge({
    this.logText = '',
    this.legacy,
    this.info = const DeviceInfo(
      sdk: 34,
      release: '14',
      device: 'Google Pixel 8',
    ),
  });

  String logText;

  /// [readLegacy] 가 돌려줄 기존 네이티브 값 (null 이면 이전할 값 없음)
  LegacySettings? legacy;

  /// 다음 [readLegacy] 에서 던질 예외 (한 번만)
  Object? failLegacy;

  DeviceInfo info;
  final List<String> calls = [];
  final List<String> reportedErrors = [];
  final List<ShipSettings> mirrored = [];
  final List<String> appended = [];

  @override
  Future<LegacySettings?> readLegacy() async {
    calls.add('readLegacy');
    final e = failLegacy;
    if (e != null) {
      failLegacy = null;
      throw e;
    }
    return legacy;
  }

  @override
  Future<void> mirrorLegacy(ShipSettings settings) async {
    calls.add('mirror');
    mirrored.add(settings);
  }

  @override
  Future<DeviceInfo> deviceInfo() async => info;

  @override
  Future<DeviceInfo> setUseRoot(bool enabled) async {
    calls.add('setUseRoot:$enabled');
    info = DeviceInfo(
      sdk: info.sdk,
      release: info.release,
      device: info.device,
      sentryEnabled: info.sentryEnabled,
      useRoot: enabled,
      rootVerified: enabled ? true : null,
    );
    return info;
  }

  @override
  Future<String> log() async => logText;

  @override
  Future<void> clearLog() async {
    calls.add('clearLog');
    logText = '';
  }

  @override
  Future<void> appendLog(List<String> lines) async {
    appended.addAll(lines);
    logText = [logText, ...lines].where((l) => l.isNotEmpty).join('\n');
  }

  @override
  Future<void> reportError(String message, String? stack) async =>
      reportedErrors.add(message);
}
