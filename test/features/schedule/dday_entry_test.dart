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
      expect(_busan.displayTitle, '부산 입출항');
      expect(_busan.widgetTitle, '부산', reason: '위젯에는 포트만');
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
      expect(d.widgets.last!.header, 'D-12 부산');
      expect(d.settings.ddayDate(), '2026-11-27');

      expect(
          await vm.addDday(
              kind: DdayKind.signOff, title: '', date: '2027-01-10'),
          ScheduleOutcome.saved);
      var s = c.read(scheduleViewModelProvider);
      expect(s.ddays, hasLength(2));
      expect(s.primary?.displayTitle, '부산 입출항', reason: '대표는 그대로');

      final signOff = s.ddays.firstWhere((e) => e.kind == DdayKind.signOff);
      await vm.setPrimary(signOff.id);
      s = c.read(scheduleViewModelProvider);
      expect(s.primaryId, signOff.id);
      expect(d.widgets.last!.header, contains('하선'));
      expect(d.settings.ddayTitle(), '하선');

      await vm.updateDday(signOff.copyWith(title: '마닐라'));
      expect(d.settings.ddayTitle(), '마닐라 하선', reason: '하선은 "포트 하선"');

      await vm.deleteDday(signOff.id);
      s = c.read(scheduleViewModelProvider);
      expect(s.ddays, hasLength(1));
      expect(s.primary?.displayTitle, '부산 입출항', reason: '대표를 지우면 다음 일정이 대표');
      expect(d.settings.ddayTitle(), '부산');
      expect(d.widgets.last!.header, 'D-12 부산');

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

  group('입출항 기간 · 포트/나라 분리', () {
    const stay = DdayEntry(
        id: 'p',
        kind: DdayKind.arrival,
        title: '부산',
        country: '대한민국',
        date: '2026-12-05',
        endDate: '2026-12-09');

    test('기간 문구 · 위젯은 포트만 · 공유 문구에는 나라까지', () {
      expect(stay.isPeriod, isTrue);
      expect(stay.periodText, '12/5 – 12/9');
      expect(stay.displayTitle, '부산 입출항');
      expect(stay.widgetTitle, '부산');
      expect(stay.locationText, '부산, 대한민국');
      expect(stay.shareText, '부산(대한민국) 입출항 · 12/5 – 12/9');
      // 하루짜리 · 해가 다른 기간 · 나라 없음 · 기타는 나라를 쓰지 않는다
      expect(_busan.isPeriod, isFalse);
      expect(_busan.periodText, '11/27');
      expect(formatDdayPeriod('2026-12-30', '2027-01-02'),
          '2026/12/30 – 2027/1/2');
      expect(_busan.shareText, '부산 입출항 · 11/27');
      const other =
          DdayEntry(id: 'o', title: '휴가', country: '무시', date: '2026-12-01');
      expect(other.shownCountry, '');
      expect(other.normalized().country, '');
      expect(other.shareText, '휴가 · 12/1');
    });

    test('포트 12자 · 나라 20자로 자른다 (위젯 제목은 포트만 12자)', () {
      final e = DdayEntry(
              id: 'x',
              kind: DdayKind.arrival,
              title: '아주아주아주아주긴포트이름입니다',
              country: '가' * 30,
              date: '2026-12-01')
          .normalized();
      expect(e.title.length, 12);
      expect(e.country.length, 20);
      expect(e.widgetTitle, e.title);
    });

    test('JSON 왕복: country·end 는 값이 있을 때만 저장한다', () {
      expect(stay.toJson(), containsPair('country', '대한민국'));
      expect(stay.toJson(), containsPair('end', '2026-12-09'));
      expect(_busan.toJson().containsKey('end'), isFalse);
      expect(_busan.toJson().containsKey('country'), isFalse);
      expect(decodeDdays(encodeDdays([stay, _busan])), [stay, _busan]);
    });

    test('옛 저장값(country·end 없음)은 나라 없음 · 하루짜리로 읽는다', () {
      final list = decodeDdays(
          '[{"id":"a","kind":"arrival","title":"부산","date":"2026-11-27"}]');
      expect(list.single.title, '부산');
      expect(list.single.country, '');
      expect(list.single.isPeriod, isFalse);
      expect(list.single.end, '2026-11-27');
    });

    test('마지막 날이 깨졌거나 시작일보다 앞이면 하루짜리로 읽는다', () {
      final list = decodeDdays('['
          '{"id":"a","date":"2026-12-05","end":"2026-13-99"},'
          '{"id":"b","date":"2026-12-05","end":"2026-12-01"}]');
      expect(list.map((e) => e.isPeriod), [false, false]);
      expect(
          const DdayEntry(id: 'z', date: '2026-12-05', endDate: '2026-12-01')
              .isValid,
          isFalse);
    });

    test('오늘 상태: 시작 전 D-n · 첫날 D-Day · 머무는 중 n일째 · 끝난 뒤 D+n', () {
      String label(String today) => stay.statusLabel(
          shipOffsetMinutes: 0,
          nowMs: DateTime.parse('${today}T12:00:00Z').millisecondsSinceEpoch)!;
      expect(label('2026-12-02'), 'D-3');
      expect(label('2026-12-05'), 'D-Day');
      expect(label('2026-12-06'), '2일째');
      expect(label('2026-12-09'), '5일째');
      expect(label('2026-12-10'), 'D+1');
    });

    test('대표 일정: 머무는 중인 기간 일정이 다음 일정보다 먼저다', () {
      final now = DateTime.parse('2026-12-07T12:00:00Z').millisecondsSinceEpoch;
      const next = DdayEntry(id: 'n', date: '2026-12-20');
      expect(resolvePrimaryDday([next, stay], nowMs: now)?.id, 'p',
          reason: '12/5~12/9 는 아직 끝나지 않음');
      final after =
          DateTime.parse('2026-12-12T12:00:00Z').millisecondsSinceEpoch;
      expect(resolvePrimaryDday([next, stay], nowMs: after)?.id, 'n');
    });

    test('저장소: 대표가 기간이면 end 키에도 비추고, 하루짜리로 바꾸면 비운다', () async {
      final repo = InMemorySettingsRepository();
      await repo.saveDdays([stay], primaryId: 'p');
      expect(repo.ddayTitle(), '부산');
      expect(repo.ddayDate(), '2026-12-05');
      expect(repo.ddayEndDate(), '2026-12-09');
      expect(repo.current().ddayEndDate, '2026-12-09');
      await repo.saveDdays([stay.copyWith(endDate: '')], primaryId: 'p');
      expect(repo.ddayEndDate(), '');
      await repo.setDday('x', '2026-12-01');
      expect(repo.ddayEndDate(), '');
    });

    test('SharedPreferences: 옛 입항 일정이 포트=옛 이름 · 나라 없음 · 하루짜리로 이어진다', () async {
      SharedPreferences.setMockInitialValues({
        SettingsKeys.schemaVersion: 2,
        SettingsKeys.migratedV1: true,
        SettingsKeys.ddays:
            '[{"id":"a","kind":"arrival","title":"부산","date":"2026-11-27"}]',
        SettingsKeys.ddayPrimaryId: 'a',
        SettingsKeys.ddayTitle: '부산 입항',
        SettingsKeys.ddayDate: '2026-11-27',
      });
      final repo = await SharedPreferencesSettingsRepository.open(
          legacy: () async => null);
      final e = repo.ddays().single;
      expect((e.title, e.country, e.date, e.end),
          ('부산', '', '2026-11-27', '2026-11-27'));
      expect(repo.ddayEndDate(), '');
      await repo.saveDdays([e, stay], primaryId: 'p');
      final again = await SharedPreferencesSettingsRepository.open(
          legacy: () async => null);
      expect(again.ddays().last, stay);
      expect(again.ddayEndDate(), '2026-12-09');
      expect(again.ddayTitle(), '부산');
    });

    test('ScheduleViewModel: 기간·나라로 추가하면 위젯에는 포트만, 기간 중에는 n일째', () async {
      final d =
          TestDeps(entitlements: const Entitlements(testingUnlocked: true));
      final c = d.container();
      await loadShip(c);
      c.listen(scheduleViewModelProvider, (_, __) {});
      final vm = c.read(scheduleViewModelProvider.notifier);
      // 선박 오늘 = 2026-11-15
      expect(
          await vm.addDday(
              kind: DdayKind.arrival,
              title: '부산',
              country: '대한민국',
              date: '2026-11-17',
              endDate: '2026-11-19'),
          ScheduleOutcome.saved);
      final e = c.read(scheduleViewModelProvider).ddays.single;
      expect(e.country, '대한민국');
      expect(e.periodText, '11/17 – 11/19');
      expect(d.settings.ddayEndDate(), '2026-11-19');
      final w = d.widgets.last!;
      expect(w.header, 'D-2 부산');
      expect(w.ddaySlots.map((s) => s.label).take(5), [
        'D-2 부산',
        'D-1 부산',
        'D-Day 부산',
        '부산 2일째',
        '부산 3일째',
      ]);
      expect(w.toWidgetData().values.join(), isNot(contains('대한민국')),
          reason: '나라는 위젯 페이로드에 나가지 않는다');
      // 마지막 날이 시작일보다 앞이면 잘못된 일정
      expect(await vm.updateDday(e.copyWith(endDate: '2026-11-01')),
          ScheduleOutcome.invalid);
      // 하루짜리로 고치면 end 가 비워진다
      await vm.updateDday(e.copyWith(endDate: ''));
      expect(d.settings.ddayEndDate(), '');
    });
  });
}
