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
