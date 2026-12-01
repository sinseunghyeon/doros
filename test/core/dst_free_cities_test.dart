import 'package:doros/core/time/dst_free_cities.dart';
import 'package:doros/core/time/zones.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

void main() {
  setUpAll(tzdata.initializeTimeZones);

  group('DST 없는 대표 도시 표', () {
    test('UTC−12 ~ +14 정시와 30분 시간대가 모두 들어 있다', () {
      final offsets = kDstFreeCities.map((c) => c.offsetMinutes).toSet();
      expect(offsets.length, kDstFreeCities.length, reason: '오프셋 중복 없음');
      for (var h = -12; h <= 14; h++) {
        expect(offsets, contains(h * 60), reason: 'UTC$h');
      }
      for (final half in const [-570, 210, 270, 330, 390, 570]) {
        expect(offsets, contains(half));
      }
    });

    test('지원 오프셋마다 도시가 있거나, 기기 시간대가 없는 오프셋이다', () {
      for (final o in allSupportedOffsets()) {
        final city = dstFreeCityFor(o);
        if (city == null) {
          expect(systemZoneId(o), isNull, reason: offsetLabel(o));
        } else {
          expect(city.offsetMinutes, o);
        }
      }
    });

    test('대표 도시와 함께 적은 도시는 2025~2028년 서머타임이 없다 (tzdata)', () {
      final start = DateTime.utc(2025).millisecondsSinceEpoch;
      final end = DateTime.utc(2029).millisecondsSinceEpoch;
      const day = Duration.millisecondsPerDay;
      for (final c in kDstFreeCities) {
        for (final zone in [c.ianaZone, ...c.alsoZones]) {
          final loc = tz.getLocation(zone);
          for (var t = start; t < end; t += day) {
            final z = loc.timeZone(t);
            expect(z.isDst, isFalse, reason: '$zone @ $t');
            if (zone == c.ianaZone) {
              expect(z.offset, Duration(minutes: c.offsetMinutes),
                  reason: '$zone @ $t');
            }
          }
        }
      }
    });

    test('UTC−12 는 사람이 사는 도시가 없어 설정에서 고를 수 없다', () {
      final c = dstFreeCityFor(-720)!;
      expect(c.pickableInSettings, isFalse);
      expect(representativeCity(-720), isNull);
      expect(representativeCity(540), '서울');
      expect(representativeCity(330), isNotNull);
    });
  });
}
