import 'dst_free_cities.dart';

export 'dst_free_cities.dart' show DstFreeCity, kDstFreeCities, dstFreeCityFor;

typedef OffsetMinutes = int;

const int kMinOffsetMinutes = -12 * 60; // -720
const int kMaxOffsetMinutes = 14 * 60; // 840
const int kOffsetStepMinutes = 30;

/// 30분 오프셋 중 DST 없이 고정된 tzdata 시간대 (2026 기준).
const Map<OffsetMinutes, String> kHalfHourZones = {
  -570: 'Pacific/Marquesas',
  210: 'Asia/Tehran',
  270: 'Asia/Kabul',
  330: 'Asia/Kolkata',
  390: 'Asia/Yangon',
  570: 'Australia/Darwin',
};

/// 범위 안으로 자르고 30분 단위로 반올림한다.
OffsetMinutes clampOffset(int minutes) {
  final c = minutes.clamp(kMinOffsetMinutes, kMaxOffsetMinutes);
  return _floorDiv(c + kOffsetStepMinutes ~/ 2, kOffsetStepMinutes) *
      kOffsetStepMinutes;
}

/// "UTC+9" / "UTC+9:30" / "UTC-3" / "UTC-0:30".
String offsetLabel(OffsetMinutes minutes) {
  final sign = minutes < 0 ? '-' : '+';
  final a = minutes.abs();
  if (a % 60 == 0) {
    return 'UTC$sign${a ~/ 60}';
  }
  final rem = (a % 60).toString().padLeft(2, '0');
  return 'UTC$sign${a ~/ 60}:$rem';
}

/// 시스템에 적용할 시간대 ID. 없으면 null (표시 전용).
/// 정시: POSIX 부호 반대. UTC+9 -> "Etc/GMT-9", UTC-5 -> "Etc/GMT+5", 0 -> "Etc/GMT".
/// 30분: DST 없이 고정된 표만 사용.
String? systemZoneId(OffsetMinutes minutes) {
  if (minutes % 60 != 0) {
    return kHalfHourZones[minutes];
  }
  final h = minutes ~/ 60;
  if (h == 0) return 'Etc/GMT';
  if (h > 0) return 'Etc/GMT-$h';
  return 'Etc/GMT+${-h}';
}

/// 위젯 TextClock 표시용. systemZoneId가 없으면 "GMT+01:30" 형식.
String displayZoneId(OffsetMinutes minutes) {
  final id = systemZoneId(minutes);
  if (id != null) return id;
  final a = minutes.abs();
  final sign = minutes < 0 ? '-' : '+';
  final hh = (a ~/ 60).toString().padLeft(2, '0');
  final mm = (a % 60).toString().padLeft(2, '0');
  return 'GMT$sign$hh:$mm';
}

int _floorDiv(int a, int b) {
  final q = a ~/ b;
  final r = a.remainder(b);
  if (r != 0 && (a < 0) != (b < 0)) {
    return q - 1;
  }
  return q;
}

// ───────────────────────── 대표 도시 ─────────────────────────

/// 오프셋 → 설정 앱에서 고르기 쉬운, DST 없는 대표 도시 이름 (한국어).
/// 예: +540 → "서울", +480 → "싱가포르", -300 → "보고타".
/// 설정 앱에서 고를 도시가 없으면 null (UTC−12, 세계에서 쓰지 않는 30분 값 — 앱에서만 표시).
/// 전체 표(IANA id·영문·병기 도시)는 `dst_free_cities.dart` 의 [kDstFreeCities].
String? representativeCity(OffsetMinutes minutes) {
  final c = dstFreeCityFor(minutes);
  return c != null && c.pickableInSettings ? c.nameKo : null;
}

// ───────────────────────── 시간대 선택 ─────────────────────────

/// IANA id 의 현재 오프셋을 알려 주는 함수 (data/platform 경계에서 주입).
/// 모르면 null.
typedef ZoneOffsetResolver = OffsetMinutes? Function(
    String zoneId, DateTime utcNow);

/// 해상(UTC 오프셋)과 육지(IANA) 시간대를 한 타입으로 다룬다.
sealed class TimeZoneChoice {
  const TimeZoneChoice();

  /// [utcNow] 시점의 UTC 오프셋 (분).
  /// [IanaTimeZone] 은 고정 오프셋 id(Etc/GMT±N, 30분 표) 외에는 [resolve] 가 필요하다.
  OffsetMinutes offsetAt(DateTime utcNow, {ZoneOffsetResolver? resolve});

  String get label;

  /// 서버 직렬화: `{kind: 'offset' | 'iana', value: 분 | id}` (좌표 없음)
  Map<String, Object> toJson();

  /// [toJson] 의 역. 형식이 틀리면 null.
  static TimeZoneChoice? fromJson(Map<String, Object?> json) {
    final kind = json['kind'];
    final value = json['value'];
    if (kind == 'offset' && value is int) return ShipOffsetZone(value);
    if (kind == 'iana' && value is String && value.isNotEmpty) {
      return IanaTimeZone(value);
    }
    return null;
  }
}

/// 선박: UTC 오프셋 (DST 없음). 값은 항상 [clampOffset] 을 거친다.
final class ShipOffsetZone extends TimeZoneChoice {
  ShipOffsetZone(OffsetMinutes minutes) : offsetMinutes = clampOffset(minutes);

  final OffsetMinutes offsetMinutes;

  @override
  OffsetMinutes offsetAt(DateTime utcNow, {ZoneOffsetResolver? resolve}) =>
      offsetMinutes;

  @override
  String get label => offsetLabel(offsetMinutes);

  @override
  Map<String, Object> toJson() => {'kind': 'offset', 'value': offsetMinutes};

  @override
  bool operator ==(Object other) =>
      other is ShipOffsetZone && other.offsetMinutes == offsetMinutes;

  @override
  int get hashCode => Object.hash('offset', offsetMinutes);

  @override
  String toString() => 'ShipOffsetZone($label)';
}

/// 육지: IANA id (예: America/Los_Angeles).
final class IanaTimeZone extends TimeZoneChoice {
  IanaTimeZone(this.id) : assert(id.isNotEmpty, 'IANA id 가 비어 있음');

  final String id;

  static final RegExp _etcGmt = RegExp(r'^Etc/GMT(?:([+-])(\d{1,2}))?$');

  /// tz 데이터 없이 알 수 있는 고정 오프셋 (Etc/GMT±N, [kHalfHourZones]). 아니면 null.
  OffsetMinutes? get fixedOffset {
    final m = _etcGmt.firstMatch(id);
    if (m != null) {
      if (m.group(1) == null) return 0;
      final h = int.parse(m.group(2)!);
      // POSIX 부호 반대: Etc/GMT-9 = UTC+9
      return m.group(1) == '-' ? h * 60 : -h * 60;
    }
    for (final e in kHalfHourZones.entries) {
      if (e.value == id) return e.key;
    }
    return null;
  }

  @override
  OffsetMinutes offsetAt(DateTime utcNow, {ZoneOffsetResolver? resolve}) {
    final fixed = fixedOffset;
    if (fixed != null) return fixed;
    final r = resolve?.call(id, utcNow);
    if (r == null) {
      throw StateError('$id 의 오프셋을 알 수 없음 (ZoneOffsetResolver 필요)');
    }
    return r;
  }

  @override
  String get label => id;

  @override
  Map<String, Object> toJson() => {'kind': 'iana', 'value': id};

  @override
  bool operator ==(Object other) => other is IanaTimeZone && other.id == id;

  @override
  int get hashCode => Object.hash('iana', id);

  @override
  String toString() => 'IanaTimeZone($id)';
}
