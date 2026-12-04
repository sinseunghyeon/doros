import 'dart:convert';

import '../../../core/time/dday.dart' as dday;
import '../../watch/domain/ship_settings.dart'
    show kDdayCountryMaxLength, kDdayTitleMaxLength;

/// 일정 종류 (스펙 `dday-add`: 세그먼트 입출항 / 하선 / 기타).
/// [storageKey] 는 저장값이라 이름이 바뀌어도(입항 → 입출항) 그대로 둔다.
enum DdayKind {
  arrival('arrival', '입출항'),
  signOff('signoff', '하선'),
  other('other', '기타');

  const DdayKind(this.storageKey, this.label);
  final String storageKey;
  final String label;

  /// 포트·나라를 받는 종류 (기타는 이름만)
  bool get hasPlace => this != DdayKind.other;

  /// 며칠부터 며칠까지 기간으로 받는 종류
  bool get hasPeriod => this == DdayKind.arrival;

  static DdayKind fromStorage(Object? key) {
    for (final k in values) {
      if (k.storageKey == key) return k;
    }
    return DdayKind.other;
  }
}

/// 일정(디데이) 하나. 날짜는 선박 시간 기준 "yyyy-MM-dd".
/// 입출항은 기간이다: [date] 가 시작일, [endDate] 가 마지막 날 (비면 하루짜리).
/// 순수 Dart — 위젯 백그라운드 isolate 에서도 쓴다.
final class DdayEntry {
  const DdayEntry({
    required this.id,
    required this.date,
    this.endDate = '',
    this.kind = DdayKind.other,
    this.title = '',
    this.country = '',
  });

  /// 기존 단일 디데이(`doros.dday_title`/`doros.dday_date`)에서 옮긴 항목의 id
  static const legacyId = 'legacy';

  final String id;
  final DdayKind kind;

  /// 포트 또는 이름 (최대 [kDdayTitleMaxLength]자). 위젯에는 이것만 나간다.
  final String title;

  /// 나라 (최대 [kDdayCountryMaxLength]자). 앱 안과 공유할 때만 쓴다. 기타 종류는 쓰지 않는다.
  final String country;

  /// 시작일 "yyyy-MM-dd"
  final String date;

  /// 마지막 날 "yyyy-MM-dd". '' 이면 [date] 하루짜리.
  final String endDate;

  /// 마지막 날 (하루짜리면 [date])
  String get end => endDate.trim().isEmpty ? date : endDate.trim();

  /// 하루가 넘는 기간인가
  bool get isPeriod => end != date;

  /// 앱에서 보이는 나라 (기타는 항상 '')
  String get shownCountry => kind.hasPlace ? country.trim() : '';

  /// 화면에 보이는 이름: "부산 입출항" / "하선" / "생일"
  String get displayTitle {
    final t = title.trim();
    if (kind == DdayKind.other) return t.isEmpty ? '일정' : t;
    return t.isEmpty ? kind.label : '$t ${kind.label}';
  }

  /// 포트와 나라: "부산, 대한민국" (없는 쪽은 뺀다)
  String get locationText =>
      [title.trim(), shownCountry].where((s) => s.isNotEmpty).join(', ');

  /// 기간 문구: 하루짜리 "12/5", 기간 "12/5 – 12/9" (해가 다르면 연도를 붙인다)
  String get periodText => formatDdayPeriod(date, end);

  /// 위젯·기존 prefs 에 비출 제목 (최대 [kDdayTitleMaxLength]자).
  /// 입출항은 포트만 (나라·종류는 위젯에 안 나간다), 하선은 "부산 하선", 기타는 이름.
  String get widgetTitle {
    final t = switch (kind) {
      DdayKind.arrival => title.trim().isEmpty ? kind.label : title.trim(),
      DdayKind.signOff => displayTitle,
      DdayKind.other => title.trim(),
    };
    return t.length > kDdayTitleMaxLength
        ? t.substring(0, kDdayTitleMaxLength)
        : t;
  }

  /// 가족·친구에게 공유할 때의 이름: 나라까지 붙인다 — "부산(대한민국) 입출항"
  String get shareTitle {
    if (kind == DdayKind.other) return displayTitle;
    final t = title.trim();
    final c = shownCountry;
    final place = t.isEmpty ? '' : (c.isEmpty ? t : '$t($c)');
    return place.isEmpty ? kind.label : '$place ${kind.label}';
  }

  /// 공유 문구: "부산(대한민국) 입출항 · 12/5 – 12/9"
  String get shareText => '$shareTitle · $periodText';

  /// 시작일까지 남은 날 수 (형식 오류면 null)
  int? daysLeft({required int shipOffsetMinutes, required int nowMs}) =>
      dday.daysLeft(date, shipOffsetMinutes, nowMs: nowMs);

  /// 마지막 날까지 남은 날 수 (형식 오류면 null)
  int? endDaysLeft({required int shipOffsetMinutes, required int nowMs}) =>
      dday.daysLeft(end, shipOffsetMinutes, nowMs: nowMs);

  /// 끝났는가 (마지막 날이 지남)
  bool isOver({required int shipOffsetMinutes, required int nowMs}) {
    final e = endDaysLeft(shipOffsetMinutes: shipOffsetMinutes, nowMs: nowMs);
    return e != null && e < 0;
  }

  /// 오늘 상태: "D-3" · "D-Day" · "2일째" · "D+1" (형식 오류면 null)
  String? statusLabel({required int shipOffsetMinutes, required int nowMs}) {
    final s = daysLeft(shipOffsetMinutes: shipOffsetMinutes, nowMs: nowMs);
    final e = endDaysLeft(shipOffsetMinutes: shipOffsetMinutes, nowMs: nowMs);
    if (s == null || e == null) return null;
    return dday.periodStatusLabel(s, e);
  }

  bool get isValid =>
      id.isNotEmpty &&
      dday.daysLeft(date, 0, nowMs: 0) != null &&
      dday.daysLeft(end, 0, nowMs: 0) != null &&
      end.compareTo(date) >= 0;

  /// 저장 전에 다듬는다: 이름·나라 길이, 공백, 하루짜리는 [endDate] 비우기, 기타는 나라 비우기
  DdayEntry normalized() => DdayEntry(
        id: id,
        kind: kind,
        title: normalizeDdayTitle(title),
        country: kind.hasPlace ? normalizeDdayCountry(country) : '',
        date: date.trim(),
        endDate: isPeriod ? end : '',
      );

  DdayEntry copyWith({
    String? id,
    DdayKind? kind,
    String? title,
    String? country,
    String? date,
    String? endDate,
  }) =>
      DdayEntry(
        id: id ?? this.id,
        kind: kind ?? this.kind,
        title: title ?? this.title,
        country: country ?? this.country,
        date: date ?? this.date,
        endDate: endDate ?? this.endDate,
      );

  /// 옛 저장값과 같은 키(id·kind·title·date)에 `country`·`end` 를 값이 있을 때만 더한다
  /// → 옛 앱이 새 저장값을 읽어도 시작일 하루짜리로 보인다.
  Map<String, Object> toJson() => {
        'id': id,
        'kind': kind.storageKey,
        'title': title,
        'date': date,
        if (country.trim().isNotEmpty) 'country': country,
        if (isPeriod) 'end': end,
      };

  /// 형식이 틀리면 null (저장값이 깨져도 앱은 뜬다).
  /// `country`·`end` 가 없는 옛 항목은 나라 없음 · 시작일=마지막 날로 읽는다.
  /// 마지막 날이 깨졌거나 시작일보다 앞이면 하루짜리로 읽는다.
  static DdayEntry? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final date = json['date'];
    final title = json['title'];
    final country = json['country'];
    final end = json['end'];
    if (id is! String || date is! String) return null;
    final start = date.trim();
    var endDate = end is String ? end.trim() : '';
    if (endDate.isNotEmpty &&
        (dday.daysLeft(endDate, 0, nowMs: 0) == null ||
            endDate.compareTo(start) <= 0)) {
      endDate = '';
    }
    final e = DdayEntry(
      id: id,
      kind: DdayKind.fromStorage(json['kind']),
      title: title is String ? normalizeDdayTitle(title) : '',
      country: country is String ? normalizeDdayCountry(country) : '',
      date: start,
      endDate: endDate,
    );
    return e.isValid ? e : null;
  }

  @override
  bool operator ==(Object other) =>
      other is DdayEntry &&
      other.id == id &&
      other.kind == kind &&
      other.title == title &&
      other.country == country &&
      other.date == date &&
      other.end == end;

  @override
  int get hashCode => Object.hash(id, kind, title, country, date, end);

  @override
  String toString() =>
      'DdayEntry($id, ${kind.storageKey}, "$title", "$country", $date~$end)';
}

/// 제목 앞뒤 공백을 자르고 최대 길이로 자른다
String normalizeDdayTitle(String title) {
  final t = title.trim();
  return t.length > kDdayTitleMaxLength
      ? t.substring(0, kDdayTitleMaxLength)
      : t;
}

/// 나라 이름 앞뒤 공백을 자르고 최대 길이로 자른다
String normalizeDdayCountry(String country) {
  final t = country.trim();
  return t.length > kDdayCountryMaxLength
      ? t.substring(0, kDdayCountryMaxLength)
      : t;
}

/// 기간 문구: 하루짜리 "12/5", 기간 "12/5 – 12/9".
/// 시작·마지막 해가 다르면 "2026/12/30 – 2027/1/2". 형식이 틀리면 시작일 그대로.
String formatDdayPeriod(String start, String end) {
  final s = DateTime.tryParse(start);
  final e = DateTime.tryParse(end);
  if (s == null) return start;
  String md(DateTime d) => '${d.month}/${d.day}';
  if (e == null || end == start) return md(s);
  if (s.year == e.year) return '${md(s)} – ${md(e)}';
  return '${s.year}/${md(s)} – ${e.year}/${md(e)}';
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

/// 시작일순 (같으면 마지막 날, 그다음 id 순) — 일정 탭 타임라인
List<DdayEntry> sortByDate(Iterable<DdayEntry> entries) => entries.toList()
  ..sort((a, b) {
    var c = a.date.compareTo(b.date);
    if (c == 0) c = a.end.compareTo(b.end);
    return c != 0 ? c : a.id.compareTo(b.id);
  });

/// 위젯에 보일 대표 일정.
/// 1) 사용자가 고른 [pinnedId] 가 있으면 그것
/// 2) 없으면 선박 시간 기준 아직 끝나지 않은(머무는 중 포함) 가장 이른 일정
/// 3) 모두 끝났으면 가장 최근에 끝난 일정
/// [nowMs] 를 모르면(저장소) 시작일이 가장 이른 일정.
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
    final d = e.endDaysLeft(shipOffsetMinutes: shipOffsetMinutes, nowMs: nowMs);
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
