import 'package:doros/core/time/zones.dart';
import 'package:doros/data/settings_repository.dart';
import 'package:doros/features/watch/application/ship_time_service.dart';
import 'package:doros/features/watch/domain/ship_settings.dart';
import 'package:doros/platform/device_platform.dart';
import 'package:doros/platform/fake_device_platform.dart';
import 'package:doros/platform/widget_bridge.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('planApply (Kotlin ShipTimeController 판단의 Dart 판)', () {
    test('결정 표', () {
      expect(
          planApply(
              offsetMinutes: 540, syncDeviceTz: true, deviceTzControl: false),
          isA<DisplayOnly>()
              .having((p) => p.reason, 'reason', DisplayOnlyReason.noControl));
      expect(
          planApply(
              offsetMinutes: 540, syncDeviceTz: false, deviceTzControl: true),
          isA<DisplayOnly>()
              .having((p) => p.reason, 'reason', DisplayOnlyReason.syncOff));
      expect(
          planApply(
              offsetMinutes: 90, syncDeviceTz: true, deviceTzControl: true),
          isA<DisplayOnly>().having(
              (p) => p.reason, 'reason', DisplayOnlyReason.noSystemZone));
      expect(
          planApply(
              offsetMinutes: 570, syncDeviceTz: true, deviceTzControl: true),
          isA<ApplyZone>().having((p) => p.zoneId, 'zone', 'Australia/Darwin'));
      expect(
          planApply(
              offsetMinutes: -720, syncDeviceTz: true, deviceTzControl: true),
          isA<ApplyZone>().having((p) => p.zoneId, 'zone', 'Etc/GMT+12'));
    });

    test('도메인 도우미', () {
      expect(adjustedOffset(840, 60), 840);
      expect(adjustedOffset(-720, -30), -720);
      expect(adjustedOffset(540, -30), 510);
      expect(clampOpacity(101), 100);
      expect(isValidDdayDate(''), isTrue);
      expect(isValidDdayDate('2026-02-29'), isFalse);
      expect(isValidDdayDate('2028-02-29'), isTrue);
      const s = ShipSettings(ddayTitle: '입항', ddayDate: '2026-12-01');
      expect(
          ddayOf(s, nowMs: DateTime.utc(2026, 11, 15).millisecondsSinceEpoch),
          (days: 16, label: 'D-16'));
      expect(ddayOf(const ShipSettings(), nowMs: 0), isNull);
      // 기간 일정: 시작 전 / 머무는 중 / 끝난 뒤
      const stay = ShipSettings(
          ddayTitle: '부산', ddayDate: '2026-11-14', ddayEndDate: '2026-11-16');
      final now = DateTime.utc(2026, 11, 15).millisecondsSinceEpoch;
      expect(ddayOf(stay, nowMs: now), (days: -1, label: '2일째'));
      expect(ddayOf(stay, nowMs: now - 3 * 86400000), (days: 2, label: 'D-2'));
      expect(ddayOf(stay, nowMs: now + 3 * 86400000), (days: -4, label: 'D+2'));
      expect(displayOnlyMessage(90, DisplayOnlyReason.noSystemZone),
          '선박 시간 UTC+1:30 (시스템 시간대 없음 – 표시 전용)');
    });
  });

  group('ShipTimeService', () {
    test('연타는 순서대로 쌓인다 (덮어쓰기 없음)', () async {
      final settings = InMemorySettingsRepository();
      final service = ShipTimeService(
          settings: settings,
          widgets: FakeWidgetBridge(),
          platform: FakeDevicePlatform());
      await Future.wait([
        service.adjust(60),
        service.adjust(60),
        service.adjust(-30),
      ]);
      expect(settings.shipOffset(), 630);
      expect(offsetLabel(settings.shipOffset()), 'UTC+10:30');
    });

    test('앞 동작이 실패해도 다음 동작은 돈다', () async {
      final settings = InMemorySettingsRepository()
        ..failNextWrite = StateError('disk');
      final service = ShipTimeService(
          settings: settings,
          widgets: FakeWidgetBridge(),
          platform: FakeDevicePlatform());
      final a = service.adjust(60);
      final b = service.adjust(60);
      await expectLater(a, throwsStateError);
      await b;
      expect(settings.shipOffset(), 600);
    });

    test('bridge 없이도(iOS·테스트) 동작한다', () async {
      final control = FakeDeviceTzControl(
          initial: const ControlStatus(phase: ControlPhase.ready));
      final service = ShipTimeService(
          settings: InMemorySettingsRepository(),
          widgets: FakeWidgetBridge(),
          platform: FakeDevicePlatform.crew(control: control),
          applyBudget: const Duration(seconds: 3));
      final r = await service.setOffset(-180);
      expect(r.apply?.ok, isTrue);
      expect(control.calls, ['apply:Etc/GMT+3']);
    });
  });
}
