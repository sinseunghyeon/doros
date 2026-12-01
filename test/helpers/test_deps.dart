import 'package:doros/app/providers.dart';
import 'package:doros/core/entitlements/entitlements.dart';
import 'package:doros/data/diagnostic_log_repository.dart';
import 'package:doros/data/settings_repository.dart';
import 'package:doros/platform/device_platform.dart';
import 'package:doros/platform/fake_device_platform.dart';
import 'package:doros/platform/location_source.dart';
import 'package:doros/platform/widget_bridge.dart';
import 'package:doros/platform/wifi_status.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// 2026-11-15 00:00 UTC (선박 UTC+9 기준 2026-11-15 09:00)
final kTestNowMs = DateTime.utc(2026, 11, 15).millisecondsSinceEpoch;

/// 1.5단계 테스트 공용 의존성 묶음
class TestDeps {
  TestDeps({
    DevicePlatform? platform,
    InMemorySettingsRepository? settings,
    this.entitlements,
    int Function()? now,
    FakeLocationSource? location,
  })  : platform = platform ?? FakeDevicePlatform(),
        location = location ?? FakeLocationSource(),
        settings = settings ?? InMemorySettingsRepository(),
        now = now ?? (() => kTestNowMs);

  final DevicePlatform platform;
  final InMemorySettingsRepository settings;
  final Entitlements? entitlements;
  final int Function() now;

  /// 위치 (Phase 2). 테스트에서 실제 geolocator 를 부르지 않도록 항상 가짜
  final FakeLocationSource location;
  final bridge = FakeShipBridge();
  final log = InMemoryDiagnosticLogRepository();
  final widgets = FakeWidgetBridge();

  List<Override> get overrides => [
        devicePlatformProvider.overrideWithValue(platform),
        shipBridgeProvider.overrideWithValue(bridge),
        settingsRepositoryProvider.overrideWithValue(settings),
        diagnosticLogRepositoryProvider.overrideWithValue(log),
        wifiStatusSourceProvider.overrideWithValue(FakeWifiStatusSource()),
        widgetBridgeProvider.overrideWithValue(widgets),
        nowMsProvider.overrideWithValue(now),
        locationSourceProvider.overrideWithValue(location),
        if (entitlements != null)
          entitlementsProvider.overrideWithValue(entitlements!),
      ];

  ProviderContainer container() {
    final c = ProviderContainer(overrides: overrides);
    addTearDown(c.dispose);
    return c;
  }
}

/// shipStateProvider 를 만들고 첫 조회가 끝날 때까지 기다린다
Future<void> loadShip(ProviderContainer c) async {
  c.listen(shipStateProvider, (_, __) {});
  await c.read(shipStateProvider.notifier).refresh();
}

/// 앱을 내리고 남은 타이머를 흘려보낸다
Future<void> unmountApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 4));
}
