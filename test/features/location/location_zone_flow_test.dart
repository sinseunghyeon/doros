import 'dart:async';

import 'package:doros/features/location/application/location_zone_flow.dart';
import 'package:doros/platform/location_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';

LocationZoneFlow _flow(FakeLocationSource src,
    {int current = 480, List<int>? applied}) {
  final f = LocationZoneFlow(
    source: src,
    currentOffset: current,
    apply: (o) async => applied?.add(o),
  );
  addTearDown(f.dispose);
  return f;
}

void main() {
  group('첫 단계', () {
    test('권한을 아직 안 물었으면 sheet-1 (설명)', () async {
      final src = FakeLocationSource();
      final f = _flow(src);
      await f.start();
      await f.idle;
      expect(f.stage, LocationStage.intro);
      expect(src.requestCount, 0, reason: '설명 전에 시스템 창을 띄우지 않는다');
      expect(src.fixCount, 0);
    });

    test('이미 허용돼 있으면 sheet-1 을 건너뛰고 바로 측정 → 추천', () async {
      final src =
          FakeLocationSource(permission: LocationPermissionState.granted);
      final f = _flow(src);
      await f.start();
      await f.idle;
      expect(f.stage, LocationStage.recommend);
      expect(src.requestCount, 0);
      expect(src.fixCount, 1);
      expect(src.lastTimeLimit, kLocationFixTimeLimit);
      expect(f.recommendedOffset, 540);
    });

    test('다시 묻지 않음이면 바로 sheet-5', () async {
      final src =
          FakeLocationSource(permission: LocationPermissionState.deniedForever);
      final f = _flow(src);
      await f.start();
      await f.idle;
      expect(f.stage, LocationStage.denied);
      expect(src.fixCount, 0);
    });

    test('허용됐지만 위치 서비스가 꺼져 있으면 위치 서비스 시트', () async {
      final src = FakeLocationSource(
          permission: LocationPermissionState.granted, serviceEnabled: false);
      final f = _flow(src);
      await f.start();
      await f.idle;
      expect(f.stage, LocationStage.serviceOff);
      expect(src.fixCount, 0);
      await f.openSettings();
      expect(src.openLocationSettingsCount, 1);
      expect(src.openAppSettingsCount, 0);
    });
  });

  group('sheet-1 「계속」', () {
    test('허용 → 측정 → 추천', () async {
      final src = FakeLocationSource();
      final f = _flow(src);
      await f.start();
      await f.idle;
      await f.continueFromIntro();
      expect(src.requestCount, 1);
      expect(f.stage, LocationStage.recommend);
    });

    test('거부 → sheet-5, 설정 열기는 앱 설정', () async {
      final src = FakeLocationSource(
          permissionAfterRequest: LocationPermissionState.denied);
      final f = _flow(src);
      await f.start();
      await f.idle;
      await f.continueFromIntro();
      expect(f.stage, LocationStage.denied);
      expect(src.fixCount, 0);
      await f.openSettings();
      expect(src.openAppSettingsCount, 1);
    });

    test('다시 묻지 않음으로 거부 → sheet-5', () async {
      final src = FakeLocationSource(
          permissionAfterRequest: LocationPermissionState.deniedForever);
      final f = _flow(src);
      await f.start();
      await f.idle;
      await f.continueFromIntro();
      expect(f.stage, LocationStage.denied);
    });

    test('위치 서비스가 꺼져 있으면 권한 창 없이 위치 서비스 시트', () async {
      final src = FakeLocationSource(serviceEnabled: false);
      final f = _flow(src);
      await f.start();
      await f.idle;
      await f.continueFromIntro();
      expect(f.stage, LocationStage.serviceOff);
      expect(src.requestCount, 0);
    });
  });

  group('설정에서 돌아옴 (recheck)', () {
    test('sheet-5 에서 권한을 켜고 오면 바로 측정', () async {
      final src =
          FakeLocationSource(permission: LocationPermissionState.deniedForever);
      final f = _flow(src);
      await f.start();
      await f.idle;
      await f.recheck();
      expect(f.stage, LocationStage.denied, reason: '아직 꺼져 있음');
      src.permission = LocationPermissionState.granted;
      await f.recheck();
      expect(f.stage, LocationStage.recommend);
    });

    test('위치 서비스를 켜고 왔는데 권한은 아직 → 설명부터', () async {
      final src = FakeLocationSource(serviceEnabled: false);
      final f = _flow(src);
      await f.start();
      await f.idle;
      await f.continueFromIntro();
      expect(f.stage, LocationStage.serviceOff);
      src.serviceEnabled = true;
      await f.recheck();
      expect(f.stage, LocationStage.intro);
    });

    test('다른 단계에선 아무것도 안 한다', () async {
      final src =
          FakeLocationSource(permission: LocationPermissionState.granted);
      final f = _flow(src);
      await f.start();
      await f.idle;
      await f.recheck();
      expect(src.fixCount, 1);
    });
  });

  group('측정 실패', () {
    for (final (kind, stage) in [
      (LocationFailure.timeout, LocationStage.failed),
      (LocationFailure.unavailable, LocationStage.failed),
      (LocationFailure.serviceOff, LocationStage.serviceOff),
      (LocationFailure.permission, LocationStage.denied),
    ]) {
      test('${kind.name} → ${stage.name}', () async {
        final src = FakeLocationSource(
            permission: LocationPermissionState.granted, failure: kind);
        final f = _flow(src);
        await f.start();
        await f.idle;
        expect(f.stage, stage);
        expect(f.recommendedOffset, isNull);
      });
    }

    test('sheet-3 「다시 시도」 → 이번엔 잡힘', () async {
      final src = FakeLocationSource(
          permission: LocationPermissionState.granted,
          failure: LocationFailure.timeout);
      final f = _flow(src);
      await f.start();
      await f.idle;
      expect(f.stage, LocationStage.failed);
      src.failure = null;
      await f.retry();
      expect(f.stage, LocationStage.recommend);
      expect(src.fixCount, 2);
    });
  });

  group('취소', () {
    test('측정 중 취소하면 늦게 온 결과를 버린다', () async {
      final gate = Completer<void>();
      final src = FakeLocationSource(
          permission: LocationPermissionState.granted, fixCompleter: gate);
      final f = _flow(src);
      await f.start();
      final started = f.idle;
      expect(f.stage, LocationStage.searching);
      f.cancel();
      gate.complete();
      await started;
      expect(f.stage, LocationStage.searching, reason: '추천으로 넘어가지 않음');
      expect(f.recommendedOffset, isNull);
      expect(f.recommendBody, '');
    });

    test('dispose 뒤에 온 결과도 버린다 (예외 없음)', () async {
      final gate = Completer<void>();
      final src = FakeLocationSource(
          permission: LocationPermissionState.granted, fixCompleter: gate);
      final f = LocationZoneFlow(
          source: src, currentOffset: 480, apply: (_) async {});
      await f.start();
      final started = f.idle;
      f.dispose();
      gate.complete();
      await started;
    });
  });

  group('추천 문구', () {
    Future<LocationZoneFlow> rec(double lon, int current) async {
      final src = FakeLocationSource(
          permission: LocationPermissionState.granted, longitude: lon);
      final f = _flow(src, current: current);
      await f.start();
      await f.idle;
      return f;
    }

    test('목업: 동경 131°02′, 선박 +8 → +9 가 1시간 빠름', () async {
      final f = await rec(131 + 2 / 60 + 1e-6, 480);
      expect(f.recommendedOffset, 540);
      expect(f.sameAsCurrent, isFalse);
      expect(f.recommendBody, '동경 131°02′ · 지금 선박 시간 UTC+8보다 1시간 빨라요.');
    });

    test('서쪽으로 가면 느려요', () async {
      final f = await rec(-74.0, -180);
      expect(f.recommendedOffset, -300);
      expect(f.recommendBody, '서경 74°00′ · 지금 선박 시간 UTC-3보다 2시간 느려요.');
    });

    test('30분 시간대에서 정시로', () async {
      final f = await rec(80.27, 330); // 인도 앞바다, 선박 +5:30
      expect(f.recommendedOffset, 300);
      expect(f.recommendBody, contains('UTC+5:30보다 30분 느려요.'));
      final g = await rec(70, 270); // 선박 +4:30 → +5
      expect(g.recommendBody, contains('UTC+4:30보다 30분 빨라요.'));
      final h = await rec(-30, 330); // +5:30 → −2
      expect(h.recommendBody, contains('UTC+5:30보다 7시간 30분 느려요.'));
    });

    test('같으면 같다고', () async {
      final f = await rec(135, 540);
      expect(f.sameAsCurrent, isTrue);
      expect(f.recommendBody, '동경 135°00′ · 지금 선박 시간과 같아요.');
    });

    test('날짜변경선 동쪽 반 → +12', () async {
      final f = await rec(179.5, 720);
      expect(f.recommendedOffset, 720);
      final g = await rec(-179.5, 720);
      expect(g.recommendedOffset, -720);
      expect(g.recommendBody, contains('24시간 느려요'));
    });
  });

  group('적용', () {
    test('「적용」은 추천 오프셋으로 한 번만 바꾸고, 그동안 applying', () async {
      final applied = <int>[];
      final src =
          FakeLocationSource(permission: LocationPermissionState.granted);
      final f = _flow(src, applied: applied);
      await f.start();
      await f.idle;
      final seen = <bool>[];
      f.addListener(() => seen.add(f.applying));
      final o = await f.applyRecommendation();
      expect(o, 540);
      expect(applied, [540]);
      expect(seen, [true, false]);
    });

    test('추천 전에는 적용하지 않는다 (자동 적용 없음)', () async {
      final applied = <int>[];
      final f = _flow(FakeLocationSource(), applied: applied);
      await f.start();
      await f.idle;
      expect(await f.applyRecommendation(), isNull);
      expect(applied, isEmpty);
    });
  });

  testWidgets('sheet-2 경과 시간은 1초마다 오른다', (tester) async {
    final gate = Completer<void>();
    final src = FakeLocationSource(
        permission: LocationPermissionState.granted, fixCompleter: gate);
    final f =
        LocationZoneFlow(source: src, currentOffset: 480, apply: (_) async {});
    unawaited(f.start());
    await tester.pump();
    expect(f.elapsedText, '0:00 경과');
    await tester.pump(const Duration(seconds: 24));
    expect(f.elapsedText, '0:24 경과');
    await tester.pump(const Duration(seconds: 61));
    expect(f.elapsedText, '1:25 경과');
    gate.complete();
    await tester.pump();
    expect(f.stage, LocationStage.recommend);
    await tester.pump(const Duration(seconds: 5));
    expect(f.elapsedText, '1:25 경과', reason: '찾으면 멈춘다');
    f.dispose();
  });

  group('개인정보', () {
    test('LongitudeFix 는 문자열로 값을 드러내지 않는다', () {
      const fix = LongitudeFix(131.0345);
      expect(fix.toString(), isNot(contains('131')));
      expect(const LocationFailureException(LocationFailure.timeout).toString(),
          'LocationFailureException(timeout)');
    });

    test('geolocator 권한 → 앱 상태', () {
      expect(mapGeolocatorPermission(LocationPermission.whileInUse),
          LocationPermissionState.granted);
      expect(mapGeolocatorPermission(LocationPermission.always),
          LocationPermissionState.granted);
      expect(mapGeolocatorPermission(LocationPermission.denied),
          LocationPermissionState.denied);
      expect(mapGeolocatorPermission(LocationPermission.deniedForever),
          LocationPermissionState.deniedForever);
      expect(mapGeolocatorPermission(LocationPermission.unableToDetermine),
          LocationPermissionState.deniedForever);
    });
  });
}
