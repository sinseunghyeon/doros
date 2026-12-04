import '../../../core/time/dday.dart' as dday;
import '../../../core/time/zones.dart';

/// 이 기기의 선박 시간 설정 (불변). 원본은 `SettingsRepository` (M4 부터 Dart).
/// 순수 Dart — Flutter·Riverpod·플랫폼 API 를 쓰지 않는다 (위젯 백그라운드 isolate 에서도 사용).
final class ShipSettings {
  const ShipSettings({
    this.shipOffsetMinutes = defaultOffsetMinutes,
    this.widgetOpacity = defaultWidgetOpacity,
    this.syncDeviceTz = true,
    this.ddayTitle = '',
    this.ddayDate = '',
    this.ddayEndDate = '',
    this.useRoot = false,
  });

  static const OffsetMinutes defaultOffsetMinutes = 540;
  static const int defaultWidgetOpacity = 90;

  /// 30분 단위 UTC 오프셋 (분). 항상 [clampOffset] 을 거친 값
  final OffsetMinutes shipOffsetMinutes;

  /// 위젯 배경 불투명도 0~100 %
  final int widgetOpacity;

  /// crew: 선박 시간을 바꿀 때 기기 시간대도 함께 바꾼다
  final bool syncDeviceTz;

  /// 디데이 제목 (최대 12자, 없으면 '')
  final String ddayTitle;

  /// 디데이 날짜 "yyyy-MM-dd" (없으면 '')
  final String ddayDate;

  /// 기간 일정의 마지막 날 "yyyy-MM-dd" (하루짜리·없으면 '' = [ddayDate] 와 같은 날)
  final String ddayEndDate;

  /// crew: 루트(su) 경로도 시도
  final bool useRoot;

  bool get hasDday => ddayDate.isNotEmpty;

  String get offsetText => offsetLabel(shipOffsetMinutes);

  /// 시스템에 적용할 zone id. 없으면 null (표시 전용)
  String? get systemZone => systemZoneId(shipOffsetMinutes);

  ShipSettings copyWith({
    OffsetMinutes? shipOffsetMinutes,
    int? widgetOpacity,
    bool? syncDeviceTz,
    String? ddayTitle,
    String? ddayDate,
    String? ddayEndDate,
    bool? useRoot,
  }) =>
      ShipSettings(
        shipOffsetMinutes: shipOffsetMinutes ?? this.shipOffsetMinutes,
        widgetOpacity: widgetOpacity ?? this.widgetOpacity,
        syncDeviceTz: syncDeviceTz ?? this.syncDeviceTz,
        ddayTitle: ddayTitle ?? this.ddayTitle,
        ddayDate: ddayDate ?? this.ddayDate,
        ddayEndDate: ddayEndDate ?? this.ddayEndDate,
        useRoot: useRoot ?? this.useRoot,
      );

  @override
  bool operator ==(Object other) =>
      other is ShipSettings &&
      other.shipOffsetMinutes == shipOffsetMinutes &&
      other.widgetOpacity == widgetOpacity &&
      other.syncDeviceTz == syncDeviceTz &&
      other.ddayTitle == ddayTitle &&
      other.ddayDate == ddayDate &&
      other.ddayEndDate == ddayEndDate &&
      other.useRoot == useRoot;

  @override
  int get hashCode => Object.hash(shipOffsetMinutes, widgetOpacity,
      syncDeviceTz, ddayTitle, ddayDate, ddayEndDate, useRoot);

  @override
  String toString() =>
      'ShipSettings($offsetText, opacity=$widgetOpacity, sync=$syncDeviceTz, '
      'dday="$ddayTitle" $ddayDate, root=$useRoot)';
}

/// 위젯 불투명도를 0~100 으로 자른다
int clampOpacity(int percent) => percent.clamp(0, 100);

/// 디데이 제목(포트·이름) 최대 길이 — 위젯에 그대로 나가므로 12자로 막는다
const int kDdayTitleMaxLength = 12;

/// 나라 이름 최대 길이 — 앱 안과 공유할 때만 쓰고 위젯에는 나가지 않는다
const int kDdayCountryMaxLength = 20;

/// 디데이 날짜 형식 검사. 비었으면 true (삭제), "yyyy-MM-dd" 가 실제 날짜면 true.
bool isValidDdayDate(String date) =>
    date.trim().isEmpty || dday.daysLeft(date.trim(), 0, nowMs: 0) != null;

/// 선박 날짜 기준 디데이 (없거나 형식이 틀리면 null).
/// days 는 시작일까지, label 은 기간 일정이면 머무는 중 "2일째" 처럼 상태까지 담는다.
({int days, String label})? ddayOf(ShipSettings s, {required int nowMs}) {
  if (!s.hasDday) return null;
  final days = dday.daysLeft(s.ddayDate, s.shipOffsetMinutes, nowMs: nowMs);
  if (days == null) return null;
  final end = s.ddayEndDate.trim().isEmpty ? s.ddayDate : s.ddayEndDate;
  final endDays = dday.daysLeft(end, s.shipOffsetMinutes, nowMs: nowMs) ?? days;
  return (days: days, label: dday.periodStatusLabel(days, endDays));
}

/// 위젯 버튼·앱의 +/- 조정: 현재 오프셋 + [deltaMinutes] 를 범위·30분 단위로
OffsetMinutes adjustedOffset(OffsetMinutes current, int deltaMinutes) =>
    clampOffset(current + deltaMinutes);

/// 오프셋을 바꾼 뒤 기기 시간대를 어떻게 할지
sealed class ApplyPlan {
  const ApplyPlan();
}

/// 기기 시간대는 그대로 두고 표시만 바꾼다
final class DisplayOnly extends ApplyPlan {
  const DisplayOnly(this.reason);
  final DisplayOnlyReason reason;
}

enum DisplayOnlyReason {
  /// store·iOS: 기기 시간대 제어가 없다
  noControl,

  /// crew 지만 "기기 시간대도 함께" 가 꺼져 있다
  syncOff,

  /// 30분 값 중 DST 없는 시스템 시간대가 없다 (예: UTC+1:30)
  noSystemZone,
}

/// crew: [zoneId] 를 기기에 적용한다
final class ApplyZone extends ApplyPlan {
  const ApplyZone(this.zoneId);
  final String zoneId;
}

/// 기기 시간대 적용 여부 결정 (Kotlin ShipTimeController.setOffset 의 판단을 Dart 로 옮김)
ApplyPlan planApply({
  required OffsetMinutes offsetMinutes,
  required bool syncDeviceTz,
  required bool deviceTzControl,
}) {
  if (!deviceTzControl) return const DisplayOnly(DisplayOnlyReason.noControl);
  if (!syncDeviceTz) return const DisplayOnly(DisplayOnlyReason.syncOff);
  final zone = systemZoneId(offsetMinutes);
  if (zone == null) return const DisplayOnly(DisplayOnlyReason.noSystemZone);
  return ApplyZone(zone);
}

/// 표시 전용일 때 사용자에게 보일 결과 문구 (기존 Kotlin 문구 유지)
String displayOnlyMessage(OffsetMinutes offsetMinutes, DisplayOnlyReason r) {
  final label = offsetLabel(offsetMinutes);
  return switch (r) {
    DisplayOnlyReason.noSystemZone => '선박 시간 $label (시스템 시간대 없음 – 표시 전용)',
    DisplayOnlyReason.noControl ||
    DisplayOnlyReason.syncOff =>
      '선박 시간 $label (시스템 미연동)',
  };
}
