import 'package:doros/data/settings_repository.dart';
import 'package:doros/features/watch/domain/ship_settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

LegacySettingsReader _legacy(LegacySettings? v, {List<int>? calls}) =>
    () async {
      calls?.add(1);
      return v;
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('SharedPreferencesSettingsRepository', () {
    test('기본값 (이전할 값 없음)', () async {
      final r =
          await SharedPreferencesSettingsRepository.open(legacy: _legacy(null));
      expect(r.shipOffset(), 540);
      expect(r.widgetOpacity(), 90);
      expect(r.syncDeviceTz(), isTrue);
      expect(r.ddayTitle(), '');
      expect(r.ddayDate(), '');
      expect(r.useRoot(), isFalse);
      expect(r.schemaVersion(), kSettingsSchemaVersion);
      expect(r.migrated, isTrue);
      expect(r.current(), const ShipSettings());
    });

    test('기존 ship_time 값을 처음 한 번만 옮긴다', () async {
      final calls = <int>[];
      const old = LegacySettings(
        settings: ShipSettings(
          shipOffsetMinutes: -210,
          widgetOpacity: 35,
          syncDeviceTz: false,
          ddayTitle: '  부산 입항 아주 긴 제목입니다  ',
          ddayDate: '2026-12-24',
          useRoot: true,
        ),
      );
      final r = await SharedPreferencesSettingsRepository.open(
          legacy: _legacy(old, calls: calls));
      expect(r.shipOffset(), -210);
      expect(r.widgetOpacity(), 35);
      expect(r.syncDeviceTz(), isFalse);
      expect(r.ddayTitle(), '부산 입항 아주 긴 제');
      expect(r.ddayTitle().length, kDdayTitleMaxLength);
      expect(r.ddayDate(), '2026-12-24');
      expect(r.useRoot(), isTrue);
      expect(calls.length, 1);

      // 사용자가 바꾼 뒤 다시 열어도 다시 옮기지 않는다
      await r.setShipOffset(600);
      final again = await SharedPreferencesSettingsRepository.open(
          legacy: _legacy(old, calls: calls));
      expect(again.shipOffset(), 600);
      expect(calls.length, 1);
    });

    test('저장된 오프셋이 없던 기존 설치는 기기 오프셋(기존 Prefs 동작)을 옮긴다', () async {
      final r = await SharedPreferencesSettingsRepository.open(
          legacy: _legacy(const LegacySettings(
              hasOffset: false,
              settings: ShipSettings(shipOffsetMinutes: 330))));
      expect(r.shipOffset(), 330);
    });

    test('잘못된 기존 디데이는 옮기지 않는다', () async {
      final r = await SharedPreferencesSettingsRepository.open(
          legacy: _legacy(const LegacySettings(
              settings:
                  ShipSettings(ddayTitle: '입항', ddayDate: '2026-02-30'))));
      expect(r.ddayDate(), '');
      expect(r.ddayTitle(), '');
    });

    test('기존 값 읽기 실패: 기본값으로 시작하고 다음 실행에 다시 시도', () async {
      final r = await SharedPreferencesSettingsRepository.open(
          legacy: () async => throw StateError('no channel'));
      expect(r.shipOffset(), 540);
      expect(r.migrated, isFalse);
      final again = await SharedPreferencesSettingsRepository.open(
          legacy: _legacy(const LegacySettings(
              settings: ShipSettings(shipOffsetMinutes: 600))));
      // 실패한 실행은 키를 쓰지 않았으므로 이번에 옮겨진다
      expect(again.migrated, isTrue);
      expect(again.shipOffset(), 600);
    });

    test('Dart 키가 이미 있으면 이전이 덮어쓰지 않는다', () async {
      SharedPreferences.setMockInitialValues(
          {SettingsKeys.shipOffsetMinutes: 60});
      final r = await SharedPreferencesSettingsRepository.open(
          legacy: _legacy(const LegacySettings(
              settings: ShipSettings(shipOffsetMinutes: 600))));
      expect(r.shipOffset(), 60);
    });

    test('쓰기: 범위·30분 단위·불투명도 자르기, 디데이 검증·삭제, changes', () async {
      final r = await SharedPreferencesSettingsRepository.open();
      var n = 0;
      final sub = r.changes.listen((_) => n++);
      await r.setShipOffset(10000);
      expect(r.shipOffset(), 840);
      await r.setShipOffset(545);
      expect(r.shipOffset(), 540);
      await r.setWidgetOpacity(-5);
      expect(r.widgetOpacity(), 0);
      await r.setSyncDeviceTz(false);
      expect(r.syncDeviceTz(), isFalse);
      await r.setDday(' 입항 ', ' 2026-12-01 ');
      expect(r.ddayTitle(), '입항');
      expect(r.ddayDate(), '2026-12-01');
      expect(() => r.setDday('x', '2026-13-01'), throwsArgumentError);
      expect(r.ddayDate(), '2026-12-01');
      await r.setDday('남는 제목', '');
      expect(r.ddayDate(), '');
      expect(r.ddayTitle(), '');
      await r.setUseRoot(true);
      expect(r.useRoot(), isTrue);
      await Future<void>.delayed(Duration.zero);
      expect(n, 7);
      await sub.cancel();

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt(SettingsKeys.shipOffsetMinutes), 540);
      expect(prefs.getInt(SettingsKeys.schemaVersion), kSettingsSchemaVersion);
    });

    test('reload: 다른 isolate 가 쓴 값을 다시 읽는다', () async {
      final r = await SharedPreferencesSettingsRepository.open();
      var n = 0;
      final sub = r.changes.listen((_) => n++);
      // 같은 프로세스의 다른 isolate 가 쓴 것처럼 플랫폼 값을 바꾼다
      SharedPreferences.setMockInitialValues({
        SettingsKeys.shipOffsetMinutes: 600,
        SettingsKeys.migratedV1: true,
      });
      await r.reload();
      expect(r.shipOffset(), 600);
      await Future<void>.delayed(Duration.zero);
      expect(n, 1);
      await r.reload();
      await Future<void>.delayed(Duration.zero);
      expect(n, 1); // 값이 같으면 알리지 않음
      await sub.cancel();
    });
  });

  group('InMemorySettingsRepository', () {
    test('같은 규칙 + 외부 변경 흉내', () async {
      final r = InMemorySettingsRepository(
          const ShipSettings(shipOffsetMinutes: 545, widgetOpacity: 300));
      expect(r.shipOffset(), 540);
      expect(r.widgetOpacity(), 100);
      r.pendingExternal = const ShipSettings(shipOffsetMinutes: -60);
      await r.reload();
      expect(r.shipOffset(), -60);
      expect(r.reloadCalls, 1);
      r.failNextWrite = StateError('disk');
      expect(() => r.setShipOffset(0), throwsStateError);
      expect(r.shipOffset(), -60);
    });
  });
}
