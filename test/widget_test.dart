import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:doros/app.dart';
import 'package:doros/app/providers.dart';
import 'package:doros/core/ship/ship_snapshot.dart';
import 'package:doros/data/diagnostic_log_repository.dart';
import 'package:doros/data/settings_repository.dart';
import 'package:doros/features/watch/domain/ship_settings.dart';
import 'package:doros/features/settings/presentation/log_view_model.dart';
import 'package:doros/features/settings/presentation/settings_view_model.dart';
import 'package:doros/features/watch/presentation/time_view_model.dart';
import 'package:doros/platform/crew_device_platform.dart';
import 'package:doros/platform/device_platform.dart';
import 'package:doros/platform/device_platform_factory.dart';
import 'package:doros/platform/fake_device_platform.dart';
import 'package:doros/platform/guide_device_platform.dart';
import 'package:doros/platform/pigeon/doros_platform.g.dart';
import 'package:doros/platform/pigeon_mappers.dart';
import 'package:doros/platform/ship_bridge.dart';
import 'package:doros/platform/widget_bridge.dart';
import 'package:doros/platform/wifi_status.dart';
import 'package:doros/ui.dart';

/// 2026-11-15 00:00 UTC
final _now = DateTime.utc(2026, 11, 15).millisecondsSinceEpoch;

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
  LegacyPrefsDto? mirrored;

  @override
  Future<LegacyPrefsDto> readLegacyPrefs() async => LegacyPrefsDto(
        offsetMinutes: 570,
        hasOffset: true,
        ddayTitle: '입항',
        ddayDate: '2026-12-01',
        widgetOpacity: 40,
        sync: false,
        useRoot: true,
      );

  @override
  Future<void> mirrorLegacyPrefs(LegacyPrefsDto prefs) async {
    calls.add('mirror:${prefs.offsetMinutes}');
    mirrored = prefs;
  }

  @override
  Future<DeviceInfoDto> getDeviceInfo() async => DeviceInfoDto(
        sdk: 34,
        release: '14',
        device: 'Google Pixel 8',
        useRoot: false,
      );
}

/// 테스트 하나의 의존성 묶음
class _Deps {
  _Deps({
    DevicePlatform? platform,
    FakeShipBridge? bridge,
    InMemorySettingsRepository? settings,
    InMemoryDiagnosticLogRepository? log,
  })  : platform = platform ?? FakeDevicePlatform(),
        bridge = bridge ?? FakeShipBridge(),
        settings = settings ?? InMemorySettingsRepository(),
        log = log ?? InMemoryDiagnosticLogRepository();

  final DevicePlatform platform;
  final FakeShipBridge bridge;
  final InMemorySettingsRepository settings;
  final InMemoryDiagnosticLogRepository log;
  final widgets = FakeWidgetBridge();

  List<Override> get overrides => [
        devicePlatformProvider.overrideWithValue(platform),
        shipBridgeProvider.overrideWithValue(bridge),
        settingsRepositoryProvider.overrideWithValue(settings),
        diagnosticLogRepositoryProvider.overrideWithValue(log),
        wifiStatusSourceProvider.overrideWithValue(FakeWifiStatusSource()),
        widgetBridgeProvider.overrideWithValue(widgets),
        nowMsProvider.overrideWithValue(() => _now),
      ];
}

ProviderContainer _container(_Deps d) {
  final c = ProviderContainer(overrides: d.overrides);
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
      expect(s.lastOk, isNull);
      expect(ShipSnapshot.minOffset, -720);
      expect(ShipSnapshot.maxOffset, 840);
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
      const s = ShipSnapshot(
        offsetMinutes: 540,
        label: 'UTC+9',
        ddayTitle: '입항',
        ddayDate: '2026-12-01',
        ddayDays: 16,
        ddayLabel: 'D-16',
        lastOk: true,
        lastMessage: 'x',
      );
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

    test('PigeonShipBridge: 기존 prefs 읽기·미러·기기 정보 DTO 변환', () async {
      final api = _FakeShipBridgeApi();
      final bridge = PigeonShipBridge(api: api);
      final legacy = await bridge.readLegacy();
      expect(legacy!.hasOffset, isTrue);
      expect(legacy.settings.shipOffsetMinutes, 570);
      expect(legacy.settings.ddayTitle, '입항');
      expect(legacy.settings.ddayDate, '2026-12-01');
      expect(legacy.settings.widgetOpacity, 40);
      expect(legacy.settings.syncDeviceTz, isFalse);
      expect(legacy.settings.useRoot, isTrue);

      await bridge.mirrorLegacy(const ShipSettings(
          shipOffsetMinutes: 600, ddayTitle: '무시됨', ddayDate: ''));
      expect(api.calls, ['mirror:600']);
      expect(api.mirrored!.ddayDate, isNull);
      expect(api.mirrored!.ddayTitle, '');
      expect(api.mirrored!.sync, isTrue);

      final info = await bridge.deviceInfo();
      expect(info.device, 'Google Pixel 8');
      expect(info.sdk, 34);
      expect(info.rootVerified, isNull);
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

    test('FakeDevicePlatform.crew 는 제어를 가지고, 적용하면 기기 시간대가 바뀐다', () async {
      final p = FakeDevicePlatform.crew();
      final control = p.control! as FakeDeviceTzControl;
      final events = <ControlStatus>[];
      final sub = control.status.listen(events.add);
      final s = await control.connect();
      expect(s.connected, isTrue);
      final r = await control.apply('Etc/GMT-10');
      expect(r.ok, isTrue);
      expect((await p.currentDeviceTz()).offsetMinutes, 600);
      await control.disconnect();
      await Future<void>.delayed(Duration.zero);
      expect(
          events.map((e) => e.phase), [ControlPhase.ready, ControlPhase.idle]);
      expect(
          control.calls, ['connect', 'apply:Etc/GMT-10', 'disconnect:false']);
      final w = await control.apply('Etc/GMT-9');
      expect(w.ok, isFalse);
      expect(w.waiting, isTrue);
      await sub.cancel();
    });
  });

  group('Riverpod ViewModel (ProviderContainer override)', () {
    test('ShipControllerNotifier: 첫 조회 → 설정·기기 정보·로그 스냅샷, 위젯 갱신', () async {
      final d =
          _Deps(log: InMemoryDiagnosticLogRepository(initial: ['a', 'b']));
      final c = _container(d);
      expect(c.read(shipStateProvider).snapshot, isNull);
      await _load(c);
      final s = c.read(shipStateProvider);
      expect(s.snapshot?.offsetMinutes, 540);
      expect(s.snapshot?.label, 'UTC+9');
      expect(s.snapshot?.zoneId, 'Etc/GMT-9');
      expect(s.snapshot?.systemZone, 'Asia/Seoul');
      expect(s.snapshot?.device, 'Google Pixel 8');
      expect(s.log, 'a\nb');
      expect(s.busy, isFalse);
      expect(s.control, isNull);
      expect(d.settings.reloadCalls, greaterThan(0));
      expect(d.widgets.last?.offsetLabel, 'UTC+9');
      expect(d.widgets.last?.statusWhenMatch, '기기 시계와 같음');
    });

    test('복귀(refresh) 때 다른 isolate(위젯 콜백)가 바꾼 값을 다시 읽는다', () async {
      final d = _Deps();
      final c = _container(d);
      await _load(c);
      d.settings.pendingExternal = const ShipSettings(shipOffsetMinutes: 660);
      await c.read(shipStateProvider.notifier).refresh();
      expect(c.read(shipStateProvider).snapshot?.offsetMinutes, 660);
      expect(d.widgets.last?.offsetLabel, 'UTC+11');
    });

    test('adjust (store): Dart 가 계산·저장·위젯, 표시 전용 토스트', () async {
      final d = _Deps();
      final c = _container(d);
      await _load(c);
      final toasts = <ToastMsg?>[];
      c.listen(toastProvider, (_, next) => toasts.add(next));
      final busy = <bool>[];
      c.listen(shipStateProvider, (_, next) => busy.add(next.busy));
      await c.read(shipStateProvider.notifier).adjust(60);
      expect(c.read(shipStateProvider).snapshot?.offsetMinutes, 600);
      expect(d.settings.shipOffset(), 600);
      expect(d.widgets.last?.offsetLabel, 'UTC+10');
      expect(d.widgets.last?.clockZoneId, 'Etc/GMT-10');
      expect(d.bridge.mirrored.last.shipOffsetMinutes, 600);
      expect(busy.first, isTrue);
      expect(busy.last, isFalse);
      expect(toasts.single?.msg, '선박 시간 UTC+10 (시스템 미연동)');
      expect(toasts.single?.error, isFalse);
    });

    test('crew + sync: 오프셋 변경은 Dart 가 zone 을 정해 control.apply 를 부른다', () async {
      final control = FakeDeviceTzControl(
          initial: const ControlStatus(
              phase: ControlPhase.ready, via: '127.0.0.1:5555'));
      final d = _Deps(platform: FakeDevicePlatform.crew(control: control));
      final c = _container(d);
      await _load(c);
      final toasts = <ToastMsg?>[];
      c.listen(toastProvider, (_, next) => toasts.add(next));
      final n = c.read(shipStateProvider.notifier);

      await n.adjust(60);
      expect(control.calls, ['apply:Etc/GMT-10']);
      var s = c.read(shipStateProvider).snapshot!;
      expect(s.offsetMinutes, 600);
      expect(s.status, ShipApplyStatus.ok);
      expect(s.systemOffsetMinutes, 600);
      expect(s.systemMatches, isTrue);
      expect(toasts.last?.msg, 'Etc/GMT-10 적용');
      // 적용 중 → 결과 순서로 위젯을 두 번 쓴다
      final last2 = d.widgets.pushes.reversed.take(2).toList().reversed;
      expect(last2.map((w) => w.statusWhenMismatch), ['적용 중…', '기기 시계와 다름']);

      await n.adjust(30); // UTC+10:30 → 시스템 시간대 없음
      expect(control.calls.length, 1);
      expect(toasts.last?.msg, '선박 시간 UTC+10:30 (시스템 시간대 없음 – 표시 전용)');
      expect(d.log.lines().last, contains('표시만 함'));
      expect(c.read(shipStateProvider).snapshot!.systemSupported, isFalse);

      await n.setOffset(330); // UTC+5:30 → Asia/Kolkata
      expect(control.calls.last, 'apply:Asia/Kolkata');

      await n.setSync(false);
      await n.adjust(-60);
      expect(control.calls.length, 2);
      expect(toasts.last?.msg, '선박 시간 UTC+4:30 (시스템 미연동)');
      expect(d.widgets.last?.statusWhenMatch, '표시 전용');

      await n.setSync(true);
      await n.reapply();
      expect(control.calls.last, 'apply:Asia/Kabul');
    });

    test('crew 미연결: 적용 대기 상태와 위젯 "적용 대기"', () async {
      final control = FakeDeviceTzControl();
      final d = _Deps(platform: FakeDevicePlatform.crew(control: control));
      final c = _container(d);
      await _load(c);
      final toasts = <ToastMsg?>[];
      c.listen(toastProvider, (_, next) => toasts.add(next));
      await c.read(shipStateProvider.notifier).setOffset(600);
      final s = c.read(shipStateProvider).snapshot!;
      expect(s.status, ShipApplyStatus.waiting);
      expect(s.pendingApply, isTrue);
      expect(s.statusText, 'Etc/GMT-10 적용 대기');
      expect(toasts.last?.error, isTrue);
      expect(d.widgets.last?.statusWhenMismatch, '적용 대기');
    });

    test('오류는 오류 토스트로 (저장 실패)', () async {
      final d = _Deps();
      final c = _container(d);
      await _load(c);
      final toasts = <ToastMsg?>[];
      c.listen(toastProvider, (_, next) => toasts.add(next));
      d.settings.failNextWrite = StateError('boom');
      await c.read(shipStateProvider.notifier).setOffset(600);
      expect(toasts.single?.error, isTrue);
      expect(toasts.single?.msg, contains('boom'));
      expect(c.read(shipStateProvider).busy, isFalse);
      expect(d.settings.shipOffset(), 540);
    });

    test('디데이·불투명도·기기 오프셋 가져오기는 Dart 저장 + 위젯 즉시 갱신', () async {
      final d = _Deps(
          platform: FakeDevicePlatform(
              deviceTz:
                  const DeviceTz(zoneId: 'Asia/Kolkata', offsetMinutes: 330)));
      final c = _container(d);
      await _load(c);
      final n = c.read(shipStateProvider.notifier);
      final toasts = <ToastMsg?>[];
      c.listen(toastProvider, (_, next) => toasts.add(next));

      await n.setDday('입항', '2026-12-01');
      var s = c.read(shipStateProvider).snapshot!;
      expect(s.ddayDays, 16);
      expect(s.ddayLabel, 'D-16');
      expect(d.settings.ddayDate(), '2026-12-01');
      expect(d.widgets.last?.header, 'D-16 입항');
      expect(d.widgets.last?.ddaySlots.length, 7);
      expect(d.bridge.mirrored.last.ddayDate, '2026-12-01');

      await n.setDday('x', '2026-02-30');
      expect(toasts.last?.error, isTrue);
      expect(toasts.last?.msg, contains('날짜 형식 오류'));
      expect(d.settings.ddayDate(), '2026-12-01');

      await n.setDday('', null);
      s = c.read(shipStateProvider).snapshot!;
      expect(s.ddayDate, isNull);
      expect(d.widgets.last?.header, 'SHIP TIME');

      await n.setWidgetOpacity(140);
      expect(d.settings.widgetOpacity(), 100);
      expect(d.widgets.last?.widgetOpacity, 100);
      expect(c.read(shipStateProvider).snapshot!.widgetOpacity, 100);

      await n.adoptSystemOffset();
      expect(d.settings.shipOffset(), 330);
      expect(d.widgets.last?.offsetLabel, 'UTC+5:30');

      await n.setUseRoot(true);
      expect(d.settings.useRoot(), isTrue);
      expect(d.bridge.calls, contains('setUseRoot:true'));
      expect(c.read(shipStateProvider).snapshot!.rootVerified, isTrue);
    });

    test('TimeViewModel: adjust 는 오프셋을 바꾸고 끝값을 알려준다', () async {
      final c = _container(_Deps());
      await _load(c);
      c.listen(timeViewModelProvider, (_, __) {});
      final before = c.read(timeViewModelProvider);
      expect(before.snapshot?.offsetMinutes, 540);
      expect(before.hasControl, isFalse);
      expect(before.recommendedCity?.nameKo, '서울');
      await c.read(timeViewModelProvider.notifier).adjust(-30);
      final after = c.read(timeViewModelProvider);
      expect(after.snapshot?.offsetMinutes, 510);
      expect(after.atMin, isFalse);
      await c.read(timeViewModelProvider.notifier).setOffset(-720);
      expect(c.read(timeViewModelProvider).atMin, isTrue);
      await c.read(timeViewModelProvider.notifier).setOffset(840);
      expect(c.read(timeViewModelProvider).atMax, isTrue);
    });

    test('SettingsViewModel: store 는 제어 없음', () async {
      final c = _container(_Deps());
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
      final c = _container(
          _Deps(platform: FakeDevicePlatform.crew(control: control)));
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

    test('SettingsViewModel: 불투명도는 Dart 저장소로', () async {
      final d = _Deps();
      final c = _container(d);
      await _load(c);
      c.listen(settingsViewModelProvider, (_, __) {});
      await c.read(settingsViewModelProvider.notifier).setWidgetOpacity(35);
      expect(d.settings.widgetOpacity(), 35);
      expect(c.read(settingsViewModelProvider).snapshot?.widgetOpacity, 35);
      expect(d.widgets.last?.widgetOpacity, 35);
    });

    test('LogViewModel: 줄 수·복사 머리글', () async {
      final d = _Deps(
          log: InMemoryDiagnosticLogRepository(
              initial: List.generate(250, (i) => 'line $i')));
      final c = _container(d);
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
    Future<_Deps> pumpApp(WidgetTester tester,
        {DevicePlatform? platform}) async {
      final d = _Deps(platform: platform);
      await tester.pumpWidget(ProviderScope(
        overrides: d.overrides,
        child: const ShipTimeApp(),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      return d;
    }

    Future<void> tapTab(WidgetTester tester, String name) async {
      await tester.tap(find.byKey(ValueKey('tab-$name')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    testWidgets('항해사 4탭(시간/사람/일정/설정)과 시간 탭 조정', (tester) async {
      final d = await pumpApp(tester);
      for (final t in ['time', 'people', 'schedule', 'settings']) {
        expect(find.byKey(ValueKey('tab-$t')), findsOneWidget);
      }
      expect(find.text('기록'), findsNothing);
      expect(find.byKey(const ValueKey('ship-clock')), findsOneWidget);
      expect(find.text('+1시간'), findsOneWidget);
      expect(find.text('−30분'), findsOneWidget);

      await tester.tap(find.text('+1시간'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(d.settings.shipOffset(), 600);
      expect(d.widgets.last?.offsetLabel, 'UTC+10');
      expect(find.text('UTC+10'), findsWidgets);

      await _unmount(tester);
    });

    testWidgets('설정 (store): 기기 제어 없음 · 추천 도시 · 진단 기록 하위 화면', (tester) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpApp(tester);
      await tapTab(tester, 'settings');
      expect(find.text('연결 상태'), findsNothing);
      expect(find.widgetWithText(FilledButton, 'ADB 연결'), findsNothing);
      expect(find.text('시간대별 추천 도시'), findsOneWidget);
      expect(find.text('기기 시간대 맞추는 방법'), findsOneWidget);

      await tester.tap(find.text('진단 기록'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('log-copy')), findsOneWidget);
      expect(find.text('아직 기록이 없습니다.'), findsOneWidget);
      // 진단 기록은 설정 탭 안에서 열려 탭바가 그대로 보인다
      expect(find.byKey(const ValueKey('tab-settings')), findsOneWidget);
      // 뒤로가기 → 설정
      await tester.tap(find.byKey(const ValueKey('appbar-leading')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('log-copy')), findsNothing);
      expect(find.text('시간대별 추천 도시'), findsOneWidget);
      // 시스템 뒤로가기도 탭 안의 화면부터 닫는다
      await tester.tap(find.text('진단 기록'));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('log-copy')), findsNothing);
      expect(find.text('시간대별 추천 도시'), findsOneWidget);

      await _unmount(tester);
    });

    testWidgets('crew: 설정에 연결됨 표시', (tester) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final control = FakeDeviceTzControl(
        initial: const ControlStatus(
            phase: ControlPhase.ready,
            via: '127.0.0.1:5555',
            viaLoopback: true),
      );
      await pumpApp(tester,
          platform: FakeDevicePlatform.crew(control: control));
      await tapTab(tester, 'settings');
      expect(find.text('준비됐어요'), findsOneWidget);
      expect(find.text('연결 다시 설정'), findsOneWidget);
      expect(find.text('시간대별 추천 도시'), findsNothing);
      expect(find.text('연결 상태'), findsNothing, reason: '상세는 고급 설정에');

      await tester.tap(find.byKey(const ValueKey('settings-advanced')));
      await tester.pumpAndSettle();
      expect(find.text('연결 상태'), findsOneWidget);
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
