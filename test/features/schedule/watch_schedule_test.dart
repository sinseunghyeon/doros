import 'package:doros/core/entitlements/entitlements.dart';
import 'package:doros/data/settings_repository.dart';
import 'package:doros/features/schedule/domain/watch_schedule.dart';
import 'package:doros/features/schedule/presentation/schedule_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/test_deps.dart';

/// 선박 UTC+9 기준 2026-11-15 [h]:[m] 의 UTC epoch ms
int _ship(int h, [int m = 0, int day = 15]) =>
    DateTime.utc(2026, 11, day, h, m).millisecondsSinceEpoch - 9 * 3600000;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('반복 당직 (순수 Dart)', () {
    test('프리셋 구간', () {
      final four = WatchSchedule.fourOnEightOff(id: 'w', startHour: 8);
      expect(
          four.blocks.map((b) => b.rangeText), ['08:00–12:00', '20:00–24:00']);
      final six = WatchSchedule.sixOnSixOff(id: 's');
      expect(six.blocks, hasLength(2));
      final day = WatchSchedule.dayWork(id: 'd');
      expect(
          day.blocks.map((b) => b.rangeText), ['08:00–12:00', '13:00–17:00']);
      for (final w in [four, six, day]) {
        expect(validateWatchBlocks(w.blocks), isNull);
      }
    });

    test('검증: 비었음 · 겹침(자정 넘김 포함) · 24시간 초과', () {
      expect(validateWatchBlocks(const []), isNotNull);
      expect(
          validateWatchBlocks(const [
            WatchBlock(startMinute: 8 * 60, durationMinutes: 240),
            WatchBlock(startMinute: 11 * 60, durationMinutes: 60),
          ]),
          contains('겹쳐요'));
      expect(
          validateWatchBlocks(const [
            WatchBlock(startMinute: 22 * 60, durationMinutes: 240),
            WatchBlock(startMinute: 60, durationMinutes: 60),
          ]),
          contains('겹쳐요'));
      expect(
          validateWatchBlocks(const [
            WatchBlock(startMinute: 22 * 60, durationMinutes: 240),
            WatchBlock(startMinute: 2 * 60, durationMinutes: 60),
          ]),
          isNull);
      expect(
          validateWatchBlocks(const [
            WatchBlock(startMinute: 0, durationMinutes: 1440),
            WatchBlock(startMinute: 0, durationMinutes: 1),
          ]),
          isNotNull);
    });

    test('지금 당직·다음 당직 계산 (선박 시간 기준)', () {
      final four = WatchSchedule.fourOnEightOff(id: 'w', startHour: 8);
      final on = watchStateAt([four], nowMs: _ship(9), shipOffsetMinutes: 540);
      expect(on.onWatch, isTrue);
      expect(on.currentEndMs, _ship(12));
      expect(on.nextStartMs, _ship(20));
      expect(derivedStatusText(on, shipOffsetMinutes: 540), '당직 중 · 12:00까지');

      final off =
          watchStateAt([four], nowMs: _ship(13), shipOffsetMinutes: 540);
      expect(off.onWatch, isFalse);
      expect(off.nextStartMs, _ship(20));
      expect(derivedStatusText(off, shipOffsetMinutes: 540), '휴식 · 20:00 당직');
      expect(nextWatchStartMs([four], nowMs: _ship(22), shipOffsetMinutes: 540),
          _ship(8, 0, 16));

      // 선박 시간대가 바뀌면 같은 UTC 시각도 다른 구간이 된다
      final utc0 = watchStateAt([four], nowMs: _ship(9), shipOffsetMinutes: 0);
      expect(utc0.onWatch, isFalse, reason: 'UTC 00:00 은 휴식');
    });

    test('자정 넘는 구간과 이어지는 구간은 합쳐서 끝 시각을 본다', () {
      const night = WatchSchedule(id: 'n', name: '야간', blocks: [
        WatchBlock(startMinute: 22 * 60, durationMinutes: 120),
        WatchBlock(startMinute: 0, durationMinutes: 120),
      ]);
      final s = watchStateAt([night], nowMs: _ship(23), shipOffsetMinutes: 540);
      expect(s.onWatch, isTrue);
      expect(s.currentEndMs, _ship(2, 0, 16));
    });

    test('꺼진 스케줄은 계산에서 빠진다', () {
      final four =
          WatchSchedule.fourOnEightOff(id: 'w', startHour: 8, enabled: false);
      final s = watchStateAt([four], nowMs: _ship(9), shipOffsetMinutes: 540);
      expect(s.hasAny, isFalse);
      expect(derivedStatusText(s, shipOffsetMinutes: 540), isNull);
    });

    test('JSON 왕복과 깨진 값', () {
      final list = [
        WatchSchedule.fourOnEightOff(id: 'a'),
        WatchSchedule.dayWork(id: 'b', enabled: false),
      ];
      expect(decodeWatchSchedules(encodeWatchSchedules(list)), list);
      expect(decodeWatchSchedules('{oops'), isEmpty);
      expect(decodeWatchSchedules(null), isEmpty);
    });
  });

  group('당직 저장', () {
    test('SharedPreferences 에 저장되고 다시 열어도 남는다', () async {
      SharedPreferences.setMockInitialValues({});
      final repo = await SharedPreferencesSettingsRepository.open(
          legacy: () async => null);
      expect(repo.watchSchedules(), isEmpty);
      final list = [WatchSchedule.sixOnSixOff(id: 's', startHour: 3)];
      await repo.saveWatchSchedules(list);
      final again = await SharedPreferencesSettingsRepository.open(
          legacy: () async => null);
      expect(again.watchSchedules(), list);
    });

    test('ScheduleViewModel: 추가·수정·끄기·삭제', () async {
      final d =
          TestDeps(entitlements: const Entitlements(testingUnlocked: true));
      final c = d.container();
      await loadShip(c);
      c.listen(scheduleViewModelProvider, (_, __) {});
      final vm = c.read(scheduleViewModelProvider.notifier);
      expect(
          await vm.addWatch(WatchSchedule.fourOnEightOff(id: '', startHour: 8)),
          ScheduleOutcome.saved);
      var s = c.read(scheduleViewModelProvider);
      expect(s.watches, hasLength(1));
      final id = s.watches.single.id;
      expect(id, isNotEmpty);
      expect(derivedWatchStatus(s, kTestNowMs), '당직 중 · 12:00까지');

      await vm.updateWatch(WatchSchedule.dayWork(id: id));
      expect(d.settings.watchSchedules().single.preset, WatchPreset.dayWork);

      await vm.toggleWatch(id, false);
      s = c.read(scheduleViewModelProvider);
      expect(s.watches.single.enabled, isFalse);
      expect(derivedWatchStatus(s, kTestNowMs), isNull);

      expect(
          await vm.addWatch(const WatchSchedule(id: '', name: '', blocks: [])),
          ScheduleOutcome.invalid);

      await vm.deleteWatch(id);
      expect(d.settings.watchSchedules(), isEmpty);
    });

    test('잠김: 새 스케줄은 locked, 이미 있는 스케줄은 끄고 지울 수 있다', () async {
      final settings = InMemorySettingsRepository();
      await settings
          .saveWatchSchedules([WatchSchedule.fourOnEightOff(id: 'old')]);
      final d = TestDeps(settings: settings, entitlements: Entitlements.locked);
      final c = d.container();
      await loadShip(c);
      c.listen(scheduleViewModelProvider, (_, __) {});
      final vm = c.read(scheduleViewModelProvider.notifier);
      expect(c.read(scheduleViewModelProvider).canAddWatch, isFalse);
      expect(await vm.addWatch(WatchSchedule.dayWork(id: '')),
          ScheduleOutcome.locked);
      await vm.toggleWatch('old', false);
      expect(settings.watchSchedules().single.enabled, isFalse);
      await vm.deleteWatch('old');
      expect(settings.watchSchedules(), isEmpty);
    });
  });
}
