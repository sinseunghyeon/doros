import 'package:doros/core/entitlements/entitlements.dart';
import 'package:doros/data/settings_repository.dart';
import 'package:doros/features/schedule/domain/dday_entry.dart';
import 'package:doros/features/schedule/presentation/schedule_view_model.dart';
import 'package:doros/features/watch/domain/ship_settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/test_deps.dart';

const _busan =
    DdayEntry(id: 'a', kind: DdayKind.arrival, title: '부산', date: '2026-11-27');
const _signOff = DdayEntry(id: 'b', kind: DdayKind.signOff, date: '2027-01-10');
const _past = DdayEntry(id: 'c', title: '출항', date: '2026-11-01');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DdayEntry (순수 Dart)', () {
    test('표시 이름 · 위젯 제목(12자) · JSON 왕복', () {
      expect(_busan.displayTitle, '부산 입항');
      expect(_signOff.displayTitle, '하선');
      expect(_past.displayTitle, '출항');
      const long =
          DdayEntry(id: 'x', title: '아주아주아주아주긴일정이름입니다', date: '2026-12-01');
      expect(long.widgetTitle.length, 12);
      final round = decodeDdays(encodeDdays([_busan, _signOff, _past]));
      expect(round, [_busan, _signOff, _past]);
    });

    test('깨진 저장값은 건너뛴다', () {
      expect(decodeDdays('not json'), isEmpty);
      expect(
          decodeDdays(
                  '[{"id":"a","date":"2026-13-45"},{"id":"b","date":"2026-12-01"}]')
              .map((e) => e.id),
          ['b']);
    });

    test('대표 일정: 고정 > 가장 가까운 다가오는 일정 > 가장 최근 지난 일정', () {
      final all = [_signOff, _past, _busan];
      expect(
          resolvePrimaryDday(all, pinnedId: 'b', nowMs: kTestNowMs)?.id, 'b');
      expect(
          resolvePrimaryDday(all, nowMs: kTestNowMs, shipOffsetMinutes: 540)
              ?.id,
          'a');
      expect(resolvePrimaryDday([_past], nowMs: kTestNowMs)?.id, 'c');
      expect(resolvePrimaryDday(all, pinnedId: 'gone', nowMs: kTestNowMs)?.id,
          'a');
      expect(resolvePrimaryDday(const [], nowMs: kTestNowMs), isNull);
    });

    test('새 id 는 겹치지 않는다', () {
      final a = newDdayId(kTestNowMs, const []);
      final b = newDdayId(kTestNowMs, [DdayEntry(id: a, date: '2026-12-01')]);
      expect(a, isNot(b));
    });
  });

  group('저장소 — 여러 디데이와 기존 단일 디데이 호환', () {
    test('기존 단일 디데이는 목록의 첫 항목(legacy)으로 보인다', () {
      final repo = InMemorySettingsRepository(
          const ShipSettings(ddayTitle: '부산 입항', ddayDate: '2026-12-01'));
      final list = repo.ddays();
      expect(list, hasLength(1));
      expect(list.single.id, DdayEntry.legacyId);
      expect(list.single.date, '2026-12-01');
      expect(list.single.displayTitle, '부산 입항');
    });

    test('목록 저장은 대표 일정을 기존 키(dday_title/date)에 비춘다', () async {
      final repo = InMemorySettingsRepository();
      await repo.saveDdays([_busan, _signOff], primaryId: 'b');
      expect(repo.ddays().map((e) => e.id), ['a', 'b']);
      expect(repo.primaryDdayId(), 'b');
      expect(repo.ddayTitle(), '하선');
      expect(repo.ddayDate(), '2027-01-10');
      await repo.saveDdays(const [], primaryId: null);
      expect(repo.ddays(), isEmpty);
      expect(repo.ddayTitle(), '');
      expect(repo.ddayDate(), '');
    });

    test('SharedPreferences: 기존 사용자의 dday 키가 목록으로 이어지고, 저장 후에도 남는다', () async {
      SharedPreferences.setMockInitialValues({
        SettingsKeys.schemaVersion: 1,
        SettingsKeys.migratedV1: true,
        SettingsKeys.ddayTitle: '싱가포르 입항',
        SettingsKeys.ddayDate: '2026-12-05',
      });
      final repo = await SharedPreferencesSettingsRepository.open(
          legacy: () async => null);
      expect(repo.ddays().single.id, DdayEntry.legacyId);
      expect(repo.ddays().single.date, '2026-12-05');
      await repo.saveDdays([...repo.ddays(), _signOff],
          primaryId: DdayEntry.legacyId);
      final again = await SharedPreferencesSettingsRepository.open(
          legacy: () async => null);
      expect(again.ddays().map((e) => e.id), [DdayEntry.legacyId, 'b']);
      expect(again.ddayDate(), '2026-12-05');
    });
  });

  group('ScheduleViewModel — 디데이 CRUD · 대표 → 위젯', () {
    test('추가·대표 바꾸기·수정·삭제가 저장되고 위젯 머리글을 바꾼다', () async {
      final d =
          TestDeps(entitlements: const Entitlements(testingUnlocked: true));
      final c = d.container();
      await loadShip(c);
      c.listen(scheduleViewModelProvider, (_, __) {});
      final vm = c.read(scheduleViewModelProvider.notifier);

      expect(
          await vm.addDday(
              kind: DdayKind.arrival, title: '부산', date: '2026-11-27'),
          ScheduleOutcome.saved);
      final first = c.read(scheduleViewModelProvider);
      expect(first.ddays, hasLength(1));
      expect(first.primaryId, first.ddays.single.id, reason: '첫 일정은 대표');
      expect(d.widgets.last!.header, contains('부산 입항'));
      expect(d.settings.ddayDate(), '2026-11-27');

      expect(
          await vm.addDday(
              kind: DdayKind.signOff, title: '', date: '2027-01-10'),
          ScheduleOutcome.saved);
      var s = c.read(scheduleViewModelProvider);
      expect(s.ddays, hasLength(2));
      expect(s.primary?.displayTitle, '부산 입항', reason: '대표는 그대로');

      final signOff = s.ddays.firstWhere((e) => e.kind == DdayKind.signOff);
      await vm.setPrimary(signOff.id);
      s = c.read(scheduleViewModelProvider);
      expect(s.primaryId, signOff.id);
      expect(d.widgets.last!.header, contains('하선'));
      expect(d.settings.ddayTitle(), '하선');

      await vm.updateDday(signOff.copyWith(title: '마닐라'));
      expect(d.settings.ddayTitle(), '마닐라 하선');

      await vm.deleteDday(signOff.id);
      s = c.read(scheduleViewModelProvider);
      expect(s.ddays, hasLength(1));
      expect(s.primary?.displayTitle, '부산 입항', reason: '대표를 지우면 다음 일정이 대표');
      expect(d.settings.ddayTitle(), '부산 입항');
      expect(d.widgets.last!.header, contains('부산 입항'));

      expect(
          await vm.addDday(
              kind: DdayKind.other, title: 'x', date: '2026-02-30'),
          ScheduleOutcome.invalid);
    });

    test('잠김: 두 번째 디데이는 locked, 첫 디데이와 수정은 된다', () async {
      final d = TestDeps(entitlements: Entitlements.locked);
      final c = d.container();
      await loadShip(c);
      c.listen(scheduleViewModelProvider, (_, __) {});
      final vm = c.read(scheduleViewModelProvider.notifier);
      expect(c.read(scheduleViewModelProvider).canAddDday, isTrue);
      expect(
          await vm.addDday(
              kind: DdayKind.arrival, title: '부산', date: '2026-11-27'),
          ScheduleOutcome.saved);
      expect(c.read(scheduleViewModelProvider).canAddDday, isFalse);
      expect(
          await vm.addDday(
              kind: DdayKind.signOff, title: '', date: '2027-01-10'),
          ScheduleOutcome.locked);
      expect(c.read(scheduleViewModelProvider).ddays, hasLength(1));
      final e = c.read(scheduleViewModelProvider).ddays.single;
      expect(await vm.updateDday(e.copyWith(date: '2026-11-28')),
          ScheduleOutcome.saved);
      expect(d.settings.ddayDate(), '2026-11-28');
    });
  });
}
