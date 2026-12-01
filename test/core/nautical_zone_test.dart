import 'package:doros/core/time/nautical_zone.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('normalizeLongitude', () {
    test('범위 안은 그대로', () {
      for (final l in [-179.9, -90.0, 0.0, 45.5, 179.999, 180.0]) {
        expect(normalizeLongitude(l), closeTo(l, 1e-9), reason: '$l');
      }
    });
    test('−180 은 180 으로, 360 바퀴는 접는다', () {
      expect(normalizeLongitude(-180), 180);
      expect(normalizeLongitude(360), 0);
      expect(normalizeLongitude(540), 180);
      expect(normalizeLongitude(-540), 180);
      expect(normalizeLongitude(190), closeTo(-170, 1e-9));
      expect(normalizeLongitude(-190), closeTo(170, 1e-9));
      expect(normalizeLongitude(725), closeTo(5, 1e-9));
    });
    test('NaN·무한대는 거부', () {
      expect(() => normalizeLongitude(double.nan), throwsArgumentError);
      expect(() => normalizeLongitude(double.infinity), throwsArgumentError);
      expect(() => nauticalZoneOffsetHours(double.negativeInfinity),
          throwsArgumentError);
    });
  });

  group('nauticalZoneOffsetHours', () {
    test('중앙 자오선은 정확히 그 구역', () {
      for (var z = -11; z <= 12; z++) {
        expect(nauticalZoneOffsetHours(z * 15.0), z, reason: '${z * 15}°');
      }
      expect(nauticalZoneOffsetHours(-180), 12, reason: '−180° = 180°');
    });

    test('0 구역은 서경 7.5° 초과 ~ 동경 7.5° 미만', () {
      expect(nauticalZoneOffsetHours(0), 0);
      expect(nauticalZoneOffsetHours(7.49), 0);
      expect(nauticalZoneOffsetHours(-7.49), 0);
      expect(nauticalZoneOffsetHours(7.5), 1, reason: '경계는 0 에서 먼 쪽');
      expect(nauticalZoneOffsetHours(-7.5), -1);
      expect(nauticalZoneOffsetHours(7.51), 1);
      expect(nauticalZoneOffsetHours(-7.51), -1);
    });

    test('모든 경계 7.5 + 15k 에서 바깥 구역으로 넘어간다', () {
      for (var k = 0; k < 12; k++) {
        final b = 7.5 + 15 * k; // 7.5 … 172.5
        expect(nauticalZoneOffsetHours(b - 1e-6), k, reason: '$b− (동)');
        expect(nauticalZoneOffsetHours(b), k + 1, reason: '$b (동)');
        expect(nauticalZoneOffsetHours(-b + 1e-6), -k, reason: '−$b+ (서)');
        expect(nauticalZoneOffsetHours(-b), -(k + 1), reason: '−$b (서)');
      }
    });

    test('날짜변경선: 12 구역의 동쪽 반은 +12, 서쪽 반은 −12', () {
      expect(nauticalZoneOffsetHours(172.4), 11);
      expect(nauticalZoneOffsetHours(172.5), 12);
      expect(nauticalZoneOffsetHours(175), 12);
      expect(nauticalZoneOffsetHours(179.9999), 12);
      expect(nauticalZoneOffsetHours(180), 12);
      expect(nauticalZoneOffsetHours(-179.9999), -12);
      expect(nauticalZoneOffsetHours(-175), -12);
      expect(nauticalZoneOffsetHours(-172.5), -12);
      expect(nauticalZoneOffsetHours(-172.4), -11);
      // 한 바퀴 넘은 값도 같은 결과
      expect(nauticalZoneOffsetHours(185), -12, reason: '185° = 서경 175°');
      expect(nauticalZoneOffsetHours(-185), 12, reason: '−185° = 동경 175°');
    });

    test('대칭: f(−x) == −f(x) (날짜변경선 ±180 제외)', () {
      for (var x = 0.0; x < 180; x += 0.37) {
        expect(nauticalZoneOffsetHours(-x), -nauticalZoneOffsetHours(x),
            reason: '$x');
      }
    });

    test('단조 증가이고 범위는 −12…+12', () {
      var prev = nauticalZoneOffsetHours(-179.99);
      for (var x = -179.99; x <= 180; x += 0.05) {
        final z = nauticalZoneOffsetHours(x);
        expect(z, inInclusiveRange(-12, 12));
        expect(z >= prev, isTrue, reason: '$x');
        prev = z;
      }
    });

    test('실제 바다 예시', () {
      expect(nauticalZoneOffsetHours(131.0333), 9,
          reason: '동해 남쪽 (목업 동경 131°02′)');
      expect(nauticalZoneOffsetHours(103.8), 7,
          reason: '싱가포르 해협 → 해상 +7 (육지는 +8)');
      expect(nauticalZoneOffsetHours(126.9), 8, reason: '서해 → 해상 +8 (서울은 +9)');
      expect(nauticalZoneOffsetHours(-74.0), -5, reason: '뉴욕 앞바다');
      expect(nauticalZoneOffsetHours(-157.8), -11, reason: '하와이 근처 → 해상 −11');
      expect(nauticalZoneOffsetHours(-0.1), 0, reason: '그리니치 서쪽');
      expect(nauticalZoneOffsetHours(55.3), 4, reason: '아라비아해 서쪽');
    });

    test('분 단위·ZD 는 같은 값에서 나온다', () {
      expect(nauticalZoneOffsetMinutes(131.03), 540);
      expect(nauticalZoneOffsetMinutes(-74), -300);
      expect(nauticalZoneOffsetMinutes(180), 720);
      expect(zoneDescription(131.03), -9);
      expect(zoneDescription(-74), 5);
      expect(zoneDescription(0), 0);
    });
  });

  group('nauticalZoneLetter', () {
    test('Z · 동쪽 A–M(J 없음) · 서쪽 N–Y', () {
      expect(nauticalZoneLetter(0), 'Z');
      expect(nauticalZoneLetter(1), 'A');
      expect(nauticalZoneLetter(8), 'H');
      expect(nauticalZoneLetter(9), 'I');
      expect(nauticalZoneLetter(10), 'K', reason: 'J 건너뜀');
      expect(nauticalZoneLetter(12), 'M');
      expect(nauticalZoneLetter(-1), 'N');
      expect(nauticalZoneLetter(-12), 'Y');
      final all = {for (var z = -12; z <= 12; z++) nauticalZoneLetter(z)};
      expect(all, hasLength(25));
      expect(all.contains('J'), isFalse);
      expect(() => nauticalZoneLetter(13), throwsRangeError);
    });
  });

  group('formatLongitudeKo', () {
    test('도·분 (분은 버림)', () {
      expect(formatLongitudeKo(131 + 2 / 60 + 0.0001), '동경 131°02′');
      expect(formatLongitudeKo(-5.5), '서경 5°30′');
      expect(formatLongitudeKo(-74.99999), '서경 74°59′');
      expect(formatLongitudeKo(0), '경도 0°00′');
      expect(formatLongitudeKo(180), '경도 180°00′');
      expect(formatLongitudeKo(-180), '경도 180°00′');
      expect(formatLongitudeKo(0.01), '동경 0°00′');
    });
  });
}
