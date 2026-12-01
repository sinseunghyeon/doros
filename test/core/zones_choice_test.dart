import 'package:doros/core/time/zones.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('representativeCity', () {
    test('설계 예시와 경계', () {
      expect(representativeCity(540), '서울');
      expect(representativeCity(480), '싱가포르');
      expect(representativeCity(-300), '보고타');
      expect(representativeCity(330), '콜카타');
      // 1.5단계: +13/+14 도 DST 없는 도시가 있다 (통가·키리바시)
      expect(representativeCity(780), '누쿠알로파');
      expect(representativeCity(840), '키리티마티');
      // UTC−12 는 무인도뿐 → 설정 앱에서 고를 도시 없음
      expect(representativeCity(-720), isNull);
      expect(representativeCity(90), isNull); // UTC+1:30 은 도시 없음
    });

    test('도시가 있는 30분 값은 모두 시스템 시간대가 있다', () {
      for (final o in kDstFreeCities.map((c) => c.offsetMinutes)) {
        expect(o, clampOffset(o), reason: '$o 는 30분 단위·범위 안');
        if (o % 60 != 0) {
          expect(systemZoneId(o), isNotNull, reason: '$o');
        }
      }
    });
  });

  group('TimeZoneChoice', () {
    test('ShipOffsetZone 은 항상 clampOffset 을 거친다', () {
      expect(ShipOffsetZone(10000).offsetMinutes, 840);
      expect(ShipOffsetZone(545).offsetMinutes, 540);
      expect(ShipOffsetZone(570).label, 'UTC+9:30');
      expect(ShipOffsetZone(540).offsetAt(DateTime.utc(2026)), 540);
      expect(ShipOffsetZone(540), ShipOffsetZone(540));
    });

    test('IanaTimeZone: 고정 오프셋은 tz 데이터 없이, 나머지는 resolver', () {
      expect(IanaTimeZone('Etc/GMT-9').fixedOffset, 540);
      expect(IanaTimeZone('Etc/GMT+5').fixedOffset, -300);
      expect(IanaTimeZone('Etc/GMT').fixedOffset, 0);
      expect(IanaTimeZone('Asia/Kolkata').fixedOffset, 330);
      final la = IanaTimeZone('America/Los_Angeles');
      expect(la.fixedOffset, isNull);
      expect(() => la.offsetAt(DateTime.utc(2026)), throwsStateError);
      expect(
          la.offsetAt(DateTime.utc(2026, 7), resolve: (id, _) => -420), -420);
      expect(la.label, 'America/Los_Angeles');
    });

    test('JSON 왕복 (좌표 없음)', () {
      final a = ShipOffsetZone(-210);
      final b = IanaTimeZone('Asia/Seoul');
      expect(a.toJson(), {'kind': 'offset', 'value': -210});
      expect(TimeZoneChoice.fromJson(a.toJson()), a);
      expect(TimeZoneChoice.fromJson(b.toJson()), b);
      expect(TimeZoneChoice.fromJson({'kind': 'iana', 'value': ''}), isNull);
      expect(TimeZoneChoice.fromJson({'kind': 'x', 'value': 1}), isNull);
    });
  });
}
