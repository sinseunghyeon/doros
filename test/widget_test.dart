import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:doros/app.dart';
import 'package:doros/app/providers.dart';
import 'package:doros/core/ship/ship_snapshot.dart';
import 'package:doros/pages/home_view_model.dart';
import 'package:doros/pages/log_view_model.dart';
import 'package:doros/pages/settings_view_model.dart';
import 'package:doros/platform/crew_device_platform.dart';
import 'package:doros/platform/device_platform.dart';
import 'package:doros/platform/device_platform_factory.dart';
import 'package:doros/platform/fake_device_platform.dart';
import 'package:doros/platform/guide_device_platform.dart';
import 'package:doros/platform/pigeon/doros_platform.g.dart';
import 'package:doros/platform/pigeon_mappers.dart';
import 'package:doros/platform/ship_bridge.dart';
import 'package:doros/ui.dart';

/// 2026-11-15 00:00 UTC
final _now = DateTime.utc(2026, 11, 15).millisecondsSinceEpoch;

ShipSnapshotDto _dto({
  int offsetMinutes = 540,
  String label = 'UTC+9',
  String? zoneId = 'Etc/GMT-9',
  bool systemSupported = true,
  String ddayTitle = '',
  String? ddayDate,
  int? ddayDays,
  String? ddayLabel,
  int widgetOpacity = 90,
  bool sync = true,
  int statusState = 0,
  String systemZone = 'Asia/Seoul',
  int systemOffsetMinutes = 540,
  bool? lastOk,
  String? lastMessage,
}) =>
    ShipSnapshotDto(
      offsetMinutes: offsetMinutes,
      label: label,
      zoneId: zoneId,
      systemSupported: systemSupported,
      ddayTitle: ddayTitle,
      ddayDate: ddayDate,
      ddayDays: ddayDays,
      ddayLabel: ddayLabel,
      widgetOpacity: widgetOpacity,
      sync: sync,
      useRoot: false,
      rootVerified: null,
      statusState: statusState,
      statusText: '',
      systemZone: systemZone,
      systemOffsetMinutes: systemOffsetMinutes,
      autoTimeZone: 1,
      pendingApply: false,
      sentryEnabled: false,
      sdk: 34,
      release: '14',
      device: 'Google Pixel 8',
      lastOk: lastOk,
      lastMessage: lastMessage,
    );

ControlStatusDto _controlDto(ControlPhaseDto phase, {String? message}) =>
    ControlStatusDto(
      phase: phase,
      supported: true,
      via: phase == ControlPhaseDto.ready ? '127.0.0.1:5555' : null,
      viaLoopback: phase == ControlPhaseDto.ready,
      message: message,
      wifiConnected: true,
      pendingZoneId: phase == ControlPhaseDto.waiting ? 'Etc/GMT-9' : null,
      autoReconnect: true,
      noWifiMode: false,
      secureSettingsGranted: true,
      everConnected: true,
      wirelessDebuggingEnabled: true,
      deviceOwner: false,
    );

class _FakeHostDeviceApi extends HostDeviceApi {
  _FakeHostDeviceApi(this._caps);
  final CapabilitiesDto? _caps;

  @override
  Future<CapabilitiesDto> capabilities() async {
    final c = _caps;
    if (c == null) throw StateError('no host');
    return c;
  }
}

class _FakeShipBridgeApi extends ShipBridgeApi {
  final calls = <String>[];

  @override
  Future<ShipSnapshotDto> getSnapshot() async => _dto();

  @override
  Future<ShipSnapshotDto> adjustOffset(int deltaMinutes) async {
    calls.add('adjustOffset:$deltaMinutes');
    return _dto(
      offsetMinutes: 540 + deltaMinutes,
      label: 'UTC+10',
      zoneId: 'Etc/GMT-10',
      lastOk: true,
      lastMessage: 'UTC+10 적용 (cmd)',
    );
  }
}

ProviderContainer _container({
  DevicePlatform? platform,
  ShipBridge? bridge,
}) {
  final c = ProviderContainer(overrides: [
    devicePlatformProvider.overrideWithValue(platform ?? FakeDevicePlatform()),
    shipBridgeProvider.overrideWithValue(bridge ?? FakeShipBridge()),
  ]);
  addTearDown(c.dispose);
  return c;
}

/// shipStateProvider 를 만들고 첫 조회가 끝날 때까지 기다린다
Future<void> _load(ProviderContainer c) async {
  c.listen(shipStateProvider, (_, __) {});
  await c.read(shipStateProvider.notifier).refresh();
}

/// 앱을 내리고 고양이 깜빡임(3.2초 지연) 같은 남은 타이머를 흘려보낸다
Future<void> _unmount(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 4));
}

void main() {
  group('ShipSnapshot (타입 있는 모델)', () {
    test('기본값', () {
      const s = ShipSnapshot(offsetMinutes: 0, label: 'UTC+0');
      expect(s.sync, isTrue);
      expect(s.systemSupported, isTrue);
      expect(s.ddayDate, isNull);
      expect(s.ddayLabel, isNull);
      expect(s.widgetOpacity, 90);
      expect(s.autoTimeZone, -1);
      expect(s.status, ShipApplyStatus.none);
      expect(s.sentryEnabled, isFalse);
      expect(s.lastOk, isNull);
      expect(ShipSnapshot.minOffset, -720);
      expect(ShipSnapshot.maxOffset, 840);
    });

    test('Pigeon DTO 변환', () {
      final s = _dto(
        offsetMinutes: 90,
        label: 'UTC+1:30',
        zoneId: null,
        systemSupported: false,
        ddayTitle: '입항',
        ddayDate: '2026-12-01',
        ddayDays: 16,
        ddayLabel: 'D-16',
        widgetOpacity: 40,
        sync: false,
        statusState: 4,
        lastOk: true,
        lastMessage: 'UTC+1:30 (표시 전용)',
      ).toModel();
      expect(s.offsetMinutes, 90);
      expect(s.zoneId, isNull);
      expect(s.systemSupported, isFalse);
      expect(s.ddayTitle, '입항');
      expect(s.ddayDate, '2026-12-01');
      expect(s.ddayDays, 16);
      expect(s.ddayLabel, 'D-16');
      expect(s.widgetOpacity, 40);
      expect(s.sync, isFalse);
      expect(s.status, ShipApplyStatus.waiting);
      expect(s.lastMessage, 'UTC+1:30 (표시 전용)');
      expect(s.device, 'Google Pixel 8');
    });

    test('상태 코드 → enum (모르는 값은 none)', () {
      expect(ShipApplyStatus.fromCode(0), ShipApplyStatus.none);
      expect(ShipApplyStatus.fromCode(1), ShipApplyStatus.ok);
      expect(ShipApplyStatus.fromCode(2), ShipApplyStatus.fail);
      expect(ShipApplyStatus.fromCode(3), ShipApplyStatus.pending);
      expect(ShipApplyStatus.fromCode(4), ShipApplyStatus.waiting);
      expect(ShipApplyStatus.fromCode(9), ShipApplyStatus.none);
      expect(ShipApplyStatus.fromCode(-1), ShipApplyStatus.none);
    });

    test('systemMatches 는 분 단위 시스템 오프셋과 비교', () {
      ShipSnapshot s(int o, int sys) =>
          ShipSnapshot(offsetMinutes: o, label: '', systemOffsetMinutes: sys);
      expect(s(540, 540).systemMatches, isTrue);
      expect(s(-180, -180).systemMatches, isTrue);
      expect(s(540, 570).systemMatches, isFalse);
      expect(s(570, 570).systemMatches, isTrue);
    });

    test('copyWith 로 디데이·직전 결과 지우기', () {
      final s = _dto(
        ddayTitle: '입항',
        ddayDate: '2026-12-01',
        ddayDays: 16,
        ddayLabel: 'D-16',
        lastOk: true,
        lastMessage: 'x',
      ).toModel();
      final c = s.copyWith(clearDday: true, clearLast: true);
      expect(c.ddayDate, isNull);
      expect(c.ddayLabel, isNull);
      expect(c.ddayTitle, '');
      expect(c.lastOk, isNull);
      expect(c.lastMessage, isNull);
      expect(c.offsetMinutes, 540);
    });
  });

  group('플랫폼 모델', () {
    test('DeviceTz · Capabilities DTO 변환과 동등성', () {
      final tz =
          DeviceTzDto(zoneId: 'Asia/Seoul', offsetMinutes: 540).toModel();
      expect(tz, const DeviceTz(zoneId: 'Asia/Seoul', offsetMinutes: 540));
      expect(tz.autoTimeZone, isNull);
      final caps = CapabilitiesDto(
              deviceTzControl: true, platform: 'android', flavor: 'crew')
          .toModel();
      expect(
          caps,
          const PlatformCapabilities(
              deviceTzControl: true, platform: 'android', flavor: 'crew'));
    });

    test('ControlStatus DTO 변환', () {
      final ready = _controlDto(ControlPhaseDto.ready).toModel();
      expect(ready.phase, ControlPhase.ready);
      expect(ready.connected, isTrue);
      expect(ready.needsPairing, isFalse);
      expect(ready.via, '127.0.0.1:5555');
      expect(ready.viaLoopback, isTrue);
      expect(ready.noWifiMode, isFalse);
      expect(ready.secureSettingsGranted, isTrue);

      final pair = _controlDto(ControlPhaseDto.needsPairing).toModel();
      expect(pair.connected, isFalse);
      expect(pair.needsPairing, isTrue);

      final waiting = _controlDto(ControlPhaseDto.waiting).toModel();
      expect(waiting.phase, ControlPhase.waiting);
      expect(waiting.pendingZoneId, 'Etc/GMT-9');

      final failed =
          _controlDto(ControlPhaseDto.failed, message: 'ECONNREFUSED')
              .toModel();
      expect(failed.phase, ControlPhase.failed);
      expect(failed.message, 'ECONNREFUSED');

      expect(ControlStatus.unsupported.supported, isFalse);
      expect(ControlStatus.unsupported.connected, isFalse);
    });

    test('createDevicePlatform: crew 는 Crew, store 는 Guide, 실패하면 Guide',
        () async {
      final crew = await createDevicePlatform(
          host: _FakeHostDeviceApi(CapabilitiesDto(
              deviceTzControl: true, platform: 'android', flavor: 'crew')));
      expect(crew, isA<CrewDevicePlatform>());
      expect(crew.control, isNotNull);
      expect(crew.capabilities.flavor, 'crew');

      final store = await createDevicePlatform(
          host: _FakeHostDeviceApi(CapabilitiesDto(
              deviceTzControl: false, platform: 'android', flavor: 'store')));
      expect(store, isA<GuideDevicePlatform>());
      expect(store.control, isNull);

      final broken = await createDevicePlatform(host: _FakeHostDeviceApi(null));
      expect(broken, isA<GuideDevicePlatform>());
      expect(broken.capabilities.deviceTzControl, isFalse);
    });

    test('PigeonShipBridge 는 DTO 를 ShipSnapshot 으로 바꾼다', () async {
      final api = _FakeShipBridgeApi();
      final bridge = PigeonShipBridge(api: api);
      final s = await bridge.snapshot();
      expect(s.offsetMinutes, 540);
      expect(s.label, 'UTC+9');
      final a = await bridge.adjust(60);
      expect(api.calls, ['adjustOffset:60']);
      expect(a.offsetMinutes, 600);
      expect(a.lastOk, isTrue);
      expect(a.lastMessage, 'UTC+10 적용 (cmd)');
    });
  });

  group('Fake 플랫폼', () {
    test('FakeDevicePlatform 기본은 store (control 없음)', () async {
      final p = FakeDevicePlatform();
      expect(p.capabilities.deviceTzControl, isFalse);
      expect(p.control, isNull);
      expect((await p.currentDeviceTz()).offsetMinutes, 540);
      await p.openDateSettings();
      expect(p.openDateSettingsCalls, 1);
    });

    test('FakeDevicePlatform.crew 는 제어를 가진다', () async {
      final p = FakeDevicePlatform.crew();
      final control = p.control! as FakeDeviceTzControl;
      final events = <ControlStatus>[];
      final sub = control.status.listen(events.add);
      final s = await control.connect();
      expect(s.connected, isTrue);
      final r = await control.apply('Etc/GMT-9');
      expect(r.ok, isTrue);
      await control.disconnect();
      await Future<void>.delayed(Duration.zero);
      expect(
          events.map((e) => e.phase), [ControlPhase.ready, ControlPhase.idle]);
      expect(control.calls, ['connect', 'apply:Etc/GMT-9', 'disconnect:false']);
      await sub.cancel();
    });

    test('FakeShipBridge: 오프셋은 범위 안·30분 단위, 디데이 계산', () async {
      final b = FakeShipBridge(nowMs: () => _now);
      expect((await b.adjust(60)).label, 'UTC+10');
      expect((await b.setOffset(10000)).offsetMinutes, 840);
      expect((await b.setOffset(-10000)).offsetMinutes, -720);
      final h = await b.setOffset(90);
      expect(h.label, 'UTC+1:30');
      expect(h.zoneId, isNull);
      expect(h.systemSupported, isFalse);
      await b.setOffset(0);
      final d = await b.setDday('입항', '2026-12-01');
      expect(d.ddayDays, 16);
      expect(d.ddayLabel, 'D-16');
      final cleared = await b.setDday('', null);
      expect(cleared.ddayDate, isNull);
      expect(cleared.ddayLabel, isNull);
      expect(() => b.setDday('x', '2026-02-30'), throwsArgumentError);
    });
  });

  group('Riverpod ViewModel (ProviderContainer override)', () {
    test('ShipControllerNotifier: 첫 조회 → 스냅샷·로그', () async {
      final bridge = FakeShipBridge(logText: 'a\nb\n');
      final c = _container(bridge: bridge);
      expect(c.read(shipStateProvider).snapshot, isNull);
      await _load(c);
      final s = c.read(shipStateProvider);
      expect(s.snapshot?.offsetMinutes, 540);
      expect(s.log, 'a\nb\n');
      expect(s.busy, isFalse);
      expect(s.control, isNull);
    });

    test('adjust: busy 처리, 결과 토스트', () async {
      final c = _container();
      await _load(c);
      final toasts = <ToastMsg?>[];
      c.listen(toastProvider, (_, next) => toasts.add(next));
      final busy = <bool>[];
      c.listen(shipStateProvider, (_, next) => busy.add(next.busy));
      await c.read(shipStateProvider.notifier).adjust(60);
      expect(c.read(shipStateProvider).snapshot?.offsetMinutes, 600);
      expect(busy.first, isTrue);
      expect(busy.last, isFalse);
      expect(toasts.single?.msg, '선박 시간 UTC+10 (표시 전용)');
      expect(toasts.single?.error, isFalse);
    });

    test('오류는 오류 토스트로', () async {
      final bridge = FakeShipBridge();
      final c = _container(bridge: bridge);
      await _load(c);
      final toasts = <ToastMsg?>[];
      c.listen(toastProvider, (_, next) => toasts.add(next));
      bridge.failNext = StateError('boom');
      await c.read(shipStateProvider.notifier).setOffset(600);
      expect(toasts.single?.error, isTrue);
      expect(toasts.single?.msg, contains('boom'));
      expect(c.read(shipStateProvider).busy, isFalse);
    });

    test('HomeViewModel: adjust 는 고양이를 움직이고 오프셋을 바꾼다', () async {
      final c = _container();
      await _load(c);
      c.listen(homeViewModelProvider, (_, __) {});
      final before = c.read(homeViewModelProvider);
      expect(before.bumpTick, 0);
      expect(before.catLine, HomeViewModel.initialCatLine);
      expect(before.bubble, HomeViewModel.initialCatLine);
      await c.read(homeViewModelProvider.notifier).adjust(-30);
      final after = c.read(homeViewModelProvider);
      expect(after.bumpTick, 1);
      expect(HomeViewModel.catLines, contains(after.catLine));
      expect(after.snapshot?.offsetMinutes, 510);
      expect(after.atMin, isFalse);
      await c.read(homeViewModelProvider.notifier).setOffset(-720);
      expect(c.read(homeViewModelProvider).atMin, isTrue);
      // 공유 상태가 바뀌어도 말풍선은 유지
      expect(c.read(homeViewModelProvider).catLine, after.catLine);
    });

    test('SettingsViewModel: store 는 제어 없음', () async {
      final c = _container();
      await _load(c);
      c.listen(settingsViewModelProvider, (_, __) {});
      final ui = c.read(settingsViewModelProvider);
      expect(ui.hasControl, isFalse);
      expect(ui.control.supported, isFalse);
      expect(ui.canUseControl, isFalse);
      expect(await c.read(settingsViewModelProvider.notifier).connect(),
          ConnectOutcome.failed);
    });

    test('SettingsViewModel: crew 연결·페어링 흐름', () async {
      final control = FakeDeviceTzControl(
        initial: const ControlStatus(phase: ControlPhase.idle),
        connectResult: const ControlStatus(phase: ControlPhase.needsPairing),
        pairingStart: (started: false, reason: 'notification_denied'),
        pairingPort: 37123,
      );
      final c = _container(platform: FakeDevicePlatform.crew(control: control));
      await _load(c);
      c.listen(settingsViewModelProvider, (_, __) {});
      final toasts = <ToastMsg?>[];
      c.listen(toastProvider, (_, next) => toasts.add(next));
      final vm = c.read(settingsViewModelProvider.notifier);

      expect(c.read(settingsViewModelProvider).hasControl, isTrue);
      expect(c.read(settingsViewModelProvider).canUseControl, isTrue);

      expect(await vm.connect(), ConnectOutcome.needsPairing);
      expect(toasts.last?.msg, '페어링이 필요합니다');
      expect(await vm.startNotificationPairing(), isTrue);
      expect(await vm.discoverPairingPort(), 37123);

      await vm.pairManual(port: 0, code: '123');
      expect(toasts.last?.msg, '포트와 6자리 코드를 확인하세요');

      await vm.pairManual(port: 37123, code: '123456');
      expect(toasts.last?.msg, '페어링·연결 완료');
      expect(c.read(settingsViewModelProvider).control.connected, isTrue);

      await vm.setNoWifiMode(false);
      expect(c.read(settingsViewModelProvider).control.noWifiMode, isFalse);
      expect(
          control.calls,
          containsAllInOrder([
            'connect',
            'startNotificationPairing',
            'discoverPairingPort',
            'pairManual:37123:123456',
            'setOptions:null:false',
          ]));
    });

    test('LogViewModel: 줄 수·복사 머리글', () async {
      final bridge = FakeShipBridge(
          logText: List.generate(250, (i) => 'line $i').join('\n'));
      final c = _container(bridge: bridge);
      await _load(c);
      c.listen(logViewModelProvider, (_, __) {});
      final ui = c.read(logViewModelProvider);
      expect(ui.lines.length, 250);
      expect(ui.shown.length, LogUiState.maxShown);
      expect(ui.shown.first, 'line 50');
      expect(ui.copyHeader, contains('ship UTC+9'));
      await c.read(logViewModelProvider.notifier).clear();
      expect(c.read(logViewModelProvider).lines, isEmpty);
    });
  });

  group('화면 (Fake 플랫폼)', () {
    Future<FakeShipBridge> pumpApp(WidgetTester tester,
        {DevicePlatform? platform}) async {
      final bridge = FakeShipBridge();
      await tester.pumpWidget(ProviderScope(
        overrides: [
          devicePlatformProvider
              .overrideWithValue(platform ?? FakeDevicePlatform()),
          shipBridgeProvider.overrideWithValue(bridge),
        ],
        child: const ShipTimeApp(),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      return bridge;
    }

    testWidgets('3탭과 시간 탭이 그대로 보인다', (tester) async {
      final bridge = await pumpApp(tester);
      expect(find.text('도로스'), findsOneWidget);
      expect(find.text('SHIP TIME'), findsOneWidget);
      expect(find.text('시간'), findsOneWidget);
      expect(find.text('설정'), findsOneWidget);
      expect(find.text('기록'), findsOneWidget);
      expect(find.text('+1h'), findsOneWidget);
      expect(find.text('−30m'), findsOneWidget);

      await tester.tap(find.text('+1h'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(bridge.calls, contains('adjust:60'));
      expect(bridge.current.offsetMinutes, 600);
      expect(find.text('UTC+10'), findsWidgets);

      await _unmount(tester);
    });

    testWidgets('설정·기록 탭 (store: ADB 버튼 비활성)', (tester) async {
      await pumpApp(tester);
      await tester.tap(find.text('설정'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('연결 상태'), findsOneWidget);
      expect(find.text('Android 11 이상 필요'), findsOneWidget);
      final connect = tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'ADB 연결'));
      expect(connect.onPressed, isNull);

      await tester.tap(find.text('기록'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('진단 로그'), findsOneWidget);
      expect(find.text('아직 기록이 없습니다.'), findsOneWidget);

      await _unmount(tester);
    });

    testWidgets('crew: 연결됨 표시', (tester) async {
      final control = FakeDeviceTzControl(
        initial: const ControlStatus(
            phase: ControlPhase.ready,
            via: '127.0.0.1:5555',
            viaLoopback: true),
      );
      await pumpApp(tester,
          platform: FakeDevicePlatform.crew(control: control));
      await tester.tap(find.text('설정'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('연결됨 (Wi-Fi 없이도 동작)'), findsOneWidget);
      expect(find.text('다시 연결'), findsOneWidget);
      expect(find.text('연결 해제'), findsOneWidget);

      await _unmount(tester);
    });
  });

  group('ui 포맷', () {
    test('offLabel', () {
      expect(offLabel(540), 'UTC+9');
      expect(offLabel(0), 'UTC+0');
      expect(offLabel(-720), 'UTC-12');
      expect(offLabel(570), 'UTC+9:30');
      expect(offLabel(-210), 'UTC-3:30');
    });

    test('fmtTime', () {
      final t = DateTime(2026, 1, 2, 3, 4, 5);
      expect(fmtTime(t), '03:04:05');
      expect(fmtTime(t, sec: false), '03:04');
    });
  });
}
