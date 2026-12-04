import 'package:doros/app.dart';
import 'package:doros/app/theme/doros_theme.dart';
import 'package:doros/core/entitlements/entitlements.dart';
import 'package:doros/core/ui/doros_sheet.dart';
import 'package:doros/core/ui/doros_icon.dart';
import 'package:doros/data/settings_repository.dart';
import 'package:doros/features/onboarding/domain/user_role.dart';
import 'package:doros/features/settings/presentation/diagnostic_log_screen.dart';
import 'package:doros/features/watch/domain/ship_settings.dart';
import 'package:doros/platform/device_platform.dart';
import 'package:doros/platform/fake_device_platform.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/test_deps.dart';

Future<TestDeps> _pumpApp(WidgetTester tester, {TestDeps? deps}) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final d = deps ?? TestDeps();
  await tester.pumpWidget(
      ProviderScope(overrides: d.overrides, child: const ShipTimeApp()));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  return d;
}

Future<void> _tapTab(WidgetTester tester, AppTab tab) async {
  await tester.tap(find.byKey(ValueKey('tab-${tab.name}')));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  group('역할 저장 (SettingsRepository)', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('새로 설치하면 역할이 없고, 고르면 저장된다', () async {
      final r = await SharedPreferencesSettingsRepository.open(
          legacy: () async => null);
      expect(r.role(), isNull);
      await r.setRole(UserRole.family);
      final again = await SharedPreferencesSettingsRepository.open(
          legacy: () async => null);
      expect(again.role(), UserRole.family);
    });

    test('1.5단계 전부터 쓰던 기기는 항해사로 시작한다 (역할 화면 없음)', () async {
      SharedPreferences.setMockInitialValues({
        SettingsKeys.schemaVersion: 1,
        SettingsKeys.migratedV1: true,
        SettingsKeys.shipOffsetMinutes: 480,
      });
      final r = await SharedPreferencesSettingsRepository.open(
          legacy: () async => null);
      expect(r.role(), UserRole.navigator);
      expect(r.schemaVersion(), kSettingsSchemaVersion);
      expect(r.shipOffset(), 480);
    });

    test('네이티브 기존 값을 옮긴 사용자도 항해사', () async {
      final r = await SharedPreferencesSettingsRepository.open(
          legacy: () async => const LegacySettings(
              settings: ShipSettings(shipOffsetMinutes: 330)));
      expect(r.role(), UserRole.navigator);
      expect(r.shipOffset(), 330);
    });

    test('UserRole 저장값과 탭 구성', () {
      expect(UserRole.fromStorage('navigator'), UserRole.navigator);
      expect(UserRole.fromStorage('family'), UserRole.family);
      expect(UserRole.fromStorage('??'), isNull);
      expect(UserRole.navigator.tabs,
          [AppTab.time, AppTab.people, AppTab.schedule, AppTab.settings]);
      expect(
          UserRole.family.tabs, [AppTab.time, AppTab.people, AppTab.settings]);
    });
  });

  test('진단 기록: 머리줄로 묶고 실패 줄은 오류로 본다', () {
    final e = parseDiagnosticLog([
      '머리줄 없는 줄',
      '─── 11-24 15:41:02 ───',
      '기기 시간대를 바꾸지 못했어요',
      'Wi-Fi 연결 없음',
      '',
      '─── 11-24 15:54:01 ───',
      '선박 시간을 UTC+9로 바꿨어요',
    ]);
    expect(e, hasLength(3));
    expect(e[0].time, isNull);
    expect(e[1].time, '15:41');
    expect((e[1].month, e[1].day), (11, 24));
    expect(e[1].message, '기기 시간대를 바꾸지 못했어요');
    expect(e[1].detail, 'Wi-Fi 연결 없음');
    expect(e[1].isError, isTrue);
    expect(e[2].isError, isFalse);
    expect(e[2].detail, isNull);
  });

  group('셸 · 탭 이동', () {
    testWidgets('처음 실행: 역할 고르기 → 저장 → 탭', (tester) async {
      final d = TestDeps(
          settings: InMemorySettingsRepository(const ShipSettings(), null));
      await _pumpApp(tester, deps: d);
      expect(find.text('도로스를 누가 쓰나요?'), findsOneWidget);
      expect(find.byKey(const ValueKey('tab-time')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('role-family')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('role-continue')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(d.settings.role(), UserRole.family);
      expect(find.byKey(const ValueKey('tab-time')), findsOneWidget);
      expect(find.byKey(const ValueKey('tab-schedule')), findsNothing);
      expect(find.byKey(const ValueKey('family-time-empty')), findsOneWidget);
      await unmountApp(tester);
    });

    testWidgets('항해사: 탭을 누르면 화면이 바뀐다', (tester) async {
      await _pumpApp(tester);
      expect(find.byKey(const ValueKey('ship-clock')), findsOneWidget);

      await _tapTab(tester, AppTab.people);
      expect(find.byKey(const ValueKey('people-empty')), findsOneWidget);

      await _tapTab(tester, AppTab.schedule);
      expect(find.byKey(const ValueKey('schedule-empty')), findsOneWidget);
      expect(find.text('아직 일정이 없어요'), findsOneWidget);

      await _tapTab(tester, AppTab.settings);
      expect(find.byKey(const ValueKey('settings-account')), findsOneWidget);

      await _tapTab(tester, AppTab.time);
      expect(find.byKey(const ValueKey('ship-clock')), findsOneWidget);
      await unmountApp(tester);
    });

    testWidgets('설정에서 역할을 바꾸면 탭 구성이 바뀌고 저장된다', (tester) async {
      final d = await _pumpApp(tester);
      await _tapTab(tester, AppTab.settings);
      await tester.tap(find.byKey(const ValueKey('settings-account')));
      await tester.pumpAndSettle();
      expect(find.text('나는 항해사'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('settings-role')));
      await tester.pumpAndSettle();
      expect(find.text('가족·친구로 바꿀까요?'), findsOneWidget);
      // 취소하면 그대로
      await tester.tap(find.byKey(const ValueKey('sheet-secondary')));
      await tester.pumpAndSettle();
      expect(d.settings.role(), UserRole.navigator);
      await tester.tap(find.byKey(const ValueKey('settings-role')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('sheet-primary')));
      await tester.pumpAndSettle();
      expect(d.settings.role(), UserRole.family);
      expect(find.byKey(const ValueKey('tab-schedule')), findsNothing);
      expect(find.byKey(const ValueKey('settings-account')), findsOneWidget,
          reason: '설정 탭 첫 화면으로 돌아온다');
      // 다시 항해사로
      await tester.tap(find.byKey(const ValueKey('settings-account')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('settings-role')));
      await tester.pumpAndSettle();
      expect(find.text('항해사로 바꿀까요?'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('sheet-primary')));
      await tester.pumpAndSettle();
      expect(d.settings.role(), UserRole.navigator);
      expect(find.byKey(const ValueKey('tab-schedule')), findsOneWidget);
      await unmountApp(tester);
    });

    testWidgets('탭바: 선택 표시 막대는 하나', (tester) async {
      await _pumpApp(tester);
      expect(find.byKey(const ValueKey('tab-indicator')), findsOneWidget);
      await unmountApp(tester);
    });
  });

  group('화면', () {
    testWidgets('DorosSheet: 슬롯 순서대로 그리고 버튼 결과를 돌려준다', (tester) async {
      String? result;
      await tester.pumpWidget(MaterialApp(
        theme: buildDorosTheme(Brightness.light),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await DorosSheet.show<String>(context,
                    builder: (ctx) => DorosSheet(
                          icon: DorosIcons.tz,
                          title: '시간대를 바꿀까요?',
                          body: '본문',
                          note: '참고',
                          primaryLabel: '바꾸기',
                          onPrimary: () => Navigator.pop(ctx, 'ok'),
                          secondaryLabel: '취소',
                          onSecondary: () => Navigator.pop(ctx, 'no'),
                          footnote: '각주',
                        ));
              },
              child: const Text('열기'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
      for (final t in ['시간대를 바꿀까요?', '본문', '참고', '바꾸기', '취소', '각주']) {
        expect(find.text(t), findsOneWidget, reason: t);
      }
      final title = tester.getTopLeft(find.text('시간대를 바꿀까요?')).dy;
      final primary = tester.getTopLeft(find.text('바꾸기')).dy;
      final secondary = tester.getTopLeft(find.text('취소')).dy;
      expect(title < primary && primary < secondary, isTrue);
      await tester.tap(find.text('바꾸기'));
      await tester.pumpAndSettle();
      expect(result, 'ok');
    });

    testWidgets('사람: 빈 화면과 무료 3명 안내, 그룹 버튼은 준비 중 시트', (tester) async {
      await _pumpApp(tester);
      await _tapTab(tester, AppTab.people);
      expect(find.text('아직 함께 보는 사람이 없어요'), findsOneWidget);
      expect(find.textContaining('무료로 3명까지'), findsOneWidget);
      for (final k in ['people-invite', 'people-enter-code', 'people-add']) {
        await tester.tap(find.byKey(ValueKey(k)));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('group-coming-soon')), findsOneWidget,
            reason: k);
        await tester.tap(find.byKey(const ValueKey('sheet-primary')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('group-coming-soon')), findsNothing);
      }
      await unmountApp(tester);
    });

    testWidgets('store: 시간 탭 안내 카드에 DST 없는 추천 도시', (tester) async {
      final d = await _pumpApp(tester);
      // 기기(Asia/Seoul)와 선박(UTC+9)이 같으면 안내 버튼 없음
      expect(find.text('기기 시계도 선박 시간과 같아요'), findsOneWidget);
      expect(find.byKey(const ValueKey('tz-mismatch-cta')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('time-more')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('날짜·시간 설정 열기'));
      await tester.pumpAndSettle();
      expect((d.platform as FakeDevicePlatform).openDateSettingsCalls, 1);
      // 선박 UTC+3 → 리야드 (서머타임 없음), 기기와 달라 안내 버튼이 보인다
      await tester.tap(find.byKey(const ValueKey('zone-selector')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
          find.byKey(const ValueKey('zone-180')), 200,
          scrollable: find
              .descendant(
                  of: find.byKey(const ValueKey('zone-list')),
                  matching: find.byType(Scrollable))
              .first);
      await tester.ensureVisible(find.byKey(const ValueKey('zone-180')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('zone-180')));
      await tester.pumpAndSettle();
      expect(d.settings.shipOffset(), 180);
      await tester.tap(find.byKey(const ValueKey('tz-mismatch-cta')));
      await tester.pumpAndSettle();
      expect(find.textContaining('리야드'), findsWidgets);
      await tester.tap(find.byKey(const ValueKey('sheet-primary')));
      await tester.pumpAndSettle();
      expect(
          tester.widget<Text>(find.byKey(const ValueKey('tz-guide-city'))).data,
          '리야드');
      expect(find.text('기기 시간대 맞추기'), findsOneWidget);
      expect(find.textContaining('‘사우디아라비아’'), findsOneWidget);
      await unmountApp(tester);
    });

    testWidgets('iOS: 안내 카드 문구가 iPhone 용', (tester) async {
      await _pumpApp(tester,
          deps: TestDeps(
              platform: FakeDevicePlatform(
                  capabilities: const PlatformCapabilities(
                      deviceTzControl: false, platform: 'ios', flavor: 'store'),
                  deviceTz: const DeviceTz(
                      zoneId: 'Asia/Singapore',
                      offsetMinutes: 480,
                      autoTimeZone: 1))));
      expect(find.text('기기 시간대도 함께 바꾸기'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('tz-mismatch-cta')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('sheet-primary')));
      await tester.pumpAndSettle();
      expect(find.text('설정 › 일반 › 날짜 및 시간'), findsOneWidget);
      expect(find.byKey(const ValueKey('guide-open-settings')), findsNothing);
      expect(find.textContaining('iOS에서는'), findsOneWidget);
      await unmountApp(tester);
    });

    testWidgets('crew: 시간 탭에 동기화 스위치, 안내 카드 없음', (tester) async {
      await _pumpApp(tester,
          deps: TestDeps(platform: FakeDevicePlatform.crew()));
      expect(find.text('기기 시간대도 함께 바꾸기'), findsOneWidget);
      expect(find.byKey(const ValueKey('tz-guide')), findsNothing);
      await unmountApp(tester);
    });

    testWidgets('설정 › 시간대별 추천 도시 표', (tester) async {
      await _pumpApp(tester);
      await _tapTab(tester, AppTab.settings);
      await tester.tap(find.text('시간대별 추천 도시'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
          find.byKey(const ValueKey('city-540')), 300);
      expect(find.byKey(const ValueKey('city-540')), findsOneWidget);
      expect(
          find.descendant(
              of: find.byKey(const ValueKey('city-540')),
              matching: find.textContaining('서울')),
          findsWidgets);
      await tester.tap(find.byKey(const ValueKey('appbar-leading')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('city-540')), findsNothing);
      await unmountApp(tester);
    });

    testWidgets('일정: 잠김이면 두 번째 일정 추가에 잠금 시트', (tester) async {
      final settings = InMemorySettingsRepository(
          const ShipSettings(ddayTitle: '부산 입항', ddayDate: '2026-11-27'));
      await _pumpApp(tester,
          deps:
              TestDeps(settings: settings, entitlements: Entitlements.locked));
      await _tapTab(tester, AppTab.schedule);
      expect(find.text('부산 입항'), findsOneWidget);
      expect(find.text('D-12'), findsOneWidget);
      expect(find.textContaining('위젯에 표시 중'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('dday-add-fab')));
      await tester.pumpAndSettle();
      expect(find.text('일정은 1개까지 무료예요'), findsOneWidget);
      await tester.tap(find.text('확인'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('watch-add')));
      await tester.pumpAndSettle();
      expect(find.text('반복 당직은 유료 기능이 될 예정이에요'), findsOneWidget);
      await tester.tap(find.text('확인'));
      await tester.pumpAndSettle();
      await unmountApp(tester);
    });

    testWidgets('일정: 편집 화면으로 디데이를 추가한다 (잠금 해제)', (tester) async {
      final d = await _pumpApp(tester,
          deps: TestDeps(
              entitlements: const Entitlements(testingUnlocked: true)));
      await _tapTab(tester, AppTab.schedule);
      await tester.tap(find.byKey(const ValueKey('dday-add')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('dday-title')), '부산');
      expect(find.text('2026년 11월 15일 일요일'), findsOneWidget,
          reason: '기본 기간은 선박 시간 오늘 하루');
      await tester.enterText(
          find.byKey(const ValueKey('dday-country')), '대한민국');
      // 입출항은 기간 — 며칠부터 며칠까지 (날짜 범위 선택)
      await tester.tap(find.byKey(const ValueKey('dday-date')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('27').first);
      await tester.pump();
      await tester.tap(find.text('29').first);
      await tester.pump();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('2026년 11월 27일 – 11월 29일'), findsOneWidget);
      expect(
          find.descendant(
              of: find.byKey(const ValueKey('dday-preview')),
              matching: find.text('D-12')),
          findsOneWidget);
      expect(
          find.text('부산 입출항 · 11/27 – 11/29 (3일간) · 선박 시간 기준'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('dday-save')));
      await tester.pumpAndSettle();
      expect(d.settings.ddays(), hasLength(1));
      expect(d.settings.ddayDate(), '2026-11-27');
      expect(d.settings.ddayEndDate(), '2026-11-29');
      expect(d.settings.ddays().single.country, '대한민국');
      expect(find.text('D-12'), findsOneWidget);
      expect(find.text('부산 입출항'), findsOneWidget);
      expect(find.textContaining('11/27 – 11/29 · 대한민국'), findsOneWidget);
      await unmountApp(tester);
    });
  });
}
