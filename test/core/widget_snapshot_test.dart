import 'dart:convert';

import 'package:doros/core/widget/widget_snapshot.dart';
import 'package:flutter_test/flutter_test.dart';

/// 2026-11-15 00:00 UTC
final _now = DateTime.utc(2026, 11, 15).millisecondsSinceEpoch;
const _day = 86400000;

void main() {
  group('buildWidgetSnapshot (04-platform §4 스키마)', () {
    test('디데이 없음: 기본 머리글, 빈 슬롯·사람', () {
      final s = buildWidgetSnapshot(
        shipOffset: 540,
        widgetOpacity: 90,
        deviceTzControl: true,
        syncDeviceTz: true,
        nowMs: _now,
      );
      final data = s.toWidgetData();
      expect(data.keys.toSet(), WidgetKeys.all.toSet());
      expect(data['v'], 1);
      expect(data['offset_label'], 'UTC+9');
      expect(data['clock_zone'], 'Etc/GMT-9');
      expect(data['header'], 'SHIP TIME');
      expect(data['status_match'], '시스템 연동');
      expect(data['status_mismatch'], '기기 시계와 다름');
      expect(data['opacity'], 90);
      expect(data['dday_slots'], '[]');
      expect(data['people'], '[]');
      for (final v in data.values) {
        expect(v is int || v is String, isTrue, reason: '$v');
      }
    });

    test('표시 전용 시간대는 GMT±hh:mm 시계, 상태는 "표시 전용"', () {
      final s = buildWidgetSnapshot(
        shipOffset: 90,
        widgetOpacity: 150,
        deviceTzControl: true,
        syncDeviceTz: true,
        nowMs: _now,
      );
      expect(s.offsetLabel, 'UTC+1:30');
      expect(s.clockZoneId, 'GMT+01:30');
      expect(s.statusWhenMatch, '표시 전용');
      expect(s.statusWhenMismatch, '표시 전용');
      expect(s.widgetOpacity, 100);
    });

    test('store·iOS·sync 꺼짐·적용 힌트 문구', () {
      ({String m, String x}) st(
          {bool control = true,
          bool sync = true,
          WidgetApplyHint hint = WidgetApplyHint.none}) {
        final s = buildWidgetSnapshot(
            shipOffset: 540,
            widgetOpacity: 90,
            deviceTzControl: control,
            syncDeviceTz: sync,
            nowMs: _now,
            hint: hint);
        return (m: s.statusWhenMatch, x: s.statusWhenMismatch);
      }

      expect(st(control: false), (m: '기기 시계와 같음', x: '기기 시계와 다름'));
      expect(st(sync: false), (m: '표시 전용', x: '표시 전용'));
      expect(st(hint: WidgetApplyHint.pending), (m: '적용 중…', x: '적용 중…'));
      expect(st(hint: WidgetApplyHint.waiting), (m: '시스템 연동', x: '적용 대기'));
      expect(st(hint: WidgetApplyHint.failed), (m: '시스템 연동', x: '적용 실패'));
    });

    test('디데이: 오늘부터 7일 치 슬롯, 선박 자정 경계', () {
      final s = buildWidgetSnapshot(
        shipOffset: 540,
        widgetOpacity: 90,
        deviceTzControl: false,
        syncDeviceTz: true,
        ddayTitle: '입항',
        ddayDate: '2026-11-20',
        nowMs: _now,
      );
      expect(s.ddaySlots.length, kWidgetDdaySlotDays);
      // 2026-11-15 00:00Z = 선박(UTC+9) 11-15 09:00 → 오늘 자정 = 11-14 15:00Z
      final todayStart = DateTime.utc(2026, 11, 14, 15).millisecondsSinceEpoch;
      expect(s.ddaySlots.first.fromEpochMs, todayStart);
      expect(s.ddaySlots.first.fromEpochMs <= _now, isTrue);
      expect(s.ddaySlots.map((e) => e.label).toList(), [
        'D-5 입항',
        'D-4 입항',
        'D-3 입항',
        'D-2 입항',
        'D-1 입항',
        'D-Day 입항',
        'D+1 입항',
      ]);
      expect(s.header, 'D-5 입항');
      for (var i = 1; i < s.ddaySlots.length; i++) {
        expect(
            s.ddaySlots[i].fromEpochMs - s.ddaySlots[i - 1].fromEpochMs, _day);
      }
      // 네이티브와 같은 규칙: 지금 시각의 슬롯
      expect(s.headerAt(_now), 'D-5 입항');
      expect(s.headerAt(todayStart + _day), 'D-4 입항');
      expect(s.headerAt(todayStart + _day - 1), 'D-5 입항');
      expect(s.headerAt(todayStart - 1), 'D-5 입항'); // 첫 칸 전 → header
      final json = jsonDecode(s.ddaySlotsJson) as List<dynamic>;
      expect((json.first as Map)['from'], todayStart);
      expect((json.first as Map)['label'], 'D-5 입항');
    });

    test('기간 일정: 시작 전 D-n · 첫날 D-Day · 머무는 중 "포트 n일째" · 끝난 뒤 D+n', () {
      final s = buildWidgetSnapshot(
        shipOffset: 540,
        widgetOpacity: 90,
        deviceTzControl: false,
        syncDeviceTz: true,
        ddayTitle: '부산',
        ddayDate: '2026-11-17',
        ddayEndDate: '2026-11-19',
        nowMs: _now,
      );
      expect(s.ddaySlots.map((e) => e.label).toList(), [
        'D-2 부산',
        'D-1 부산',
        'D-Day 부산',
        '부산 2일째',
        '부산 3일째',
        'D+1 부산',
        'D+2 부산',
      ]);
      expect(s.header, 'D-2 부산');
      // 마지막 날이 형식 오류면 슬롯을 만들지 않는다 (위젯은 기본 머리글)
      final bad = buildWidgetSnapshot(
        shipOffset: 540,
        widgetOpacity: 90,
        deviceTzControl: false,
        syncDeviceTz: true,
        ddayTitle: '부산',
        ddayDate: '2026-11-17',
        ddayEndDate: '2026-13-01',
        nowMs: _now,
      );
      expect(bad.ddaySlots, isEmpty);
      expect(bad.header, 'SHIP TIME');
    });

    test('음수 오프셋·제목 없음·형식 오류', () {
      final s = buildWidgetSnapshot(
        shipOffset: -300,
        widgetOpacity: 0,
        deviceTzControl: false,
        syncDeviceTz: false,
        ddayDate: '2026-11-15',
        nowMs: _now, // 선박(UTC-5) 11-14 19:00
      );
      expect(s.header, 'D-1');
      expect(s.ddaySlots.first.fromEpochMs,
          DateTime.utc(2026, 11, 14, 5).millisecondsSinceEpoch);
      final bad = buildWidgetSnapshot(
        shipOffset: 0,
        widgetOpacity: 50,
        deviceTzControl: false,
        syncDeviceTz: false,
        ddayDate: '2026-02-30',
        nowMs: _now,
      );
      expect(bad.ddaySlots, isEmpty);
      expect(bad.header, 'SHIP TIME');
    });

    test('shipDayStartMs 는 내림 (epoch 이전·음수 오프셋)', () {
      expect(shipDayStartMs(0, 0), 0);
      expect(shipDayStartMs(0, -1), -_day);
      expect(shipDayStartMs(540, 0), -9 * 3600000);
      expect(shipDayStartMs(-720, _now), _now + 12 * 3600000 - _day);
    });

    test('statusFor: 기기 오프셋과 시계 오프셋 비교', () {
      final s = buildWidgetSnapshot(
          shipOffset: 540,
          widgetOpacity: 90,
          deviceTzControl: true,
          syncDeviceTz: true,
          nowMs: _now);
      expect(s.statusFor(deviceOffsetMinutes: 540, clockOffsetMinutes: 540),
          '시스템 연동');
      expect(s.statusFor(deviceOffsetMinutes: 600, clockOffsetMinutes: 540),
          '기기 시계와 다름');
    });
  });
}
