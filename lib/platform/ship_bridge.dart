import '../data/settings_repository.dart';
import '../features/watch/domain/ship_settings.dart';
import 'pigeon/doros_platform.g.dart';

/// 로그·진단 화면에 보이는 기기 정보
final class DeviceInfo {
  const DeviceInfo({
    this.sdk = 0,
    this.release = '',
    this.device = '',
    this.useRoot = false,
    this.rootVerified,
  });

  final int sdk;
  final String release;
  final String device;
  final bool useRoot;
  final bool? rootVerified;
}

/// 기존 `ship_time` prefs 브리지. 설정·오프셋·디데이·위젯 상태의 원본은 Dart
/// ([SettingsRepository] + `WidgetBridge`)이고, 여기 남은 것은
/// 기존 값 1회 읽기(이전)·미러, 기기 정보, 루트 옵션뿐이다.
/// 미러는 crew 네이티브의 앱 밖 재연결(적용 대기 zone)과 스냅샷이 없을 때의 위젯 폴백이 같은 값을 보게 한다.
/// 진단 로그는 `DiagnosticLogRepository`, 오류 보고는 `CrashReporter`(Crashlytics)가 맡는다.
/// (M6: 루트·Device Owner 를 유지하기로 해서 이 브리지도 유지)
abstract class ShipBridge {
  /// 기존 네이티브 prefs (첫 실행 이전용)
  Future<LegacySettings?> readLegacy();

  /// Dart 설정을 기존 네이티브 prefs 에 비춰 둔다
  /// (crew 네이티브 재연결의 적용 대기 zone·디버그 훅·위젯 폴백이 같은 값을 보도록)
  Future<void> mirrorLegacy(ShipSettings settings);

  Future<DeviceInfo> deviceInfo();
  Future<DeviceInfo> setUseRoot(bool enabled);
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
        useRoot: useRoot,
        rootVerified: rootVerified,
      );
}
