import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:doros/core/ui/doros_widgets.dart';
import 'package:doros/app.dart';
import 'package:doros/app/providers.dart';
import 'package:doros/core/crash/crash_reporter.dart';
import 'package:doros/core/logging/redact.dart';
import 'package:doros/core/ship/ship_snapshot.dart';
import 'package:doros/data/diagnostic_log_repository.dart';
import 'package:doros/data/settings_repository.dart';
import 'package:doros/features/settings/presentation/log_view_model.dart';
import 'package:doros/features/settings/presentation/settings_view_model.dart';
import 'package:doros/platform/crew_device_platform.dart';
import 'package:doros/platform/device_platform.dart';
import 'package:doros/platform/fake_device_platform.dart';
import 'package:doros/platform/guide_device_platform.dart';
import 'package:doros/platform/pigeon/doros_platform.g.dart';
import 'package:doros/platform/widget_bridge.dart';
import 'package:doros/platform/wifi_status.dart';

final _now = DateTime.utc(2026, 11, 15).millisecondsSinceEpoch;

class _Deps {
  _Deps({DevicePlatform? platform, bool wifi = true})
      : platform = platform ?? FakeDevicePlatform(),
        wifiSource = FakeWifiStatusSource(wifi);

  final DevicePlatform platform;
  final bridge = FakeShipBridge();
  final settings = InMemorySettingsRepository();
  final log = InMemoryDiagnosticLogRepository(
      now: () => DateTime(2026, 11, 30, 13, 22, 1));
  final widgets = FakeWidgetBridge();
  final WifiStatusSource wifiSource;

  List<Override> get overrides => [
        devicePlatformProvider.overrideWithValue(platform),
        shipBridgeProvider.overrideWithValue(bridge),
        settingsRepositoryProvider.overrideWithValue(settings),
        diagnosticLogRepositoryProvider.overrideWithValue(log),
        widgetBridgeProvider.overrideWithValue(widgets),
        wifiStatusSourceProvider.overrideWithValue(wifiSource),
        nowMsProvider.overrideWithValue(() => _now),
      ];
}

Future<ProviderContainer> _loaded(_Deps d) async {
  final c = ProviderContainer(overrides: d.overrides);
  addTearDown(c.dispose);
  c.listen(shipStateProvider, (_, __) {});
  await c.read(shipStateProvider.notifier).refresh();
  return c;
}

/// broadcast 이벤트가 전달되도록 마이크로태스크를 흘려보낸다
Future<void> _settle() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

ControlStatusDto _dto({
  ControlPhaseDto phase = ControlPhaseDto.ready,
  String? pending,
  bool? lastOk,
  String? lastMessage,
  bool noWifi = false,
}) =>
    ControlStatusDto(
      phase: phase,
      supported: true,
      viaLoopback: false,
      wifiConnected: true,
      pendingZoneId: pending,
      autoReconnect: true,
      noWifiMode: noWifi,
      secureSettingsGranted: true,
      everConnected: true,
      wirelessDebuggingEnabled: true,
      deviceOwner: false,
      lastApplyOk: lastOk,
      lastApplyMessage: lastMessage,
    );

class _FakeCrewApi extends CrewControlApi {
  final calls = <String>[];

  @override
  Future<ControlStatusDto> status() async => _dto(phase: ControlPhaseDto.idle);

  @override
  Future<void> disconnect(bool revokeSecureSettings) async =>
      calls.add('disconnect:$revokeSecureSettings');
}

class _FakeHost extends HostDeviceApi {
  int drains = 0;

  @override
  Future<List<String>> drainNativeLog() async {
    drains++;
    return ['네이티브 줄'];
  }
}

class _FakeCrashBackend implements CrashBackend {
  _FakeCrashBackend({this.failInit = false});

  final bool failInit;
  final records = <(Object, bool, String?)>[];
  final enabledCalls = <bool>[];

  @override
  Future<void> initialize() async {
    if (failInit) throw StateError('No Firebase App has been created');
  }

  @override
  Future<void> setCollectionEnabled(bool enabled) async =>
      enabledCalls.add(enabled);

  @override
  Future<void> record(Object error, StackTrace? stack,
          {required bool fatal, String? reason}) async =>
      records.add((error, fatal, reason));
}

void main() {
  group('redactSensitive', () {
    test('6자리 페어링 코드·토큰·긴 키 조각을 가린다', () {
      expect(redactSensitive('페어링 코드 482913 입력'), '페어링 코드 $kRedacted 입력');
      expect(redactSensitive('pair 37123 482913'), 'pair 37123 $kRedacted');
      expect(redactSensitive('token=abc.def'), 'token=$kRedacted');
      expect(redactSensitive('Authorization: Bearer xyz'), contains(kRedacted));
      expect(redactSensitive('dsn: https://k@o1.ingest/1'), 'dsn: $kRedacted');
      expect(redactSensitive('key AAAAB3NzaC1yc2EAAAADAQABAAABAQC7 end'),
          'key $kRedacted end');
    });

    test('시간대·포트·시각은 그대로', () {
      const keep = '적용 UTC+9 → Etc/GMT-9 | 127.0.0.1:5555 | 11-30 13:22:01 '
          'America/Argentina/ComodRivadavia';
      expect(redactSensitive(keep), keep);
      expect(redactSensitive('1234567'), '1234567');
    });
  });

  group('DiagnosticLogRepository (Dart 진단 로그)', () {
    test('머리줄·가리기·최대 줄 수·지우기·변경 스트림', () async {
      final repo = InMemoryDiagnosticLogRepository(
          now: () => DateTime(2026, 11, 30, 9, 5, 7));
      final events = <List<String>>[];
      final sub = repo.changes.listen(events.add);
      await repo.append(['코드 123456 페어링', '  ']);
      expect(repo.lines(), ['─── 11-30 09:05:07 ───', '코드 $kRedacted 페어링']);
      await repo.appendNative(['─── 11-30 09:06:00 ───', '✓ 적용']);
      expect(repo.lines().length, 4);
      await repo.appendNative(List.generate(500, (i) => 'n$i'));
      expect(repo.lines().length, kMaxDiagnosticLogLines);
      expect(repo.lines().last, 'n499');
      await repo.clear();
      expect(repo.lines(), isEmpty);
      await _settle();
      expect(events.length, 4);
      expect(events.last, isEmpty);
      await sub.cancel();
    });

    test('SharedPreferences 구현: 저장·다른 isolate 쓰기 reload', () async {
      SharedPreferences.setMockInitialValues({});
      final repo = await SharedPreferencesDiagnosticLogRepository.open(
          now: () => DateTime(2026, 1, 2, 3, 4, 5));
      await repo.append(['a']);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList(DiagnosticLogKeys.lines),
          ['─── 01-02 03:04:05 ───', 'a']);
      await repo.clear();
      expect(prefs.containsKey(DiagnosticLogKeys.lines), isFalse);
      await repo.reload();
      expect(repo.lines(), isEmpty);
    });
  });

  group('CrashReporter (Crashlytics, Sentry 대체)', () {
    test('Firebase 설정이 없으면 조용히 끄고 아무것도 보내지 않는다', () async {
      final b = _FakeCrashBackend(failInit: true);
      final r = CrashReporter(backend: b, debugBuild: false);
      await r.initialize();
      expect(r.configured, isFalse);
      expect(r.active, isFalse);
      await r.recordFatal(StateError('boom'), StackTrace.current);
      await r.recordCritical(StateError('x'), null);
      expect(b.records, isEmpty);
      expect(b.enabledCalls, isEmpty);
    });

    test('치명·심각 오류만, 페어링 코드는 가려서 보낸다', () async {
      final b = _FakeCrashBackend();
      final r = CrashReporter(backend: b, debugBuild: false);
      await r.initialize();
      expect(r.active, isTrue);
      expect(b.enabledCalls, [true]);
      await r.recordFatal(StateError('pair 654321 failed'), StackTrace.current);
      await r.recordCritical(Exception('token=secret123'), null,
          reason: 'open 112233');
      expect(b.records.length, 2);
      final (e1, fatal1, _) = b.records[0];
      expect(fatal1, isTrue);
      expect(e1.toString(), 'StateError: Bad state: pair $kRedacted failed');
      expect(e1.toString(), isNot(contains('654321')));
      final (e2, fatal2, reason2) = b.records[1];
      expect(fatal2, isFalse);
      expect(e2.toString(), isNot(contains('secret123')));
      expect(reason2, 'open $kRedacted');
    });

    test('silent Flutter 오류·debug 빌드·끈 상태는 보내지 않는다', () async {
      final b = _FakeCrashBackend();
      final r = CrashReporter(backend: b, debugBuild: false);
      await r.initialize();
      await r.recordFlutterError(
          FlutterErrorDetails(exception: StateError('quiet'), silent: true));
      expect(b.records, isEmpty);
      await r.setEnabled(false);
      expect(b.enabledCalls.last, isFalse);
      await r.recordFatal(StateError('off'), null);
      expect(b.records, isEmpty);

      final dbg = _FakeCrashBackend();
      final rd = CrashReporter(backend: dbg, debugBuild: true);
      await rd.initialize();
      expect(dbg.enabledCalls, [false]);
      await rd.recordFatal(StateError('debug'), null);
      expect(dbg.records, isEmpty);
    });
  });

  group('ADB 보안 기본값', () {
    test('"Wi-Fi 없이도 동작"(TCP 5555) 기본값은 끔', () {
      expect(kDefaultNoWifiMode, isFalse);
      expect(const ControlStatus(phase: ControlPhase.idle).noWifiMode, isFalse);
      expect(FakeDeviceTzControl().current.noWifiMode, isFalse);
      expect(SettingsViewModel.needsNoWifiWarning(true), isTrue);
      expect(SettingsViewModel.needsNoWifiWarning(false), isFalse);
    });

    test('PigeonDeviceTzControl.disconnect(revokeSecureSettings) 를 네이티브로 넘긴다',
        () async {
      final api = _FakeCrewApi();
      final control = PigeonDeviceTzControl(api,
          events: () => const Stream<ControlStatusDto>.empty());
      await control.disconnect();
      await control.disconnect(revokeSecureSettings: true);
      expect(api.calls, ['disconnect:false', 'disconnect:true']);
    });

    test('SettingsViewModel.disconnect(revokeSecureSettings: true)', () async {
      final control = FakeDeviceTzControl(
          initial: const ControlStatus(
              phase: ControlPhase.ready, secureSettingsGranted: true));
      final d = _Deps(platform: FakeDevicePlatform.crew(control: control));
      final c = await _loaded(d);
      c.listen(settingsViewModelProvider, (_, __) {});
      await c
          .read(settingsViewModelProvider.notifier)
          .disconnect(revokeSecureSettings: true);
      expect(control.calls, contains('disconnect:true'));
      final ui = c.read(settingsViewModelProvider);
      expect(ui.control.connected, isFalse);
      expect(ui.control.secureSettingsGranted, isFalse);
    });
  });

  group('폴링 → 스트림', () {
    test('기기 시간대 이벤트만으로 스냅샷이 바뀐다 (refresh 없음)', () async {
      final platform = FakeDevicePlatform();
      final c = await _loaded(_Deps(platform: platform));
      expect(c.read(shipStateProvider).snapshot!.systemZone, 'Asia/Seoul');
      platform.setDeviceTz(const DeviceTz(
          zoneId: 'Asia/Dubai', offsetMinutes: 240, autoTimeZone: 0));
      await _settle();
      final s = c.read(shipStateProvider).snapshot!;
      expect(s.systemZone, 'Asia/Dubai');
      expect(s.systemOffsetMinutes, 240);
      expect(s.autoTimeZone, 0);
    });

    test('설정 저장소 쓰기가 스트림으로 화면 상태에 반영된다', () async {
      final d = _Deps();
      final c = await _loaded(d);
      await d.settings.setWidgetOpacity(30);
      await _settle();
      expect(c.read(shipStateProvider).snapshot!.widgetOpacity, 30);
    });

    test('crew 상태 이벤트: 백그라운드에서 대기 zone 이 적용되면 결과로 바뀌고 네이티브 로그를 가져온다', () async {
      final control = FakeDeviceTzControl();
      final platform = FakeDevicePlatform.crew(control: control);
      final d = _Deps(platform: platform);
      final c = await _loaded(d);
      final n = c.read(shipStateProvider.notifier);
      await n.setOffset(600); // 미연결 → 적용 대기
      expect(
          c.read(shipStateProvider).snapshot!.status, ShipApplyStatus.waiting);

      platform.nativeLog.addAll([
        '─── 11-30 13:30:00 ───',
        'Wi-Fi 복귀 → 코드 998877 재연결',
        '✓ Etc/GMT-10 적용'
      ]);
      control.pushStatus(const ControlStatus(
        phase: ControlPhase.ready,
        lastApplyOk: true,
        lastApplyMessage: 'UTC+10 적용 (cmd)',
      ));
      await _settle();
      final s = c.read(shipStateProvider);
      expect(s.control!.connected, isTrue);
      expect(s.snapshot!.status, ShipApplyStatus.ok);
      expect(s.snapshot!.statusText, 'UTC+10 적용 (cmd)');
      expect(s.snapshot!.pendingApply, isFalse);
      expect(d.log.lines(), contains('Wi-Fi 복귀 → 코드 $kRedacted 재연결'));
      expect(s.log, contains('✓ Etc/GMT-10 적용'));
      expect(platform.nativeLog, isEmpty);
    });

    test('복귀(refresh) 때 네이티브 버퍼와 다른 isolate 의 로그를 읽는다', () async {
      final platform = FakeDevicePlatform();
      final d = _Deps(platform: platform);
      final c = await _loaded(d);
      platform.nativeLog.add('부팅 후 자동 연결');
      d.log.pendingExternal = ['위젯 콜백 줄'];
      await c.read(shipStateProvider.notifier).refresh();
      expect(d.log.reloadCalls, greaterThan(0));
      expect(c.read(shipStateProvider).log,
          allOf(contains('부팅 후 자동 연결'), contains('위젯 콜백 줄')));
    });

    test('기록 지우기는 Dart 로그와 네이티브 버퍼를 함께 비운다', () async {
      final platform = FakeDevicePlatform();
      final d = _Deps(platform: platform);
      await d.log.append(['x']);
      final c = await _loaded(d);
      c.listen(logViewModelProvider, (_, __) {});
      platform.nativeLog.add('남은 줄');
      await c.read(logViewModelProvider.notifier).clear();
      expect(c.read(logViewModelProvider).lines, isEmpty);
      expect(d.log.lines(), isEmpty);
      expect(platform.nativeLog, isEmpty);
    });

    test('PigeonDeviceTzControl: 네이티브 이벤트를 status 로 흘린다', () async {
      final events = StreamController<ControlStatusDto>.broadcast();
      final control =
          PigeonDeviceTzControl(_FakeCrewApi(), events: () => events.stream);
      final got = <ControlStatus>[];
      final sub = control.status.listen(got.add);
      events.add(_dto(phase: ControlPhaseDto.waiting, pending: 'Etc/GMT-9'));
      events.add(_dto(lastOk: true, lastMessage: 'ok'));
      await _settle();
      expect(
          got.map((s) => s.phase), [ControlPhase.waiting, ControlPhase.ready]);
      expect(got.first.pendingZoneId, 'Etc/GMT-9');
      expect(got.last.lastApplyOk, isTrue);
      await sub.cancel();
      expect(events.hasListener, isFalse);
      await events.close();
    });

    test('Crew/Guide: 시간대 이벤트·drainNativeLog 는 HostDeviceApi 로', () async {
      final tz = StreamController<DeviceTzDto>.broadcast();
      final host = _FakeHost();
      const android = PlatformCapabilities(
          deviceTzControl: false, platform: 'android', flavor: 'store');
      final guide =
          GuideDevicePlatform(android, host: host, tzEvents: () => tz.stream);
      final got = <DeviceTz>[];
      final sub = guide.deviceTzChanges.listen(got.add);
      tz.add(DeviceTzDto(zoneId: 'Asia/Tokyo', offsetMinutes: 540));
      await _settle();
      expect(got.single.zoneId, 'Asia/Tokyo');
      expect(await guide.drainNativeLog(), ['네이티브 줄']);
      await sub.cancel();

      const ios = PlatformCapabilities(
          deviceTzControl: false, platform: 'ios', flavor: 'ios');
      // M7: iOS 도 네이티브 시간대 이벤트(NSSystemTimeZoneDidChange)를 듣는다
      final iosGuide =
          GuideDevicePlatform(ios, host: host, tzEvents: () => tz.stream);
      final iosGot = <DeviceTz>[];
      final iosSub = iosGuide.deviceTzChanges.listen(iosGot.add);
      tz.add(DeviceTzDto(zoneId: 'Asia/Seoul', offsetMinutes: 540));
      await _settle();
      expect(iosGot.single.zoneId, 'Asia/Seoul');
      await iosSub.cancel();

      const other = PlatformCapabilities(
          deviceTzControl: false, platform: 'web', flavor: 'web');
      final otherGuide = GuideDevicePlatform(other, host: host, tzEvents: () {
        fail('android·ios 가 아니면 시간대 이벤트 채널이 없다');
      });
      expect(await otherGuide.deviceTzChanges.isEmpty, isTrue);

      const crewCaps = PlatformCapabilities(
          deviceTzControl: true, platform: 'android', flavor: 'crew');
      final crew = CrewDevicePlatform(crewCaps,
          host: host,
          crew: _FakeCrewApi(),
          tzEvents: () => tz.stream,
          statusEvents: () => const Stream.empty());
      expect(await crew.drainNativeLog(), ['네이티브 줄']);
      expect(host.drains, 2);
      await tz.close();
    });
  });

  group('설정 화면 (경고·연결 해제 다이얼로그)', () {
    Future<(_Deps, FakeDeviceTzControl)> pump(WidgetTester tester,
        {ControlStatus initial = const ControlStatus(
            phase: ControlPhase.ready,
            via: '127.0.0.1:5555',
            secureSettingsGranted: true),
        bool wifi = true}) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final control = FakeDeviceTzControl(initial: initial);
      final d = _Deps(
          platform: FakeDevicePlatform.crew(control: control), wifi: wifi);
      await tester.pumpWidget(
          ProviderScope(overrides: d.overrides, child: const ShipTimeApp()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.byKey(const ValueKey('tab-settings')));
      await tester.pump(const Duration(milliseconds: 300));
      return (d, control);
    }

    Future<void> unmount(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 4));
    }

    /// 설정 › 고급 설정 (연결 상세 · 해제)
    Future<void> openAdvanced(WidgetTester tester) async {
      await tester
          .ensureVisible(find.byKey(const ValueKey('settings-advanced')));
      await tester.tap(find.byKey(const ValueKey('settings-advanced')));
      await tester.pumpAndSettle();
    }

    testWidgets('"Wi-Fi 없이도 동작" 켜기: 경고 → 취소하면 그대로, 확인하면 켠다', (tester) async {
      final (_, control) = await pump(tester);
      final sw = find.byKey(const ValueKey('crew-no-wifi'));
      final swState =
          find.descendant(of: sw, matching: find.byType(DorosSwitch));
      await tester.ensureVisible(sw);
      expect(find.descendant(of: sw, matching: find.text('Wi‑Fi 없이도 바꾸기 (실험)')),
          findsOneWidget);
      expect(tester.widget<DorosSwitch>(swState).value, isFalse);

      await tester.tap(sw);
      await tester.pumpAndSettle();
      expect(find.text('ADB 포트(5555)를 열까요?'), findsOneWidget);
      expect(find.textContaining('같은 Wi-Fi'), findsWidgets);
      await tester.tap(find.text('취소'));
      await tester.pumpAndSettle();
      expect(control.calls.where((c) => c.startsWith('setOptions')), isEmpty);

      await tester.tap(sw);
      await tester.pumpAndSettle();
      await tester.tap(find.text('위험을 알고 켜기'));
      await tester.pumpAndSettle();
      expect(control.calls, contains('setOptions:null:true'));
      expect(tester.widget<DorosSwitch>(swState).value, isTrue);

      // 끌 때는 경고 없이 바로
      await tester.tap(sw);
      await tester.pumpAndSettle();
      expect(find.text('ADB 포트(5555)를 열까요?'), findsNothing);
      expect(control.calls.last, 'setOptions:null:false');
      await unmount(tester);
    });

    testWidgets('연결 해제: 확인 다이얼로그에서 보안 설정 권한 회수를 고른다', (tester) async {
      final (_, control) = await pump(tester);
      await openAdvanced(tester);
      await tester.tap(find.text('연결 해제'));
      await tester.pumpAndSettle();
      expect(find.text('연결을 해제할까요?'), findsOneWidget);
      await tester.tap(find.text('보안 설정 권한도 돌려주기'));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, '연결 해제'));
      await tester.pumpAndSettle();
      expect(control.calls, contains('disconnect:true'));
      expect(find.text('연결 해제'), findsNothing);
      await unmount(tester);
    });

    testWidgets('Wi-Fi 상태 줄은 connectivity_plus 스트림을 따른다', (tester) async {
      await pump(tester,
          initial: const ControlStatus(
              phase: ControlPhase.idle, wifiConnected: true),
          wifi: false);
      expect(find.text('연결이 끊겼어요'), findsOneWidget);
      expect(find.textContaining('Wi‑Fi에 연결되면 다시 연결할게요'), findsOneWidget);
      await openAdvanced(tester);
      expect(find.text('미연결 (Wi-Fi 없음)'), findsOneWidget);
      await unmount(tester);
    });
  });
}
