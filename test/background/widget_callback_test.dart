import 'package:doros/background/widget_callback.dart';
import 'package:doros/core/ship/ship_snapshot.dart';
import 'package:doros/data/settings_repository.dart';
import 'package:doros/features/watch/domain/ship_settings.dart';
import 'package:doros/platform/device_platform.dart';
import 'package:doros/platform/fake_device_platform.dart';
import 'package:doros/platform/widget_bridge.dart';
import 'package:flutter_test/flutter_test.dart';

final _now = DateTime.utc(2026, 11, 15).millisecondsSinceEpoch;

Uri _u(String delta) => Uri.parse('doros://widget/adjust?delta=$delta');

void main() {
  group('parseWidgetAdjustDelta', () {
    test('위젯 버튼 URI', () {
      expect(parseWidgetAdjustDelta(_u('60')), 60);
      expect(parseWidgetAdjustDelta(_u('-60')), -60);
      expect(parseWidgetAdjustDelta(_u('30')), 30);
      expect(parseWidgetAdjustDelta(_u('-30')), -30);
    });

    test('다른 URI·이상한 값은 무시', () {
      expect(parseWidgetAdjustDelta(null), isNull);
      expect(parseWidgetAdjustDelta(Uri.parse('homewidget://x')), isNull);
      expect(parseWidgetAdjustDelta(Uri.parse('doros://link/abc')), isNull);
      expect(parseWidgetAdjustDelta(Uri.parse('doros://widget/open')), isNull);
      expect(parseWidgetAdjustDelta(_u('abc')), isNull);
      expect(parseWidgetAdjustDelta(_u('0')), isNull);
      expect(parseWidgetAdjustDelta(_u('99999')), isNull);
    });
  });

  group('handleWidgetUri (Riverpod 없는 백그라운드 콜백)', () {
    test('store: 오프셋 저장·스냅샷, apply 없음', () async {
      final settings = InMemorySettingsRepository();
      final widgets = FakeWidgetBridge();
      final bridge = FakeShipBridge();
      final r = await handleWidgetUri(_u('60'),
          settings: settings,
          widgets: widgets,
          platform: FakeDevicePlatform(),
          bridge: bridge,
          nowMs: () => _now);
      expect(r!.ok, isTrue);
      expect(settings.shipOffset(), 600);
      expect(settings.reloadCalls, 1);
      expect(widgets.last?.offsetLabel, 'UTC+10');
      expect(widgets.last?.statusWhenMatch, '기기 시계와 같음');
      expect(bridge.mirrored.single.shipOffsetMinutes, 600);
    });

    test('먼저 reload 해서 앱이 바꾼 값 위에 더한다', () async {
      final settings = InMemorySettingsRepository()
        ..pendingExternal = const ShipSettings(shipOffsetMinutes: 0);
      await handleWidgetUri(_u('-30'),
          settings: settings,
          widgets: FakeWidgetBridge(),
          platform: FakeDevicePlatform());
      expect(settings.shipOffset(), -30);
    });

    test('범위 끝에서는 clampOffset', () async {
      final settings = InMemorySettingsRepository(
          const ShipSettings(shipOffsetMinutes: 840));
      await handleWidgetUri(_u('60'),
          settings: settings,
          widgets: FakeWidgetBridge(),
          platform: FakeDevicePlatform());
      expect(settings.shipOffset(), 840);
      final low = InMemorySettingsRepository(
          const ShipSettings(shipOffsetMinutes: -720));
      await handleWidgetUri(_u('-60'),
          settings: low,
          widgets: FakeWidgetBridge(),
          platform: FakeDevicePlatform());
      expect(low.shipOffset(), -720);
    });

    test('crew + sync: CrewControlApi.apply(zoneId, 8000ms)', () async {
      final control = FakeDeviceTzControl(
          initial: const ControlStatus(phase: ControlPhase.ready));
      final platform = FakeDevicePlatform.crew(control: control);
      final widgets = FakeWidgetBridge();
      final r = await handleWidgetUri(_u('60'),
          settings: InMemorySettingsRepository(),
          widgets: widgets,
          platform: platform,
          nowMs: () => _now);
      expect(control.calls, ['apply:Etc/GMT-10']);
      expect(r!.status, ShipApplyStatus.ok);
      expect(kWidgetApplyBudget, const Duration(milliseconds: 8000));
      expect(widgets.pushes.map((w) => w.statusWhenMismatch),
          ['적용 중…', '기기 시계와 다름']);
      expect((await platform.currentDeviceTz()).offsetMinutes, 600);
    });

    test('crew + sync 꺼짐 / 30분 표시 전용: apply 없음', () async {
      final control = FakeDeviceTzControl(
          initial: const ControlStatus(phase: ControlPhase.ready));
      await handleWidgetUri(_u('60'),
          settings: InMemorySettingsRepository(
              const ShipSettings(syncDeviceTz: false)),
          widgets: FakeWidgetBridge(),
          platform: FakeDevicePlatform.crew(control: control));
      await handleWidgetUri(_u('30'),
          settings: InMemorySettingsRepository(
              const ShipSettings(shipOffsetMinutes: 60)),
          widgets: FakeWidgetBridge(),
          platform: FakeDevicePlatform.crew(control: control));
      expect(control.calls, isEmpty);
    });

    test('crew 미연결: 적용 대기, 위젯 "적용 대기"', () async {
      final widgets = FakeWidgetBridge();
      final r = await handleWidgetUri(_u('-60'),
          settings: InMemorySettingsRepository(),
          widgets: widgets,
          platform: FakeDevicePlatform.crew());
      expect(r!.status, ShipApplyStatus.waiting);
      expect(widgets.last?.statusWhenMismatch, '적용 대기');
    });

    test('apply 예외·위젯 실패도 콜백을 죽이지 않는다', () async {
      final control = FakeDeviceTzControl(
          initial: const ControlStatus(phase: ControlPhase.ready))
        ..failNextApply = StateError('binder');
      final widgets = FakeWidgetBridge()..failNext = StateError('io');
      final settings = InMemorySettingsRepository();
      final r = await handleWidgetUri(_u('60'),
          settings: settings,
          widgets: widgets,
          platform: FakeDevicePlatform.crew(control: control));
      expect(r!.ok, isFalse);
      expect(r.status, ShipApplyStatus.fail);
      expect(settings.shipOffset(), 600);
      expect(widgets.last?.statusWhenMismatch, '적용 실패');
    });

    test('우리 URI 가 아니면 아무것도 하지 않는다', () async {
      final settings = InMemorySettingsRepository();
      final r = await handleWidgetUri(Uri.parse('doros://widget/open'),
          settings: settings,
          widgets: FakeWidgetBridge(),
          platform: FakeDevicePlatform());
      expect(r, isNull);
      expect(settings.reloadCalls, 0);
    });
  });
}
