import 'dart:async';

import '../core/ship/ship_snapshot.dart';
import '../core/time/dday.dart' as dday;
import '../core/time/zones.dart';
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
  }) =>
      FakeDevicePlatform(
        capabilities: const PlatformCapabilities(
          deviceTzControl: true,
          platform: 'android',
          flavor: 'crew',
        ),
        deviceTz: deviceTz,
        control: control ?? FakeDeviceTzControl(),
      );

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
    final ok = _current.connected;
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

/// 테스트용 [ShipBridge]. 표시 전용(store)처럼 동작한다.
class FakeShipBridge implements ShipBridge {
  FakeShipBridge({
    ShipSnapshot? initial,
    this.logText = '',
    int Function()? nowMs,
  })  : _nowMs = nowMs ?? (() => DateTime.now().millisecondsSinceEpoch),
        _s = initial ??
            ShipSnapshot(
              offsetMinutes: 540,
              label: offsetLabel(540),
              zoneId: systemZoneId(540),
              systemZone: 'Asia/Seoul',
              systemOffsetMinutes: 540,
            );

  ShipSnapshot _s;
  String logText;
  final int Function() _nowMs;
  final List<String> calls = [];
  final List<String> reportedErrors = [];

  /// 다음 호출에서 던질 예외 (한 번만)
  Object? failNext;

  ShipSnapshot get current => _s;

  void _maybeFail() {
    final e = failNext;
    if (e != null) {
      failNext = null;
      throw e;
    }
  }

  ShipSnapshot _withOffset(int minutes, {bool result = true}) {
    final o = clampOffset(minutes);
    final id = systemZoneId(o);
    final label = offsetLabel(o);
    final date = _s.ddayDate;
    final days = date == null ? null : dday.daysLeft(date, o, nowMs: _nowMs());
    final prev = _s;
    // copyWith 는 null 로 지울 수 없어 오프셋 관련 값은 새로 만든다
    _s = ShipSnapshot(
      offsetMinutes: o,
      label: label,
      zoneId: id,
      systemSupported: id != null,
      ddayTitle: prev.ddayTitle,
      ddayDate: date,
      ddayDays: days,
      ddayLabel: days == null ? null : dday.ddayLabel(days),
      widgetOpacity: prev.widgetOpacity,
      sync: prev.sync,
      useRoot: prev.useRoot,
      rootVerified: prev.rootVerified,
      status: prev.status,
      statusText: prev.statusText,
      systemZone: prev.systemZone,
      systemOffsetMinutes: prev.systemOffsetMinutes,
      autoTimeZone: prev.autoTimeZone,
      pendingApply: prev.pendingApply,
      sentryEnabled: prev.sentryEnabled,
      sdk: prev.sdk,
      release: prev.release,
      device: prev.device,
      lastOk: result ? true : null,
      lastMessage: result ? '선박 시간 $label (표시 전용)' : null,
    );
    return _s;
  }

  ShipSnapshot _plain() => _s = _s.copyWith(clearLast: true);

  @override
  Future<ShipSnapshot> snapshot() async {
    _maybeFail();
    calls.add('snapshot');
    return _plain();
  }

  @override
  Future<ShipSnapshot> adjust(int deltaMinutes) async {
    _maybeFail();
    calls.add('adjust:$deltaMinutes');
    return _withOffset(_s.offsetMinutes + deltaMinutes);
  }

  @override
  Future<ShipSnapshot> setOffset(int offsetMinutes) async {
    _maybeFail();
    calls.add('setOffset:$offsetMinutes');
    return _withOffset(offsetMinutes);
  }

  @override
  Future<ShipSnapshot> reapply() async {
    _maybeFail();
    calls.add('reapply');
    return _withOffset(_s.offsetMinutes);
  }

  @override
  Future<ShipSnapshot> adoptSystemOffset() async {
    _maybeFail();
    calls.add('adoptSystemOffset');
    _withOffset(_s.systemOffsetMinutes, result: false);
    return _plain();
  }

  @override
  Future<ShipSnapshot> setSync(bool enabled) async {
    _maybeFail();
    calls.add('setSync:$enabled');
    _s = _s.copyWith(sync: enabled);
    return _plain();
  }

  @override
  Future<ShipSnapshot> setDday(String title, String? date) async {
    _maybeFail();
    calls.add('setDday:$title:$date');
    if (date == null || date.trim().isEmpty) {
      _s = _s.copyWith(clearDday: true);
      return _plain();
    }
    final days = dday.daysLeft(date, _s.offsetMinutes, nowMs: _nowMs());
    if (days == null) throw ArgumentError('날짜 형식 오류: $date');
    _s = _s.copyWith(
      ddayTitle: title.trim(),
      ddayDate: date.trim(),
      ddayDays: days,
      ddayLabel: dday.ddayLabel(days),
    );
    return _plain();
  }

  @override
  Future<ShipSnapshot> setWidgetOpacity(int percent) async {
    _maybeFail();
    calls.add('setWidgetOpacity:$percent');
    _s = _s.copyWith(widgetOpacity: percent.clamp(0, 100));
    return _plain();
  }

  @override
  Future<ShipSnapshot> setUseRoot(bool enabled) async {
    _maybeFail();
    calls.add('setUseRoot:$enabled');
    _s = _s.copyWith(useRoot: enabled);
    return _plain();
  }

  @override
  Future<String> log() async => logText;

  @override
  Future<void> clearLog() async {
    calls.add('clearLog');
    logText = '';
  }

  @override
  Future<void> reportError(String message, String? stack) async =>
      reportedErrors.add(message);
}
