import 'dart:async';

import 'package:doros/app.dart';
import 'package:doros/app/providers.dart';
import 'package:doros/data/settings_repository.dart';
import 'package:doros/features/device_tz/presentation/manual_guide_screen.dart';
import 'package:doros/features/location/presentation/location_applied_sheet.dart';
import 'package:doros/features/notifications/presentation/notification_permission_sheet.dart';
import 'package:doros/features/onboarding/domain/user_role.dart';
import 'package:doros/features/watch/domain/ship_settings.dart';
import 'package:doros/platform/device_platform.dart';
import 'package:doros/platform/fake_device_platform.dart';
import 'package:doros/platform/location_source.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/test_deps.dart';

const _sing =
    DeviceTz(zoneId: 'Asia/Singapore', offsetMinutes: 480, autoTimeZone: 1);
const _ios = PlatformCapabilities(
    deviceTzControl: false, platform: 'ios', flavor: 'ios');

TestDeps _deps({
  DevicePlatform? platform,
  FakeLocationSource? location,
  int offset = 480,
}) =>
    TestDeps(
      platform: platform ?? FakeDevicePlatform(deviceTz: _sing),
      settings: InMemorySettingsRepository(
          ShipSettings(shipOffsetMinutes: offset), UserRole.navigator),
      location: location,
    );

Future<void> _pump(WidgetTester tester, TestDeps d) async {
  tester.view.physicalSize = const Size(800, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
      ProviderScope(overrides: d.overrides, child: const ShipTimeApp()));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 10; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f.first);
  await t.pump();
  await t.tap(f.first);
  await _settle(t);
}

Future<void> _openLocation(WidgetTester t) async {
  await _tap(t, find.byKey(const ValueKey('zone-selector')));
  expect(find.text('현재 위치로 추천받기'), findsOneWidget);
  expect(find.text('경도로 해상 시간대를 계산해요 · 자동 적용 안 함'), findsOneWidget);
  await _tap(t, find.byKey(const ValueKey('zone-location')));
}

void main() {
  testWidgets('스토어판: sheet-1 → 권한 → 추천 → 적용 → sheet-4b → 바꾸는 방법',
      (tester) async {
    final d = _deps();
    await _pump(tester, d);
    await _openLocation(tester);

    expect(find.text('위치로 시간대 추천'), findsOneWidget);
    expect(find.text('다음에 휴대전화의 위치 권한 창이 떠요'), findsOneWidget);
    expect(d.location.requestCount, 0);
    await _tap(tester, find.byKey(const ValueKey('sheet-primary')));
    expect(d.location.requestCount, 1);

    // sheet-4: 자동으로 바꾸지 않는다
    expect(find.textContaining('를 추천해요', findRichText: true), findsOneWidget);
    expect(find.text('동경 131°01′ · 지금 선박 시간 UTC+8보다 1시간 빨라요.'), findsOneWidget);
    expect(find.text('항구·영해 근처에선 현지 시간을 쓰고, 선박 시간은 선장이 정해요.'), findsOneWidget);
    expect(d.settings.shipOffset(), 480);

    await _tap(tester, find.text('UTC+9 적용'));
    expect(d.settings.shipOffset(), 540);
    // 시간대 고르기 화면은 닫히고 시간 화면 위에 sheet-4b
    expect(find.text('현재 위치로 추천받기'), findsNothing);
    expect(find.text('UTC+9로 맞췄어요'), findsOneWidget);
    expect(find.textContaining('기기 시계는 그대로라서 설정에서 직접 바꿔야 해요'), findsOneWidget);
    await _tap(tester, find.text('기기 시간대 바꾸는 방법'));
    expect(find.byType(ManualGuideScreen), findsOneWidget);
    await unmountApp(tester);
  });

  testWidgets('iOS 도 같은 4b (기기 시간대를 앱이 못 바꿈)', (tester) async {
    final d = _deps(
        platform: FakeDevicePlatform(capabilities: _ios, deviceTz: _sing),
        location:
            FakeLocationSource(permission: LocationPermissionState.granted));
    await _pump(tester, d);
    await _openLocation(tester);
    // 이미 허용 → sheet-1 없이 바로 추천
    expect(find.text('위치로 시간대 추천'), findsNothing);
    await _tap(tester, find.text('UTC+9 적용'));
    expect(find.text('기기 시간대 바꾸는 방법'), findsOneWidget);
    await _tap(tester, find.text('확인'));
    expect(find.text('UTC+9로 맞췄어요'), findsNothing);
    await unmountApp(tester);
  });

  testWidgets('지인용 APK: ADB 로 기기 시계까지 맞추고 applied 시트', (tester) async {
    final control = FakeDeviceTzControl(
        initial: const ControlStatus(
            phase: ControlPhase.ready,
            wifiConnected: true,
            everConnected: true,
            secureSettingsGranted: true));
    final d = _deps(
        platform: FakeDevicePlatform.crew(deviceTz: _sing, control: control),
        location:
            FakeLocationSource(permission: LocationPermissionState.granted));
    await _pump(tester, d);
    await _openLocation(tester);
    await _tap(tester, find.text('UTC+9 적용'));
    expect(control.calls, contains('apply:Etc/GMT-9'));
    expect(find.byType(LocationAppliedSheet), findsOneWidget);
    expect(find.text('UTC+9로 맞췄어요'), findsOneWidget);
    expect(find.textContaining('UTC 기준 시각은 바뀌지 않아요'), findsOneWidget);
    expect(find.text('기기 시간대 바꾸는 방법'), findsNothing);
    await _tap(tester, find.byKey(const ValueKey('sheet-primary')));
    expect(find.byType(LocationAppliedSheet), findsNothing);
    await unmountApp(tester);
  });

  testWidgets('지금과 같은 시간대면 「확인」만 (적용 없음)', (tester) async {
    final d = _deps(
        offset: 540,
        location:
            FakeLocationSource(permission: LocationPermissionState.granted));
    await _pump(tester, d);
    await _openLocation(tester);
    expect(find.textContaining('지금 선박 시간과 같아요'), findsOneWidget);
    expect(find.text('닫기'), findsNothing);
    await _tap(tester, find.byKey(const ValueKey('sheet-primary')));
    // 고르기 화면에 그대로 남는다
    expect(find.text('현재 위치로 추천받기'), findsOneWidget);
    expect(d.settings.shipOffset(), 540);
    await unmountApp(tester);
  });

  testWidgets('「닫기」는 아무것도 바꾸지 않고 고르기 화면으로', (tester) async {
    final d = _deps(
        location:
            FakeLocationSource(permission: LocationPermissionState.granted));
    await _pump(tester, d);
    await _openLocation(tester);
    await _tap(tester, find.text('닫기'));
    expect(find.text('현재 위치로 추천받기'), findsOneWidget);
    expect(d.settings.shipOffset(), 480);
    await unmountApp(tester);
  });

  testWidgets('거부 → sheet-5 → 설정 열기 → 켜고 돌아오면 측정', (tester) async {
    final d = _deps(
        location: FakeLocationSource(
            permissionAfterRequest: LocationPermissionState.deniedForever));
    await _pump(tester, d);
    await _openLocation(tester);
    await _tap(tester, find.byKey(const ValueKey('sheet-primary')));
    expect(find.text('위치 권한이 꺼져 있어요'), findsOneWidget);
    await _tap(tester, find.text('설정 열기'));
    expect(d.location.openAppSettingsCount, 1);
    d.location.permission = LocationPermissionState.granted;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await _settle(tester);
    expect(find.text('UTC+9 적용'), findsOneWidget);
    await unmountApp(tester);
  });

  testWidgets('「직접 고를게요」는 고르기 화면에 남는다', (tester) async {
    final d = _deps(
        location: FakeLocationSource(
            permission: LocationPermissionState.deniedForever));
    await _pump(tester, d);
    await _openLocation(tester);
    expect(find.text('위치 권한이 꺼져 있어요'), findsOneWidget);
    await _tap(tester, find.text('직접 고를게요'));
    expect(find.text('위치 권한이 꺼져 있어요'), findsNothing);
    expect(find.text('현재 위치로 추천받기'), findsOneWidget);
    await unmountApp(tester);
  });

  testWidgets('위치 서비스 꺼짐 시트 → 위치 설정 열기', (tester) async {
    final d = _deps(location: FakeLocationSource(serviceEnabled: false));
    await _pump(tester, d);
    await _openLocation(tester);
    await _tap(tester, find.byKey(const ValueKey('sheet-primary')));
    expect(find.text('위치 서비스가 꺼져 있어요'), findsOneWidget);
    await _tap(tester, find.text('위치 설정 열기'));
    expect(d.location.openLocationSettingsCount, 1);
    await unmountApp(tester);
  });

  testWidgets('신호 찾는 중(경과 시간) → 못 찾음 → 다시 시도', (tester) async {
    final gate = Completer<void>();
    final loc = FakeLocationSource(
        permission: LocationPermissionState.granted,
        fixCompleter: gate,
        failure: LocationFailure.timeout);
    final d = _deps(location: loc);
    await _pump(tester, d);
    await _tap(tester, find.byKey(const ValueKey('zone-selector')));
    await tester.tap(find.byKey(const ValueKey('zone-location')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('GPS 신호를 찾는 중'), findsOneWidget);
    await tester.pump(const Duration(seconds: 24));
    expect(find.text('0:24 경과'), findsOneWidget);
    gate.complete();
    await _settle(tester);
    expect(find.text('위치를 찾지 못했어요'), findsOneWidget);
    loc
      ..fixCompleter = null
      ..failure = null;
    await _tap(tester, find.text('다시 시도'));
    expect(find.text('UTC+9 적용'), findsOneWidget);
    expect(loc.fixCount, 2);
    await unmountApp(tester);
  });

  testWidgets('찾는 중 「취소」: 시트가 닫히고 늦은 결과는 무시', (tester) async {
    final gate = Completer<void>();
    final loc = FakeLocationSource(
        permission: LocationPermissionState.granted, fixCompleter: gate);
    final d = _deps(location: loc);
    await _pump(tester, d);
    await _tap(tester, find.byKey(const ValueKey('zone-selector')));
    await tester.tap(find.byKey(const ValueKey('zone-location')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('취소'));
    await _settle(tester);
    expect(find.text('GPS 신호를 찾는 중'), findsNothing);
    gate.complete();
    await _settle(tester);
    expect(find.text('UTC+9 적용'), findsNothing);
    expect(find.text('현재 위치로 추천받기'), findsOneWidget);
    expect(d.settings.shipOffset(), 480);
    await unmountApp(tester);
  });

  testWidgets('개인정보: 측정·적용 뒤에도 경도가 로그·저장소 어디에도 없다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefsRepo = await SharedPreferencesSettingsRepository.open(
        legacy: () async => null);
    await prefsRepo.setRole(UserRole.navigator);
    await prefsRepo.setShipOffset(480);
    // 일부러 눈에 띄는 경도 (동경 131.4271°)
    final loc = FakeLocationSource(
        permission: LocationPermissionState.granted, longitude: 131.4271);
    final d = _deps(location: loc);
    final overrides = [
      for (final o in d.overrides) o,
    ];
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(overrides: [
      ...overrides.sublist(0, 2),
      settingsRepositoryProvider.overrideWithValue(prefsRepo),
      ...overrides.sublist(3),
    ], child: const ShipTimeApp()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await _openLocation(tester);
    await _tap(tester, find.text('UTC+9 적용'));
    expect(prefsRepo.shipOffset(), 540);
    await _tap(tester, find.text('확인'));

    final logText = d.log.lines().join('\n');
    final prefs = await SharedPreferences.getInstance();
    final stored =
        {for (final k in prefs.getKeys()) k: prefs.get(k)}.toString();
    for (final needle in [
      '131.4',
      '131°',
      '4271',
      '경도',
      'longitude',
      'latitude'
    ]) {
      expect(logText.contains(needle), isFalse, reason: '로그에 "$needle"');
      expect(stored.contains(needle), isFalse, reason: '저장소에 "$needle"');
    }
    expect(prefs.getKeys().where((k) => k.contains('loc')), isEmpty);
    await unmountApp(tester);
  });

  testWidgets('검색 중엔 위치 줄을 숨긴다', (tester) async {
    final d = _deps();
    await _pump(tester, d);
    await _tap(tester, find.byKey(const ValueKey('zone-selector')));
    await tester.enterText(find.byKey(const ValueKey('zone-search')), '서울');
    await _settle(tester);
    expect(find.byKey(const ValueKey('zone-location')), findsNothing);
    await unmountApp(tester);
  });

  testWidgets('sheet-6 알림 설명 시트 (화면만): 계속 → true, 나중에 → false', (tester) async {
    bool? result;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (c) => TextButton(
            onPressed: () async =>
                result = await showNotificationPermissionSheet(c),
            child: const Text('open')),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('알림을 켤까요?'), findsOneWidget);
    expect(find.text('다음에 휴대전화의 알림 권한 창이 떠요'), findsOneWidget);
    await tester.tap(find.text('계속'));
    await tester.pumpAndSettle();
    expect(result, isTrue);
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('나중에'));
    await tester.pumpAndSettle();
    expect(result, isFalse);
  });
}
