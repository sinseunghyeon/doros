import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';

import '../core/widget/widget_snapshot.dart';

/// 홈 화면 위젯에 [WidgetSnapshot] 을 써 넣고 다시 그리게 한다.
/// 구현: [HomeWidgetBridge](Android), [NoopWidgetBridge](iOS — M7 전), [FakeWidgetBridge](테스트)
abstract class WidgetBridge {
  Future<void> push(WidgetSnapshot snapshot);
}

/// `home_widget` 구현 (Android). 키는 [WidgetKeys], 네이티브는 ShipTimeWidget.kt 가 읽는다.
class HomeWidgetBridge implements WidgetBridge {
  const HomeWidgetBridge();

  /// 패키지 ID(crew 는 .crew)와 상관없이 클래스 이름으로 찾는다
  static const androidProviders = [
    'com.sinseunghyeon.doros.ShipTimeWidget',
    'com.sinseunghyeon.doros.ShipTimeWidgetLarge',
  ];

  @override
  Future<void> push(WidgetSnapshot snapshot) async {
    final data = snapshot.toWidgetData();
    // 버전 키를 마지막에 써서, 네이티브가 v 를 본 순간 나머지 키가 이미 있도록 한다
    for (final e in data.entries) {
      if (e.key == WidgetKeys.version) continue;
      await HomeWidget.saveWidgetData<Object>(e.key, e.value);
    }
    await HomeWidget.saveWidgetData<int>(WidgetKeys.version, snapshot.version);
    for (final name in androidProviders) {
      try {
        await HomeWidget.updateWidget(qualifiedAndroidName: name);
      } catch (e) {
        debugPrint('위젯 갱신 실패 ($name): $e');
      }
    }
  }
}

/// 아무것도 하지 않는다 (iOS WidgetKit 확장·App Group 은 M7)
class NoopWidgetBridge implements WidgetBridge {
  const NoopWidgetBridge();

  @override
  Future<void> push(WidgetSnapshot snapshot) async {}
}

/// 테스트용: 마지막으로 쓴 스냅샷과 횟수를 기억한다
class FakeWidgetBridge implements WidgetBridge {
  final List<WidgetSnapshot> pushes = [];

  WidgetSnapshot? get last => pushes.isEmpty ? null : pushes.last;

  /// 다음 push 에서 던질 예외 (한 번만)
  Object? failNext;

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
WidgetBridge createWidgetBridge() =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android
        ? const HomeWidgetBridge()
        : const NoopWidgetBridge();
