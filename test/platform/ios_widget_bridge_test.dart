import 'package:doros/background/widget_callback.dart';
import 'package:doros/core/widget/widget_snapshot.dart';
import 'package:doros/platform/widget_bridge.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// M7: iOS WidgetKit 확장으로 가는 home_widget 호출 순서 (App Group → 저장 → iOSName 갱신)
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('home_widget');
  late List<MethodCall> calls;

  setUp(() {
    calls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return true;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  final now = DateTime.utc(2026, 11, 15).millisecondsSinceEpoch;
  WidgetSnapshot snapshot() => buildWidgetSnapshot(
        shipOffset: 240,
        widgetOpacity: 90,
        deviceTzControl: false,
        syncDeviceTz: true,
        nowMs: now,
        ddayTitle: '부산',
        ddayDate: '2026-11-18',
      );

  Map<String, Object?> args(MethodCall c) =>
      Map<String, Object?>.from(c.arguments as Map);

  group('HomeWidgetBridge (iOS)', () {
    test('setAppGroupId → v1 키 저장(v 마지막) → updateWidget(iOSName: DorosWidget)',
        () async {
      final s = snapshot();
      await const HomeWidgetBridge(platform: TargetPlatform.iOS).push(s);

      expect(calls.first.method, 'setAppGroupId');
      expect(args(calls.first)['groupId'], 'group.com.sinseunghyeon.doros');
      expect(kIosAppGroupId, 'group.com.sinseunghyeon.doros');

      final saves = calls.where((c) => c.method == 'saveWidgetData').toList();
      final saved = {for (final c in saves) args(c)['id']: args(c)['data']};
      expect(saved.keys.toSet(), WidgetKeys.all.toSet());
      expect(args(saves.last)['id'], WidgetKeys.version);
      expect(saved['v'], 1);
      expect(saved['offset_label'], 'UTC+4');
      expect(saved['clock_zone'], 'Etc/GMT-4');
      expect(saved['header'], 'D-3 부산');
      expect(saved['status_match'], '기기 시계와 같음');
      expect(saved['status_mismatch'], '기기 시계와 다름');
      expect(saved['opacity'], 90);
      expect(saved['dday_slots'], s.ddaySlotsJson);
      expect(saved['people'], '[]');

      final updates = calls.where((c) => c.method == 'updateWidget').toList();
      expect(updates, hasLength(1));
      expect(args(updates.single)['ios'], 'DorosWidget');
      expect(args(updates.single)['qualifiedAndroidName'], isNull);
      expect(calls.last.method, 'updateWidget');
    });

    test('Android 는 App Group 없이 Provider 클래스 이름으로 갱신', () async {
      await const HomeWidgetBridge(platform: TargetPlatform.android)
          .push(snapshot());
      expect(calls.where((c) => c.method == 'setAppGroupId'), isEmpty);
      final updates = calls.where((c) => c.method == 'updateWidget').toList();
      expect(updates.map((c) => args(c)['qualifiedAndroidName']),
          HomeWidgetBridge.androidProviders);
      expect(updates.every((c) => args(c)['ios'] == null), isTrue);
    });

    test('updateWidget 이 실패해도 push 는 끝난다', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        if (call.method == 'updateWidget') {
          throw PlatformException(code: '-3');
        }
        return true;
      });
      await const HomeWidgetBridge(platform: TargetPlatform.iOS)
          .push(snapshot());
      expect(calls.last.method, 'updateWidget');
    });

    test('createWidgetBridge: iOS·Android 는 home_widget, 그 밖은 Noop', () {
      expect(createWidgetBridge(platform: TargetPlatform.iOS),
          isA<HomeWidgetBridge>());
      expect(createWidgetBridge(platform: TargetPlatform.android),
          isA<HomeWidgetBridge>());
      expect(createWidgetBridge(platform: TargetPlatform.linux),
          isA<NoopWidgetBridge>());
    });
  });

  group('registerDorosWidgetCallback', () {
    test('iOS: setAppGroupId 다음 registerBackgroundCallback(dispatcher, callback)',
        () async {
      await registerDorosWidgetCallback(platform: TargetPlatform.iOS);
      expect(calls.map((c) => c.method),
          ['setAppGroupId', 'registerBackgroundCallback']);
      expect(args(calls.first)['groupId'], kIosAppGroupId);
      final handles = calls[1].arguments as List;
      expect(handles, hasLength(2));
      expect(handles.every((h) => h is int), isTrue,
          reason: '콜백 핸들이 있어야 iOS 헤드리스 엔진이 Dart 를 찾는다');
    });

    test('Android: App Group 없이 등록', () async {
      await registerDorosWidgetCallback(platform: TargetPlatform.android);
      expect(calls.map((c) => c.method), ['registerBackgroundCallback']);
    });

    test('그 밖의 플랫폼은 등록하지 않는다', () async {
      await registerDorosWidgetCallback(platform: TargetPlatform.macOS);
      expect(calls, isEmpty);
    });

    test('등록 실패는 삼킨다 (앱은 뜬다)', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        throw PlatformException(code: '-7');
      });
      await registerDorosWidgetCallback(platform: TargetPlatform.iOS);
    });
  });

  group('iOS AppIntent URI (DorosAdjustIntent 와 같은 값)', () {
    test('-1시간 / +1시간 / ±30분', () {
      for (final d in [-60, 60, -30, 30]) {
        expect(
            parseWidgetAdjustDelta(
                Uri.parse('doros://widget/adjust?delta=$d')),
            d);
      }
    });

    test('위젯 탭(앱 열기) URI 는 콜백이 무시한다', () async {
      final open = Uri.parse('doros://widget/open?homeWidget');
      expect(parseWidgetAdjustDelta(open), isNull);
      await dorosWidgetBackgroundCallback(open);
      expect(calls, isEmpty);
    });
  });
}
