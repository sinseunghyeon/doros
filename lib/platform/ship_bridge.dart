import '../core/ship/ship_snapshot.dart';
import 'pigeon/doros_platform.g.dart';

/// M3 이행용: 선박 시간 설정·상태의 원본이 아직 네이티브(Prefs)일 때 쓰는 타입 있는 브리지.
/// M4 에서 설정 Repository·위젯 스냅샷이 Dart 로 옮겨지면 제거한다.
abstract class ShipBridge {
  Future<ShipSnapshot> snapshot();

  /// [deltaMinutes]: ±60 / ±30
  Future<ShipSnapshot> adjust(int deltaMinutes);

  /// [offsetMinutes]: 분 단위 UTC 오프셋 (30분 단위)
  Future<ShipSnapshot> setOffset(int offsetMinutes);
  Future<ShipSnapshot> reapply();
  Future<ShipSnapshot> adoptSystemOffset();
  Future<ShipSnapshot> setSync(bool enabled);

  /// [date] 는 "yyyy-MM-dd". null 이면 디데이 삭제.
  Future<ShipSnapshot> setDday(String title, String? date);

  /// 위젯 배경 불투명도 0~100 %
  Future<ShipSnapshot> setWidgetOpacity(int percent);
  Future<ShipSnapshot> setUseRoot(bool enabled);

  Future<String> log();
  Future<void> clearLog();

  /// Flutter 쪽 예외. DSN이 없거나 debug면 네이티브가 무시한다.
  Future<void> reportError(String message, String? stack);
}

/// Pigeon [ShipBridgeApi] 구현
class PigeonShipBridge implements ShipBridge {
  PigeonShipBridge({ShipBridgeApi? api}) : _api = api ?? ShipBridgeApi();

  final ShipBridgeApi _api;

  @override
  Future<ShipSnapshot> snapshot() async => (await _api.getSnapshot()).toModel();

  @override
  Future<ShipSnapshot> adjust(int deltaMinutes) async =>
      (await _api.adjustOffset(deltaMinutes)).toModel();

  @override
  Future<ShipSnapshot> setOffset(int offsetMinutes) async =>
      (await _api.setOffset(offsetMinutes)).toModel();

  @override
  Future<ShipSnapshot> reapply() async => (await _api.reapply()).toModel();

  @override
  Future<ShipSnapshot> adoptSystemOffset() async =>
      (await _api.adoptSystemOffset()).toModel();

  @override
  Future<ShipSnapshot> setSync(bool enabled) async =>
      (await _api.setSync(enabled)).toModel();

  @override
  Future<ShipSnapshot> setDday(String title, String? date) async =>
      (await _api.setDday(title, date)).toModel();

  @override
  Future<ShipSnapshot> setWidgetOpacity(int percent) async =>
      (await _api.setWidgetOpacity(percent)).toModel();

  @override
  Future<ShipSnapshot> setUseRoot(bool enabled) async =>
      (await _api.setUseRoot(enabled)).toModel();

  @override
  Future<String> log() => _api.getLog();

  @override
  Future<void> clearLog() => _api.clearLog();

  @override
  Future<void> reportError(String message, String? stack) =>
      _api.reportError(message, stack);
}

extension ShipSnapshotDtoX on ShipSnapshotDto {
  ShipSnapshot toModel() => ShipSnapshot(
        offsetMinutes: offsetMinutes,
        label: label,
        zoneId: zoneId,
        systemSupported: systemSupported,
        ddayTitle: ddayTitle,
        ddayDate: ddayDate,
        ddayDays: ddayDays,
        ddayLabel: ddayLabel,
        widgetOpacity: widgetOpacity,
        sync: sync,
        useRoot: useRoot,
        rootVerified: rootVerified,
        status: ShipApplyStatus.fromCode(statusState),
        statusText: statusText,
        systemZone: systemZone,
        systemOffsetMinutes: systemOffsetMinutes,
        autoTimeZone: autoTimeZone,
        pendingApply: pendingApply,
        sentryEnabled: sentryEnabled,
        sdk: sdk,
        release: release,
        device: device,
        lastOk: lastOk,
        lastMessage: lastMessage,
      );
}
