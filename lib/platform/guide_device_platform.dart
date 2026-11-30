import 'device_platform.dart';
import 'crew_device_platform.dart' show deviceTzEventStream;
import 'pigeon/doros_platform.g.dart';
import 'pigeon_mappers.dart';

/// Android store · iOS: 기기 시간대를 바꾸지 않고 안내만 한다 (`control == null`).
class GuideDevicePlatform implements DevicePlatform {
  GuideDevicePlatform(
    this.capabilities, {
    HostDeviceApi? host,
    Stream<DeviceTzDto> Function()? tzEvents,
  })  : _host = host ?? HostDeviceApi(),
        _tzEvents = tzEvents ?? deviceTzEvents;

  final HostDeviceApi _host;
  final Stream<DeviceTzDto> Function() _tzEvents;

  @override
  final PlatformCapabilities capabilities;

  @override
  Future<DeviceTz> currentDeviceTz() async =>
      (await _host.currentDeviceTz()).toModel();

  /// 네이티브 시간대 이벤트 (Android: TIMEZONE_CHANGED 등, iOS: NSSystemTimeZoneDidChange ·
  /// significantTimeChange). 그 밖의 플랫폼은 이벤트가 없어 앱 복귀 때 다시 읽는다.
  @override
  Stream<DeviceTz> get deviceTzChanges =>
      capabilities.platform == 'android' || capabilities.platform == 'ios'
          ? deviceTzEventStream(_tzEvents)
          : const Stream.empty();

  @override
  Future<void> openDateSettings() => _host.openDateSettings();

  @override
  Future<List<String>> drainNativeLog() => _host.drainNativeLog();

  @override
  DeviceTzControl? get control => null;
}
