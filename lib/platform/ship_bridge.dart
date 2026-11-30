import '../data/settings_repository.dart';
import '../features/watch/domain/ship_settings.dart';
import 'pigeon/doros_platform.g.dart';

/// 로그·진단 화면에 보이는 기기 정보
final class DeviceInfo {
  const DeviceInfo({
    this.sdk = 0,
    this.release = '',
    this.device = '',
    this.sentryEnabled = false,
    this.useRoot = false,
    this.rootVerified,
  });

  final int sdk;
  final String release;
  final String device;

  /// release + Sentry DSN 이 있을 때만 진단 로그를 개발자에게 보낸다 (M5 에서 Crashlytics)
  final bool sentryEnabled;
  final bool useRoot;
  final bool? rootVerified;
}

/// M4 잔여 이행용 브리지. 설정·오프셋·디데이·위젯 상태의 원본은 Dart
/// ([SettingsRepository] + `WidgetBridge`)로 옮겨졌고, 여기 남은 것은
/// 기존 `ship_time` prefs 1회 읽기·미러, 기기 정보, 루트 옵션, 진단 로그뿐이다.
/// M5(로그 Dart화)·M6(죽은 Kotlin 삭제)에서 없앤다.
abstract class ShipBridge {
  /// 기존 네이티브 prefs (첫 실행 이전용)
  Future<LegacySettings?> readLegacy();

  /// Dart 설정을 기존 네이티브 prefs 에 비춰 둔다
  /// (crew 네이티브 재연결의 적용 대기 zone·디버그 훅·위젯 폴백이 같은 값을 보도록)
  Future<void> mirrorLegacy(ShipSettings settings);

  Future<DeviceInfo> deviceInfo();
  Future<DeviceInfo> setUseRoot(bool enabled);

  Future<String> log();
  Future<void> clearLog();
  Future<void> appendLog(List<String> lines);

  /// Flutter 쪽 예외. DSN이 없거나 debug면 네이티브가 무시한다.
  Future<void> reportError(String message, String? stack);
}

/// Pigeon [ShipBridgeApi] 구현
class PigeonShipBridge implements ShipBridge {
  PigeonShipBridge({ShipBridgeApi? api}) : _api = api ?? ShipBridgeApi();

  final ShipBridgeApi _api;

  @override
  Future<LegacySettings?> readLegacy() async =>
      (await _api.readLegacyPrefs()).toModel();

  @override
  Future<void> mirrorLegacy(ShipSettings settings) =>
      _api.mirrorLegacyPrefs(settings.toLegacyDto());

  @override
  Future<DeviceInfo> deviceInfo() async =>
      (await _api.getDeviceInfo()).toModel();

  @override
  Future<DeviceInfo> setUseRoot(bool enabled) async =>
      (await _api.setUseRoot(enabled)).toModel();

  @override
  Future<String> log() => _api.getLog();

  @override
  Future<void> clearLog() => _api.clearLog();

  @override
  Future<void> appendLog(List<String> lines) => _api.appendLog(lines);

  @override
  Future<void> reportError(String message, String? stack) =>
      _api.reportError(message, stack);
}

extension LegacyPrefsDtoX on LegacyPrefsDto {
  LegacySettings toModel() => LegacySettings(
        hasOffset: hasOffset,
        settings: ShipSettings(
          shipOffsetMinutes: offsetMinutes,
          widgetOpacity: widgetOpacity,
          syncDeviceTz: sync,
          ddayTitle: ddayTitle,
          ddayDate: ddayDate ?? '',
          useRoot: useRoot,
        ),
      );
}

extension ShipSettingsLegacyX on ShipSettings {
  LegacyPrefsDto toLegacyDto() => LegacyPrefsDto(
        offsetMinutes: shipOffsetMinutes,
        hasOffset: true,
        ddayTitle: hasDday ? ddayTitle : '',
        ddayDate: hasDday ? ddayDate : null,
        widgetOpacity: widgetOpacity,
        sync: syncDeviceTz,
        useRoot: useRoot,
      );
}

extension DeviceInfoDtoX on DeviceInfoDto {
  DeviceInfo toModel() => DeviceInfo(
        sdk: sdk,
        release: release,
        device: device,
        sentryEnabled: sentryEnabled,
        useRoot: useRoot,
        rootVerified: rootVerified,
      );
}
