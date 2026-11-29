import '../time/zones.dart';

/// 기기 시간대 적용 상태 (값 순서는 기존 Kotlin Prefs.STATE_* 와 같다)
enum ShipApplyStatus {
  none,
  ok,
  fail,
  pending,

  /// 연결이 없어 적용 대기 중 (연결되면 자동 적용)
  waiting;

  static ShipApplyStatus fromCode(int code) =>
      code >= 0 && code < values.length ? values[code] : none;
}

/// 화면에 보이는 선박 시간 상태의 불변 스냅샷.
/// M4 부터 설정 원본은 Dart `SettingsRepository` 이고, `ShipControllerNotifier` 가
/// 설정·기기 시간대·연결 상태·기기 정보로 이 모델을 조립한다.
final class ShipSnapshot {
  const ShipSnapshot({
    required this.offsetMinutes,
    required this.label,
    this.zoneId,
    this.systemSupported = true,
    this.ddayTitle = '',
    this.ddayDate,
    this.ddayDays,
    this.ddayLabel,
    this.widgetOpacity = 90,
    this.sync = true,
    this.useRoot = false,
    this.rootVerified,
    this.status = ShipApplyStatus.none,
    this.statusText = '',
    this.systemZone = '',
    this.systemOffsetMinutes = 0,
    this.autoTimeZone = -1,
    this.pendingApply = false,
    this.sentryEnabled = false,
    this.sdk = 0,
    this.release = '',
    this.device = '',
    this.lastOk,
    this.lastMessage,
  });

  /// 선박 시간 범위 (분) — Kotlin Zones.MIN / MAX 와 같다
  static const int minOffset = kMinOffsetMinutes;
  static const int maxOffset = kMaxOffsetMinutes;

  /// 선박 시간 UTC 오프셋 (분, 30분 단위)
  final OffsetMinutes offsetMinutes;
  final String label;

  /// 시스템에 적용할 시간대. 30분 값 중 해당 시간대가 없으면 null (표시 전용)
  final String? zoneId;
  final bool systemSupported;

  /// 디데이 (없으면 ddayDate == null)
  final String ddayTitle;
  final String? ddayDate;

  /// 선박 시간 기준 남은 날 수 (오늘 0, 지나면 음수)
  final int? ddayDays;

  /// "D-12" / "D-Day" / "D+3"
  final String? ddayLabel;

  /// 위젯 배경 불투명도 0~100 %
  final int widgetOpacity;
  final bool sync;
  final bool useRoot;
  final bool? rootVerified;
  final ShipApplyStatus status;
  final String statusText;
  final String systemZone;
  final OffsetMinutes systemOffsetMinutes;

  /// 1 = 자동, 0 = 수동, -1 = 알 수 없음
  final int autoTimeZone;

  /// 시스템에 아직 적용하지 못한 변경이 있음 (연결되면 자동 적용)
  final bool pendingApply;

  /// release 이고 Sentry DSN 이 있을 때만 진단 로그를 개발자에게 보낸다
  final bool sentryEnabled;
  final int sdk;
  final String release;
  final String device;

  /// 직전 동작(오프셋 변경·다시 적용) 결과. 그 외에는 null
  final bool? lastOk;
  final String? lastMessage;

  bool get systemMatches => systemOffsetMinutes == offsetMinutes;

  ShipSnapshot copyWith({
    OffsetMinutes? offsetMinutes,
    String? label,
    String? zoneId,
    bool? systemSupported,
    String? ddayTitle,
    String? ddayDate,
    int? ddayDays,
    String? ddayLabel,
    bool clearDday = false,
    int? widgetOpacity,
    bool? sync,
    bool? useRoot,
    bool? rootVerified,
    ShipApplyStatus? status,
    String? statusText,
    String? systemZone,
    OffsetMinutes? systemOffsetMinutes,
    int? autoTimeZone,
    bool? pendingApply,
    bool? sentryEnabled,
    int? sdk,
    String? release,
    String? device,
    bool? lastOk,
    String? lastMessage,
    bool clearLast = false,
  }) =>
      ShipSnapshot(
        offsetMinutes: offsetMinutes ?? this.offsetMinutes,
        label: label ?? this.label,
        zoneId: zoneId ?? this.zoneId,
        systemSupported: systemSupported ?? this.systemSupported,
        ddayTitle: clearDday ? '' : (ddayTitle ?? this.ddayTitle),
        ddayDate: clearDday ? null : (ddayDate ?? this.ddayDate),
        ddayDays: clearDday ? null : (ddayDays ?? this.ddayDays),
        ddayLabel: clearDday ? null : (ddayLabel ?? this.ddayLabel),
        widgetOpacity: widgetOpacity ?? this.widgetOpacity,
        sync: sync ?? this.sync,
        useRoot: useRoot ?? this.useRoot,
        rootVerified: rootVerified ?? this.rootVerified,
        status: status ?? this.status,
        statusText: statusText ?? this.statusText,
        systemZone: systemZone ?? this.systemZone,
        systemOffsetMinutes: systemOffsetMinutes ?? this.systemOffsetMinutes,
        autoTimeZone: autoTimeZone ?? this.autoTimeZone,
        pendingApply: pendingApply ?? this.pendingApply,
        sentryEnabled: sentryEnabled ?? this.sentryEnabled,
        sdk: sdk ?? this.sdk,
        release: release ?? this.release,
        device: device ?? this.device,
        lastOk: clearLast ? null : (lastOk ?? this.lastOk),
        lastMessage: clearLast ? null : (lastMessage ?? this.lastMessage),
      );
}
