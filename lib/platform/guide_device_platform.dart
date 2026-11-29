import 'device_platform.dart';
import 'pigeon/doros_platform.g.dart';
import 'pigeon_mappers.dart';

/// Android store · iOS: 기기 시간대를 바꾸지 않고 안내만 한다 (`control == null`).
class GuideDevicePlatform implements DevicePlatform {
  GuideDevicePlatform(this.capabilities, {HostDeviceApi? host})
      : _host = host ?? HostDeviceApi();

  final HostDeviceApi _host;

  @override
  final PlatformCapabilities capabilities;

  @override
  Future<DeviceTz> currentDeviceTz() async =>
      (await _host.currentDeviceTz()).toModel();

  @override
  Stream<DeviceTz> get deviceTzChanges => const Stream.empty();

  @override
  Future<void> openDateSettings() => _host.openDateSettings();

  @override
  DeviceTzControl? get control => null;
}
