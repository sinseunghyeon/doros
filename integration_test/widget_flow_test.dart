// 기기(에뮬레이터)에서 도는 통합 테스트 (M6).
//
//   flutter test integration_test --flavor crew -d <serial>    # 또는 --flavor store
//   RUN_INTEGRATION=1 tool/emulator_test.sh                    # 시나리오 뒤에 같이 실행
//
// - 실제 플랫폼 채널(HostDeviceApi, Pigeon)이 붙는지
// - 위젯 ± 버튼의 Dart 경로(HomeWidgetBackgroundIntent → handleWidgetUri → ShipTimeService)가
//   실제 shared_preferences·home_widget 저장소에서 오프셋·스냅샷을 바꾸고, crew 라면 어떤 zone 을 적용하려는지
//   (기기 시간대 변경은 가짜 제어로 대신해 기기 상태를 건드리지 않는다)
// - 선택: --dart-define=DOROS_IT_APPLY=true 면 crew 의 실제 CrewControlApi.apply 로 기기 시간대를 바꾸고 확인
//
// 실제 시스템 시간대 변경을 API 33/35 에서 헤드리스로 24개 시나리오로 확인하는 것은 여전히
// tool/emulator_test.sh(crewDebug DebugCommandReceiver)가 맡는다. README "에뮬레이터 테스트" 참고.
import 'package:doros/background/widget_callback.dart';
import 'package:doros/core/widget/widget_snapshot.dart';
import 'package:doros/data/settings_repository.dart';
import 'package:doros/features/watch/application/ship_time_service.dart';
import 'package:doros/platform/device_platform.dart';
import 'package:doros/platform/device_platform_factory.dart';
import 'package:doros/platform/fake_device_platform.dart';
import 'package:doros/platform/widget_bridge.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_widget/home_widget.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const bool _realApply = bool.fromEnvironment('DOROS_IT_APPLY');

Uri _adjust(int delta) => Uri.parse('doros://widget/adjust?delta=$delta');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferencesSettingsRepository settings;
  late FakeDeviceTzControl control;
  late FakeDevicePlatform platform;

  setUp(() async {
    final prefs = await SharedPreferences.getInstance();
    settings = await SharedPreferencesSettingsRepository.open(prefs: prefs);
    await settings.setSyncDeviceTz(true);
    control = FakeDeviceTzControl(
      initial: const ControlStatus(phase: ControlPhase.ready),
    );
    platform = FakeDevicePlatform.crew(control: control);
  });

  Future<ShipActionResult?> press(int delta) => handleWidgetUri(
        _adjust(delta),
        settings: settings,
        widgets: const HomeWidgetBridge(),
        platform: platform,
      );

  Future<void> setOffset(int minutes) => ShipTimeService(
        settings: settings,
        widgets: const HomeWidgetBridge(),
        platform: platform,
      ).setOffset(minutes);

  testWidgets('실제 플랫폼 채널: capabilities·기기 시간대', (tester) async {
    final real = await createDevicePlatform();
    expect(real.capabilities.platform, 'android');
    expect(['crew', 'store'], contains(real.capabilities.flavor));
    expect(real.capabilities.deviceTzControl, real.capabilities.flavor == 'crew');
    final tz = await real.currentDeviceTz();
    expect(tz.zoneId, isNotEmpty);
    expect(await real.drainNativeLog(), isA<List<String>>());
  });

  testWidgets('위젯 ±1h 는 오프셋·스냅샷을 바꾸고 해당 zone 을 적용한다', (tester) async {
    await setOffset(9 * 60);
    expect(control.calls.last, 'apply:Etc/GMT-9');

    await press(60);
    expect(settings.shipOffset(), 10 * 60);
    expect(control.calls.last, 'apply:Etc/GMT-10');
    expect(await HomeWidget.getWidgetData<int>(WidgetKeys.version), 1);
    expect(await HomeWidget.getWidgetData<String>(WidgetKeys.offsetLabel), contains('10'));

    await press(-60);
    await press(-60);
    expect(settings.shipOffset(), 8 * 60);
    expect(control.calls.last, 'apply:Etc/GMT-8');
  });

  testWidgets('상한·하한을 넘지 않는다', (tester) async {
    await setOffset(14 * 60);
    await press(60);
    expect(settings.shipOffset(), 14 * 60);
    await setOffset(-12 * 60);
    await press(-60);
    expect(settings.shipOffset(), -12 * 60);
  });

  testWidgets('30분 단위: 실제 시간대가 있는 값만 적용, 없는 값은 표시 전용', (tester) async {
    await setOffset(9 * 60);
    await press(30);
    expect(settings.shipOffset(), 9 * 60 + 30);
    expect(control.calls.last, 'apply:Australia/Darwin');

    await setOffset(60);
    final before = control.calls.length;
    await press(30);
    expect(settings.shipOffset(), 90);
    expect(control.calls.length, before, reason: 'UTC+1:30 은 시스템 시간대가 없어 적용하지 않는다');
  });

  testWidgets('표시 전용(동기화 끔)은 오프셋만 바꾼다', (tester) async {
    await setOffset(9 * 60);
    await settings.setSyncDeviceTz(false);
    final before = control.calls.length;
    await press(60);
    expect(settings.shipOffset(), 10 * 60);
    expect(control.calls.length, before);
    await settings.setSyncDeviceTz(true);
  });

  testWidgets('우리 URI 가 아니면 아무것도 하지 않는다', (tester) async {
    await setOffset(9 * 60);
    final r = await handleWidgetUri(
      Uri.parse('doros://widget/other?delta=60'),
      settings: settings,
      widgets: const HomeWidgetBridge(),
      platform: platform,
    );
    expect(r, isNull);
    expect(settings.shipOffset(), 9 * 60);
  });

  testWidgets('crew 실제 적용 (DOROS_IT_APPLY=true 일 때만)', (tester) async {
    final real = await createDevicePlatform();
    final c = real.control;
    if (c == null) return; // store
    final service = ShipTimeService(
      settings: settings,
      widgets: const HomeWidgetBridge(),
      platform: real,
    );
    await service.setOffset(8 * 60);
    final r = await service.setOffset(9 * 60);
    expect(r.ok, isTrue, reason: r.message);
    final tz = await real.currentDeviceTz();
    expect(tz.offsetMinutes, 9 * 60);
  }, skip: !_realApply);
}
