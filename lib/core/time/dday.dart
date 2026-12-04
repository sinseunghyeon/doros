const int _kMillisPerDay = 86400000;
final RegExp _kIsoDatePattern = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

/// "yyyy-MM-dd" -> 선박 시간 기준 오늘부터 목표일까지 남은 날 수.
/// 오늘 = 0, 지났으면 음수, 형식이 틀리거나 없는 날짜면 null.
int? daysLeft(String date, int offsetMinutes, {required int nowMs}) {
  final target = _epochDay(date);
  if (target == null) return null;
  final today = _floorDiv(nowMs + offsetMinutes * 60000, _kMillisPerDay);
  return target - today;
}

/// 0 -> "D-Day", 12 -> "D-12", -3 -> "D+3".
String ddayLabel(int days) {
  if (days == 0) return 'D-Day';
  if (days > 0) return 'D-$days';
  return 'D+${-days}';
}

/// 기간 일정(입출항 등)의 오늘 상태 문구.
/// [startLeft] 는 시작일까지, [endLeft] 는 마지막 날까지 남은 날 수 (하루짜리는 같은 값).
/// 시작 전 "D-3" · 첫날 "D-Day" · 머무는 중 "2일째" · 끝난 뒤 "D+1" (마지막 날 기준).
String periodStatusLabel(int startLeft, int endLeft) {
  if (endLeft < 0) return ddayLabel(endLeft);
  if (startLeft > 0) return ddayLabel(startLeft);
  if (startLeft == 0) return 'D-Day';
  return '${-startLeft + 1}일째';
}

/// 다음 선박 시간 자정 (UTC epoch ms).
int nextMidnightMs(int offsetMinutes, {required int nowMs}) {
  final off = offsetMinutes * 60000;
  return (_floorDiv(nowMs + off, _kMillisPerDay) + 1) * _kMillisPerDay - off;
}

int? _epochDay(String date) {
  final match = _kIsoDatePattern.firstMatch(date.trim());
  if (match == null) return null;
  final y = int.parse(match.group(1)!);
  final mo = int.parse(match.group(2)!);
  final d = int.parse(match.group(3)!);
  if (mo < 1 || mo > 12 || d < 1 || d > 31) return null;
  final dt = DateTime.utc(y, mo, d);
  if (dt.year != y || dt.month != mo || dt.day != d) return null;
  return _floorDiv(dt.millisecondsSinceEpoch, _kMillisPerDay);
}

int _floorDiv(int a, int b) {
  final q = a ~/ b;
  final r = a.remainder(b);
  if (r != 0 && (a < 0) != (b < 0)) {
    return q - 1;
  }
  return q;
}
