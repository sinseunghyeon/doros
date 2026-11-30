import 'dart:async';

import 'package:flutter/foundation.dart';

import 'device_platform.dart';
import 'pigeon/doros_platform.g.dart';
import 'pigeon_mappers.dart';

/// 네이티브 시간대 이벤트를 모델 스트림으로 (채널 오류는 로그만 남기고 끊지 않는다)
Stream<DeviceTz> deviceTzEventStream(Stream<DeviceTzDto> Function() events) =>
    events()
        .map((d) => d.toModel())
        .handleError((Object e) => debugPrint('시간대 이벤트 오류: $e'));

/// Android crew: 무선 디버깅(ADB)으로 기기 시간대를 직접 바꾼다.
class CrewDevicePlatform implements DevicePlatform {
  CrewDevicePlatform(
    this.capabilities, {
    HostDeviceApi? host,
    CrewControlApi? crew,
    Stream<DeviceTzDto> Function()? tzEvents,
    Stream<ControlStatusDto> Function()? statusEvents,
  })  : _host = host ?? HostDeviceApi(),
        _tzEvents = tzEvents ?? deviceTzEvents,
        control = PigeonDeviceTzControl(crew ?? CrewControlApi(),
            events: statusEvents ?? controlStatusEvents);

  final HostDeviceApi _host;
  final Stream<DeviceTzDto> Function() _tzEvents;

  @override
  final PlatformCapabilities capabilities;

  @override
  final DeviceTzControl control;

  @override
  Future<DeviceTz> currentDeviceTz() async =>
      (await _host.currentDeviceTz()).toModel();

  @override
  Stream<DeviceTz> get deviceTzChanges => deviceTzEventStream(_tzEvents);

  @override
  Future<void> openDateSettings() => _host.openDateSettings();

  @override
  Future<List<String>> drainNativeLog() => _host.drainNativeLog();
}

/// Pigeon [CrewControlApi] 위의 [DeviceTzControl].
/// [status] 는 네이티브 `controlStatusEvents`(연결·대기·결과가 바뀔 때만) 와
/// 이쪽 호출 결과(connect·pairManual·currentStatus)를 합친 broadcast 스트림이다 (M5, 폴링 없음).
class PigeonDeviceTzControl implements DeviceTzControl {
  PigeonDeviceTzControl(this._api, {Stream<ControlStatusDto> Function()? events})
      : _events = events ?? controlStatusEvents {
    _status = StreamController<ControlStatus>.broadcast(
      onListen: _startEvents,
      onCancel: _stopEvents,
    );
  }

  final CrewControlApi _api;
  final Stream<ControlStatusDto> Function() _events;
  late final StreamController<ControlStatus> _status;
  StreamSubscription<ControlStatusDto>? _sub;

  void _startEvents() {
    _sub ??= _events().listen(
      (d) => _emit(d.toModel()),
      onError: (Object e) => debugPrint('crew 상태 이벤트 오류: $e'),
    );
  }

  Future<void> _stopEvents() async {
    final s = _sub;
    _sub = null;
    await s?.cancel();
  }

  ControlStatus _emit(ControlStatus s) {
    if (!_status.isClosed) _status.add(s);
    return s;
  }

  @override
  Stream<ControlStatus> get status => _status.stream;

  @override
  Future<ControlStatus> currentStatus() async =>
      _emit((await _api.status()).toModel());

  @override
  Future<ApplyResult> apply(String zoneId,
          {Duration budget = const Duration(seconds: 15)}) async =>
      (await _api.apply(zoneId, budget.inMilliseconds)).toModel();

  @override
  Future<ControlStatus> connect() async =>
      _emit((await _api.connect()).toModel());

  @override
  Future<void> disconnect({bool revokeSecureSettings = false}) async {
    await _api.disconnect(revokeSecureSettings);
    await currentStatus();
  }

  @override
  Future<PairingStart> startNotificationPairing() async {
    final r = await _api.startNotificationPairing();
    return (started: r.started, reason: r.reason);
  }

  @override
  Future<int?> discoverPairingPort() => _api.discoverPairingPort();

  @override
  Future<ControlStatus> pairManual(
          {required int port, required String code}) async =>
      _emit((await _api.pairManual(port, code)).toModel());

  @override
  Future<void> setOptions({bool? autoReconnect, bool? noWifiMode}) =>
      _api.setOptions(autoReconnect, noWifiMode);

  @override
  Future<void> openWirelessDebugging() => _api.openWirelessDebugging();

  @override
  Future<void> openDeveloperSettings() => _api.openDeveloperSettings();
}
