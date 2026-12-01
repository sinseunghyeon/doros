import 'dart:convert';

import '../../../core/time/dday.dart' as dday;
import '../../watch/domain/ship_settings.dart' show kDdayTitleMaxLength;

/// 일정 종류 (스펙 `dday-add`: 세그먼트 입항 / 하선 / 기타)
enum DdayKind {
  arrival('arrival', '입항'),
  signOff('signoff', '하선'),
  other('other', '기타');

  const DdayKind(this.storageKey, this.label);
  final String storageKey;
  final String label;

  static DdayKind fromStorage(Object? key) {
    for (final k in values) {
      if (k.storageKey == key) return k;
    }
    return DdayKind.other;
  }
}

/// 일정(디데이) 하나. 날짜는 선박 시간 기준 "yyyy-MM-dd".
/// 순수 Dart — 위젯 백그라운드 isolate 에서도 쓴다.
final class DdayEntry {
  const DdayEntry({
    required this.id,
    required this.date,
    this.kind = DdayKind.other,
    this.title = '',
  });

  /// 기존 단일 디데이(`doros.dday_title`/`doros.dday_date`)에서 옮긴 항목의 id
  static const legacyId = 'legacy';

  final String id;
  final DdayKind kind;

  /// 항구 또는 이름 (최대 [kDdayTitleMaxLength]자)
  final String title;

  /// "yyyy-MM-dd"
  final String date;

  /// 화면에 보이는 이름: "부산 입항" / "하선" / "생일"
  String get displayTitle {
    final t = title.trim();
    if (kind == DdayKind.other) return t.isEmpty ? '일정' : t;
    return t.isEmpty ? kind.label : '$t ${kind.label}';
  }

  /// 위젯·기존 prefs 에 비출 제목 (최대 [kDdayTitleMaxLength]자)
  String get widgetTitle {
    final t = kind == DdayKind.other ? title.trim() : displayTitle;
    return t.length > kDdayTitleMaxLength
        ? t.substring(0, kDdayTitleMaxLength)
        : t;
  }

  /// 선박 시간 기준 남은 날 수 (형식 오류면 null)
  int? daysLeft({required int shipOffsetMinutes, required int nowMs}) =>
      dday.daysLeft(date, shipOffsetMinutes, nowMs: nowMs);

  bool get isValid => id.isNotEmpty && dday.daysLeft(date, 0, nowMs: 0) != null;

  DdayEntry copyWith(
          {String? id, DdayKind? kind, String? title, String? date}) =>
      DdayEntry(
        id: id ?? this.id,
        kind: kind ?? this.kind,
        title: title ?? this.title,
        date: date ?? this.date,
      );

  Map<String, Object> toJson() =>
      {'id': id, 'kind': kind.storageKey, 'title': title, 'date': date};

  /// 형식이 틀리면 null (저장값이 깨져도 앱은 뜬다)
  static DdayEntry? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final date = json['date'];
    final title = json['title'];
    if (id is! String || date is! String) return null;
    final e = DdayEntry(
      id: id,
      kind: DdayKind.fromStorage(json['kind']),
      title: title is String ? normalizeDdayTitle(title) : '',
      date: date.trim(),
    );
    return e.isValid ? e : null;
  }

  @override
  bool operator ==(Object other) =>
      other is DdayEntry &&
      other.id == id &&
      other.kind == kind &&
      other.title == title &&
      other.date == date;

  @override
  int get hashCode => Object.hash(id, kind, title, date);

  @override
  String toString() => 'DdayEntry($id, ${kind.storageKey}, "$title", $date)';
}

/// 제목 앞뒤 공백을 자르고 최대 길이로 자른다
String normalizeDdayTitle(String title) {
  final t = title.trim();
  return t.length > kDdayTitleMaxLength
      ? t.substring(0, kDdayTitleMaxLength)
      : t;
}

/// JSON 문자열 → 목록 (깨진 항목·중복 id 는 버린다)
List<DdayEntry> decodeDdays(String? raw) {
  if (raw == null || raw.trim().isEmpty) return const [];
  Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    return const [];
  }
  if (decoded is! List) return const [];
  final seen = <String>{};
  final out = <DdayEntry>[];
  for (final j in decoded) {
    final e = DdayEntry.fromJson(j);
    if (e != null && seen.add(e.id)) out.add(e);
  }
  return List.unmodifiable(out);
}

String encodeDdays(List<DdayEntry> entries) =>
    jsonEncode([for (final e in entries) e.toJson()]);

/// 날짜순 (같은 날은 id 순) — 일정 탭 타임라인
List<DdayEntry> sortByDate(Iterable<DdayEntry> entries) => entries.toList()
  ..sort((a, b) {
    final c = a.date.compareTo(b.date);
    return c != 0 ? c : a.id.compareTo(b.id);
  });

/// 위젯에 보일 대표 일정.
/// 1) 사용자가 고른 [pinnedId] 가 있으면 그것
/// 2) 없으면 선박 시간 기준 오늘 이후 가장 가까운 일정
/// 3) 모두 지났으면 가장 최근에 지난 일정
/// [nowMs] 를 모르면(저장소) 날짜가 가장 이른 일정.
DdayEntry? resolvePrimaryDday(
  List<DdayEntry> entries, {
  String? pinnedId,
  int? nowMs,
  int shipOffsetMinutes = 0,
}) {
  if (entries.isEmpty) return null;
  if (pinnedId != null) {
    for (final e in entries) {
      if (e.id == pinnedId) return e;
    }
  }
  final sorted = sortByDate(entries);
  if (nowMs == null) return sorted.first;
  DdayEntry? lastPast;
  for (final e in sorted) {
    final d = e.daysLeft(shipOffsetMinutes: shipOffsetMinutes, nowMs: nowMs);
    if (d == null) continue;
    if (d >= 0) return e;
    lastPast = e;
  }
  return lastPast ?? sorted.first;
}

/// 겹치지 않는 새 id ("d" + 시각 36진수, 겹치면 꼬리 번호)
String newDdayId(int nowMs, Iterable<DdayEntry> existing) {
  final ids = existing.map((e) => e.id).toSet();
  final base = 'd${nowMs.toRadixString(36)}';
  var id = base;
  var n = 1;
  while (ids.contains(id)) {
    id = '$base-${n++}';
  }
  return id;
}
