import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';

import '../core/widget/widget_snapshot.dart';

/// iOS 앱 · WidgetKit 확장이 함께 쓰는 App Group (Runner.entitlements · DorosWidget.entitlements 와 같은 값).
/// `home_widget` 은 이 그룹의 `UserDefaults(suiteName:)` 에 [WidgetKeys] 를 저장한다.
const String kIosAppGroupId = 'group.com.rimzi.doros';

/// WidgetKit 위젯 kind (ios/DorosWidget/DorosWidget.swift 의 `DorosWidgetKind.main`)
const String kIosWidgetKind = 'DorosWidget';

/// iOS 위젯 ± 버튼이 위젯 확장에서 바로 반영하고 App Group 에 쌓아 두는 오프셋 변화(분).
/// 앱이 뜨거나 돌아올 때 [WidgetBridge.takePendingAdjust] 로 가져가 설정에 반영한다
/// (ios/DorosWidget/DorosAdjustIntent.swift 의 `DorosWidgetShared.pendingDeltaKey`).
const String kWidgetPendingDeltaKey = 'pending_delta';

bool _isIos(TargetPlatform? platform) =>
    !kIsWeb && (platform ?? defaultTargetPlatform) == TargetPlatform.iOS;

/// iOS 에서 `home_widget` 이 App Group 을 쓰도록 한다 (Android 는 아무것도 안 함).
/// saveWidgetData · registerInteractivityCallback 전에 isolate 마다 불러야 한다
/// (앱 isolate 와 위젯 백그라운드 isolate 는 Dart 정적 값을 공유하지 않는다).
Future<void> ensureHomeWidgetAppGroup({TargetPlatform? platform}) async {
  if (!_isIos(platform)) return;
  await HomeWidget.setAppGroupId(kIosAppGroupId);
}

/// 홈 화면 위젯에 [WidgetSnapshot] 을 써 넣고 다시 그리게 한다.
/// 구현: [HomeWidgetBridge](Android · iOS), [NoopWidgetBridge](그 밖), [FakeWidgetBridge](테스트)
abstract class WidgetBridge {
  Future<void> push(WidgetSnapshot snapshot);

  /// 위젯이 앱 없이 먼저 반영해 둔 오프셋 변화(분)를 가져오고 0 으로 비운다 (없으면 0).
  Future<int> takePendingAdjust();
}

/// `home_widget` 구현. 키는 [WidgetKeys].
/// - Android: 네이티브 ShipTimeWidget.kt 가 읽는다.
/// - iOS: App Group [kIosAppGroupId] 에 쓰고 WidgetKit [kIosWidgetKind] 타임라인을 다시 읽게 한다
///   (ios/DorosWidget/DorosWidget.swift 의 `DorosSnapshot` 이 같은 키를 읽는다).
class HomeWidgetBridge implements WidgetBridge {
  /// [platform] 은 테스트용 (기본: [defaultTargetPlatform])
  const HomeWidgetBridge({this.platform});

  final TargetPlatform? platform;

  /// 패키지 ID(crew 는 .crew)와 상관없이 클래스 이름으로 찾는다
  static const androidProviders = [
    'com.rimzi.doros.ShipTimeWidget',
    'com.rimzi.doros.ShipTimeWidgetLarge',
  ];

  @override
  Future<int> takePendingAdjust() async {
    if (!_isIos(platform)) return 0;
    try {
      await ensureHomeWidgetAppGroup(platform: platform);
      final d = await HomeWidget.getWidgetData<int>(kWidgetPendingDeltaKey,
              defaultValue: 0) ??
          0;
      if (d != 0) {
        await HomeWidget.saveWidgetData<int>(kWidgetPendingDeltaKey, 0);
      }
      return d;
    } catch (e) {
      debugPrint('위젯 대기 조정 읽기 실패: $e');
      return 0;
    }
  }

  @override
  Future<void> push(WidgetSnapshot snapshot) async {
    final ios = _isIos(platform);
    if (ios) await ensureHomeWidgetAppGroup(platform: platform);
    final data = snapshot.toWidgetData();
    // 버전 키를 마지막에 써서, 네이티브가 v 를 본 순간 나머지 키가 이미 있도록 한다
    for (final e in data.entries) {
      if (e.key == WidgetKeys.version) continue;
      await HomeWidget.saveWidgetData<Object>(e.key, e.value);
    }
    await HomeWidget.saveWidgetData<int>(WidgetKeys.version, snapshot.version);
    if (ios) {
      try {
        await HomeWidget.updateWidget(iOSName: kIosWidgetKind);
      } catch (e) {
        debugPrint('위젯 갱신 실패 ($kIosWidgetKind): $e');
      }
      return;
    }
    for (final name in androidProviders) {
      try {
        await HomeWidget.updateWidget(qualifiedAndroidName: name);
      } catch (e) {
        debugPrint('위젯 갱신 실패 ($name): $e');
      }
    }
  }
}

/// 아무것도 하지 않는다 (위젯이 없는 플랫폼)
class NoopWidgetBridge implements WidgetBridge {
  const NoopWidgetBridge();

  @override
  Future<void> push(WidgetSnapshot snapshot) async {}

  @override
  Future<int> takePendingAdjust() async => 0;
}

/// 테스트용: 마지막으로 쓴 스냅샷과 횟수를 기억한다
class FakeWidgetBridge implements WidgetBridge {
  final List<WidgetSnapshot> pushes = [];

  WidgetSnapshot? get last => pushes.isEmpty ? null : pushes.last;

  /// 다음 push 에서 던질 예외 (한 번만)
  Object? failNext;

  /// iOS 위젯이 앱 없이 먼저 반영해 둔 오프셋 변화 (테스트에서 넣는다)
  int pendingDelta = 0;

  @override
  Future<int> takePendingAdjust() async {
    final d = pendingDelta;
    pendingDelta = 0;
    return d;
  }

  @override
  Future<void> push(WidgetSnapshot snapshot) async {
    final e = failNext;
    if (e != null) {
      failNext = null;
      throw e;
    }
    pushes.add(snapshot);
  }
}

/// 실행 중인 플랫폼에 맞는 [WidgetBridge]
WidgetBridge createWidgetBridge({TargetPlatform? platform}) {
  if (kIsWeb) return const NoopWidgetBridge();
  return switch (platform ?? defaultTargetPlatform) {
    TargetPlatform.android ||
    TargetPlatform.iOS =>
      HomeWidgetBridge(platform: platform),
    _ => const NoopWidgetBridge(),
  };
}
