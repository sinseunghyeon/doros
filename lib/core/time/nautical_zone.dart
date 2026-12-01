/// 해상 시간대(nautical time zone) 계산. 순수 Dart — 위치 권한·플랫폼과 무관하다.
///
/// 규칙 (decisions.md 「새 기능 1」):
/// - 구역 = round(경도 / 15). 각 구역은 중앙 자오선 ±7.5° 띠다.
///   0 구역은 서경 7.5° ~ 동경 7.5°, +1 은 동경 7.5° ~ 22.5° …
/// - 경계(정확히 ±7.5°, ±22.5° …)는 0 에서 먼 쪽 구역으로 보낸다 (반올림: 0 에서 멀어지는 방향).
///   그래서 결과가 경도 0° 기준으로 대칭이다: f(−x) == −f(x).
/// - 날짜변경선: 12 구역은 반으로 나뉜다. 동경 172.5° ~ 180° 는 UTC+12,
///   서경 172.5° ~ 180° 는 UTC−12. 정확히 180°(= −180°)는 UTC+12 로 본다.
/// - 결과는 **UTC 오프셋**(동쪽이 +)이다. 항해에서 쓰는 ZD(zone description)는 부호가 반대(동경이 −)라서
///   [zoneDescription] 으로 따로 준다.
///
/// 해상 시간대는 정시(1시간)뿐이다. 영해·항구 근처에서는 그 나라 시간을 쓰므로 앱은 "추천"만 한다.
library;

/// [longitude] (도, 동경 +)를 −180 초과 ~ 180 이하로 접는다. 유한한 값이 아니면 [ArgumentError].
double normalizeLongitude(double longitude) {
  if (!longitude.isFinite) {
    throw ArgumentError.value(longitude, 'longitude', '유한한 경도가 아니에요');
  }
  var l = longitude % 360; // 0 ≤ l < 360
  if (l > 180) l -= 360; // −180 < l ≤ 180
  return l;
}

/// 경도로 해상 시간대의 UTC 오프셋(시간, −12…+12)을 구한다.
int nauticalZoneOffsetHours(double longitude) {
  final l = normalizeLongitude(longitude);
  if (l == 180) return 12;
  // 0 에서 멀어지는 반올림 (Dart 의 round() 가 이 방식이다: 0.5 → 1, −0.5 → −1)
  final z = (l / 15).round();
  // ±180 바로 안쪽은 round 결과가 ±12 이므로 범위를 넘지 않는다. 안전하게 고정.
  return z.clamp(-12, 12);
}

/// 같은 값을 분으로 (앱의 `OffsetMinutes` 와 맞춤)
int nauticalZoneOffsetMinutes(double longitude) =>
    nauticalZoneOffsetHours(longitude) * 60;

/// 항해의 ZD (zone description) = UTC − 지방 시각 = −UTC 오프셋. 동경이 −, 서경이 +.
int zoneDescription(double longitude) => -nauticalZoneOffsetHours(longitude);

/// 군용·항해용 구역 문자. Z = 0, 동쪽 +1…+12 = A…M (J 없음), 서쪽 −1…−12 = N…Y.
String nauticalZoneLetter(int offsetHours) {
  if (offsetHours < -12 || offsetHours > 12) {
    throw RangeError.range(offsetHours, -12, 12, 'offsetHours');
  }
  if (offsetHours == 0) return 'Z';
  if (offsetHours > 0) {
    const east = 'ABCDEFGHIKLM'; // J 는 쓰지 않는다
    return east[offsetHours - 1];
  }
  const west = 'NOPQRSTUVWXY';
  return west[-offsetHours - 1];
}

/// 화면용 경도 표기: "동경 131°02′", "서경 5°30′", 0° 는 "경도 0°00′".
/// 분은 버림(반올림하면 60′ 가 나올 수 있어서). 좌표는 화면에만 쓰고 저장·로그하지 않는다.
String formatLongitudeKo(double longitude) {
  final l = normalizeLongitude(longitude);
  final a = l.abs();
  var deg = a.floor();
  var min = ((a - deg) * 60).floor();
  if (min >= 60) {
    deg += 1;
    min -= 60;
  }
  final m = min.toString().padLeft(2, '0');
  if (l == 0) return '경도 0°00′';
  if (l == 180) return '경도 180°00′';
  final hemi = l > 0 ? '동경' : '서경';
  return '$hemi $deg°$m′';
}
