import 'dart:convert';

import '../time/dday.dart' as dday;
import '../time/zones.dart';

/// 위젯 스냅샷 스키마 버전 (04-platform.md §4)
const int kWidgetSnapshotVersion = 1;

/// 앞으로 미리 만들어 두는 디데이 라벨 수 (네이티브가 Dart 없이 자정을 넘긴다)
const int kWidgetDdaySlotDays = 7;

const int _kMillisPerDay = 86400000;

/// `home_widget` 저장소 키 (네이티브 ShipTimeWidget.kt 와 같은 이름)
abstract final class WidgetKeys {
  static const version = 'v';
  static const offsetLabel = 'offset_label';
  static const clockZone = 'clock_zone';
  static const header = 'header';
  static const statusMatch = 'status_match';
  static const statusMismatch = 'status_mismatch';
  static const opacity = 'opacity';
  static const ddaySlots = 'dday_slots';
  static const people = 'people';

  static const all = [
    version,
    offsetLabel,
    clockZone,
    header,
    statusMatch,
    statusMismatch,
    opacity,
    ddaySlots,
    people,
  ];
}

/// [fromEpochMs] 부터 보일 디데이 라벨 ("D-11 부산")
final class WidgetDdaySlot {
  const WidgetDdaySlot({required this.fromEpochMs, required this.label});

  final int fromEpochMs;
  final String label;

  Map<String, Object> toJson() => {'from': fromEpochMs, 'label': label};

  @override
  bool operator ==(Object other) =>
      other is WidgetDdaySlot &&
      other.fromEpochMs == fromEpochMs &&
      other.label == label;

  @override
  int get hashCode => Object.hash(fromEpochMs, label);

  @override
  String toString() => 'WidgetDdaySlot($fromEpochMs, $label)';
}

/// 가족 위젯 한 줄 (1.5단계 이후. 지금은 항상 빈 목록)
final class WidgetPersonLine {
  const WidgetPersonLine(
      {required this.name, required this.label, this.status});

  final String name;
  final String label;

  /// watch | rest | available | null
  final String? status;

  Map<String, Object?> toJson() =>
      {'name': name, 'label': label, 'status': status};
}

/// 위젯 상태 줄 힌트. Dart 가 적용 중·대기·실패를 위젯에 바로 보이고 싶을 때
enum WidgetApplyHint { none, pending, waiting, failed }

/// 네이티브 위젯이 "그리기만" 하는 값 (04-platform.md §4).
/// 네이티브 판단은 두 가지뿐: 지금 시각의 [ddaySlots] 고르기, 기기 오프셋과 [clockZoneId] 비교.
final class WidgetSnapshot {
  const WidgetSnapshot({
    this.version = kWidgetSnapshotVersion,
    required this.offsetLabel,
    required this.clockZoneId,
    required this.header,
    required this.statusWhenMatch,
    required this.statusWhenMismatch,
    required this.widgetOpacity,
    this.ddaySlots = const [],
    this.people = const [],
  });

  final int version;
  final String offsetLabel;

  /// TextClock timeZone (예: Etc/GMT-9, GMT+01:30)
  final String clockZoneId;

  /// "D-12 부산" 또는 "SHIP TIME" ([ddaySlots] 가 없거나 아직 첫 칸 전일 때)
  final String header;
  final String statusWhenMatch;
  final String statusWhenMismatch;

  /// 0..100
  final int widgetOpacity;

  /// 최대 [kWidgetDdaySlotDays] 개, fromEpochMs 오름차순
  final List<WidgetDdaySlot> ddaySlots;
  final List<WidgetPersonLine> people;

  String get ddaySlotsJson =>
      jsonEncode([for (final s in ddaySlots) s.toJson()]);

  String get peopleJson => jsonEncode([for (final p in people) p.toJson()]);

  /// `HomeWidget.saveWidgetData` 로 저장할 키-값 (int·String 만)
  Map<String, Object> toWidgetData() => {
        WidgetKeys.version: version,
        WidgetKeys.offsetLabel: offsetLabel,
        WidgetKeys.clockZone: clockZoneId,
        WidgetKeys.header: header,
        WidgetKeys.statusMatch: statusWhenMatch,
        WidgetKeys.statusMismatch: statusWhenMismatch,
        WidgetKeys.opacity: widgetOpacity,
        WidgetKeys.ddaySlots: ddaySlotsJson,
        WidgetKeys.people: peopleJson,
      };

  /// 네이티브와 같은 규칙으로 [nowMs] 에 보일 머리글 (테스트·미리보기용)
  String headerAt(int nowMs) {
    String h = header;
    for (final s in ddaySlots) {
      if (s.fromEpochMs <= nowMs) {
        h = s.label;
      } else {
        break;
      }
    }
    return h;
  }

  /// 네이티브와 같은 규칙으로 기기 오프셋이 [deviceOffsetMinutes] 일 때의 상태 문구
  String statusFor(
          {required int deviceOffsetMinutes,
          required int clockOffsetMinutes}) =>
      deviceOffsetMinutes == clockOffsetMinutes
          ? statusWhenMatch
          : statusWhenMismatch;

  @override
  String toString() => 'WidgetSnapshot(${toWidgetData()})';
}

/// 디데이 없을 때 위젯 머리글
const String kWidgetDefaultHeader = 'SHIP TIME';

/// 디데이 머리글: "D-12 부산" (제목이 없으면 "D-12")
String ddayHeader(int days, String title) =>
    [dday.ddayLabel(days), title.trim()].where((s) => s.isNotEmpty).join(' ');

/// 기간 일정 머리글: 시작 전 "D-3 부산" · 첫날 "D-Day 부산" · 머무는 중 "부산 2일째" · 끝난 뒤 "D+1 부산".
/// 하루짜리([startLeft] == [endLeft])는 [ddayHeader] 와 같다.
String ddayPeriodHeader(
    {required int startLeft, required int endLeft, required String title}) {
  final label = dday.periodStatusLabel(startLeft, endLeft);
  final t = title.trim();
  if (t.isEmpty) return label;
  final staying = startLeft < 0 && endLeft >= 0;
  return staying ? '$t $label' : '$label $t';
}

/// 선박 날짜 하루가 시작하는 시각 (UTC epoch ms)
int shipDayStartMs(OffsetMinutes offsetMinutes, int nowMs) {
  final off = offsetMinutes * 60000;
  final local = nowMs + off;
  // Dart 의 % 는 양수 제수에 대해 항상 0 이상 → 내림 나눗셈과 같다
  return local - local % _kMillisPerDay - off;
}

/// 위젯이 Dart 없이 자정을 넘길 수 있도록 오늘부터 [days] 일 치 디데이 라벨을 만든다.
/// 첫 칸의 from 은 오늘 선박 자정(≤ now). 날짜 형식이 틀리면 빈 목록.
List<WidgetDdaySlot> precomputeDdaySlots({
  required String date,
  String endDate = '',
  required String title,
  required OffsetMinutes shipOffset,
  required int nowMs,
  int days = kWidgetDdaySlotDays,
}) {
  if (date.trim().isEmpty) return const [];
  final end = endDate.trim().isEmpty ? date : endDate;
  final start = shipDayStartMs(shipOffset, nowMs);
  final out = <WidgetDdaySlot>[];
  for (var i = 0; i < days; i++) {
    final from = start + i * _kMillisPerDay;
    final left = dday.daysLeft(date, shipOffset, nowMs: from);
    final endLeft = dday.daysLeft(end, shipOffset, nowMs: from);
    if (left == null || endLeft == null) return const [];
    out.add(WidgetDdaySlot(
        fromEpochMs: from,
        label:
            ddayPeriodHeader(startLeft: left, endLeft: endLeft, title: title)));
  }
  return List.unmodifiable(out);
}

/// 상태 문구 두 개 (일치 / 불일치)
({String match, String mismatch}) widgetStatusTexts({
  required OffsetMinutes shipOffset,
  required bool deviceTzControl,
  required bool syncDeviceTz,
  WidgetApplyHint hint = WidgetApplyHint.none,
}) {
  if (!deviceTzControl) {
    return (match: '기기 시계와 같음', mismatch: '기기 시계와 다름');
  }
  if (!syncDeviceTz || systemZoneId(shipOffset) == null) {
    return (match: '표시 전용', mismatch: '표시 전용');
  }
  return switch (hint) {
    WidgetApplyHint.pending => (match: '적용 중…', mismatch: '적용 중…'),
    WidgetApplyHint.waiting => (match: '시스템 연동', mismatch: '적용 대기'),
    WidgetApplyHint.failed => (match: '시스템 연동', mismatch: '적용 실패'),
    WidgetApplyHint.none => (match: '시스템 연동', mismatch: '기기 시계와 다름'),
  };
}

/// 도메인이 "그릴 값"을 만든다. 네이티브는 그리기만 한다.
WidgetSnapshot buildWidgetSnapshot({
  required OffsetMinutes shipOffset,
  required int widgetOpacity,
  required bool deviceTzControl,
  required bool syncDeviceTz,
  required int nowMs,
  String ddayTitle = '',
  String ddayDate = '',
  String ddayEndDate = '',
  WidgetApplyHint hint = WidgetApplyHint.none,
  List<WidgetPersonLine> people = const [],
}) {
  final o = clampOffset(shipOffset);
  final slots = precomputeDdaySlots(
      date: ddayDate,
      endDate: ddayEndDate,
      title: ddayTitle,
      shipOffset: o,
      nowMs: nowMs);
  final status = widgetStatusTexts(
      shipOffset: o,
      deviceTzControl: deviceTzControl,
      syncDeviceTz: syncDeviceTz,
      hint: hint);
  return WidgetSnapshot(
    offsetLabel: offsetLabel(o),
    clockZoneId: displayZoneId(o),
    header: slots.isEmpty ? kWidgetDefaultHeader : slots.first.label,
    statusWhenMatch: status.match,
    statusWhenMismatch: status.mismatch,
    widgetOpacity: widgetOpacity.clamp(0, 100),
    ddaySlots: slots,
    people: people,
  );
}
