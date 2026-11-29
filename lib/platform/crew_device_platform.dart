import 'dart:async';

import 'device_platform.dart';
import 'pigeon/doros_platform.g.dart';
import 'pigeon_mappers.dart';

/// Android crew: 무선 디버깅(ADB)으로 기기 시간대를 직접 바꾼다.
class CrewDevicePlatform implements DevicePlatform {
  CrewDevicePlatform(
    this.capabilities, {
    HostDeviceApi? host,
    CrewControlApi? crew,
  })  : _host = host ?? HostDeviceApi(),
        control = PigeonDeviceTzControl(crew ?? CrewControlApi());

  final HostDeviceApi _host;

  @override
  final PlatformCapabilities capabilities;

  @override
  final DeviceTzControl control;

  @override
  Future<DeviceTz> currentDeviceTz() async =>
      (await _host.currentDeviceTz()).toModel();

  @override
  Stream<DeviceTz> get deviceTzChanges => const Stream.empty();

  @override
  Future<void> openDateSettings() => _host.openDateSettings();
}

/// Pigeon [CrewControlApi] 위의 [DeviceTzControl].
/// M5 의 controlStatusChanged 이벤트 전까지는 호출 결과로 [status] 를 흘려보낸다.
class PigeonDeviceTzControl implements DeviceTzControl {
  PigeonDeviceTzControl(this._api);

  final CrewControlApi _api;
  final _status = StreamController<ControlStatus>.broadcast();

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

  @override
  Future<List<String>> drainNativeLog() => _api.drainNativeLog();
}
