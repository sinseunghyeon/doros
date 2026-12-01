import 'dart:async';

import 'package:geolocator/geolocator.dart';

/// 위치 권한 상태 (앱 사용 중에만 허용하면 [granted])
enum LocationPermissionState {
  /// 허용됨 (앱 사용 중 또는 항상)
  granted,

  /// 아직 안 물었거나, 한 번 거부 — 다시 물어볼 수 있다
  denied,

  /// 다시 묻지 않음 / iOS 에서 거부 / 제한됨 — 설정에서만 켤 수 있다
  deniedForever,
}

/// 한 번 측정 결과. **경도만** 담는다 (위도는 받는 즉시 버린다).
///
/// 개인정보: 이 값은 메모리에만 있다. 저장·전송·로그(진단 로그·Crashlytics 포함)하지 않는다.
/// 그래서 [toString] 도 값을 숨긴다.
final class LongitudeFix {
  const LongitudeFix(this.longitude);

  final double longitude;

  @override
  String toString() => 'LongitudeFix(<hidden>)';
}

/// 측정 실패 종류 (값에 좌표가 없다)
enum LocationFailure {
  /// 위치 서비스(GPS)가 꺼져 있음
  serviceOff,

  /// 권한 없음 (측정 중에 회수된 경우 포함)
  permission,

  /// 시간 안에 위치를 못 잡음 (바다·선체 안)
  timeout,

  /// 그 밖의 플랫폼 오류
  unavailable,
}

final class LocationFailureException implements Exception {
  const LocationFailureException(this.kind);
  final LocationFailure kind;

  @override
  String toString() => 'LocationFailureException(${kind.name})';
}

/// 위치 플랫폼 경계. 화면·상태는 이 인터페이스만 안다. 테스트는 [FakeLocationSource].
abstract interface class LocationSource {
  Future<bool> isServiceEnabled();
  Future<LocationPermissionState> checkPermission();

  /// 시스템 권한 창을 띄운다 (이미 정해졌으면 바로 결과)
  Future<LocationPermissionState> requestPermission();

  /// 한 번만 측정한다 (스트림·백그라운드 없음). 실패하면 [LocationFailureException].
  Future<LongitudeFix> currentLongitude({required Duration timeLimit});

  Future<bool> openAppSettings();
  Future<bool> openLocationSettings();
}

/// 해상 GPS 첫 측정은 수십 초~몇 분이 걸린다 (sheet-2 본문). 이 시간이 지나면 sheet-3.
const kLocationFixTimeLimit = Duration(minutes: 3);

LocationPermissionState mapGeolocatorPermission(LocationPermission p) =>
    switch (p) {
      LocationPermission.always ||
      LocationPermission.whileInUse =>
        LocationPermissionState.granted,
      LocationPermission.denied => LocationPermissionState.denied,
      LocationPermission.deniedForever ||
      LocationPermission.unableToDetermine =>
        LocationPermissionState.deniedForever,
    };

/// `geolocator` 구현. 경도만 꺼내 돌려준다.
final class GeolocatorLocationSource implements LocationSource {
  const GeolocatorLocationSource();

  @override
  Future<bool> isServiceEnabled() => Geolocator.isLocationServiceEnabled();

  @override
  Future<LocationPermissionState> checkPermission() async =>
      mapGeolocatorPermission(await Geolocator.checkPermission());

  @override
  Future<LocationPermissionState> requestPermission() async =>
      mapGeolocatorPermission(await Geolocator.requestPermission());

  @override
  Future<LongitudeFix> currentLongitude({required Duration timeLimit}) async {
    try {
      final p = await Geolocator.getCurrentPosition(
        locationSettings: LocationSettings(
          // 경도 15° 구역이면 수 km 오차도 충분하지만, 바다에선 GPS 말고는 소스가 없다.
          accuracy: LocationAccuracy.medium,
          timeLimit: timeLimit,
        ),
      );
      return LongitudeFix(p.longitude); // 위도·고도·속도는 여기서 버린다
    } on TimeoutException {
      throw const LocationFailureException(LocationFailure.timeout);
    } on LocationServiceDisabledException {
      throw const LocationFailureException(LocationFailure.serviceOff);
    } on PermissionDeniedException {
      throw const LocationFailureException(LocationFailure.permission);
    } catch (_) {
      // 원본 예외 메시지에 좌표가 섞일 일은 없지만, 그대로 넘기지 않는다
      throw const LocationFailureException(LocationFailure.unavailable);
    }
  }

  @override
  Future<bool> openAppSettings() => Geolocator.openAppSettings();

  @override
  Future<bool> openLocationSettings() => Geolocator.openLocationSettings();
}

/// 테스트·개발 하네스용
final class FakeLocationSource implements LocationSource {
  FakeLocationSource({
    this.serviceEnabled = true,
    this.permission = LocationPermissionState.denied,
    this.permissionAfterRequest = LocationPermissionState.granted,
    this.longitude = 131.0333,
    this.failure,
    this.fixCompleter,
  });

  bool serviceEnabled;
  LocationPermissionState permission;
  LocationPermissionState permissionAfterRequest;
  double longitude;
  LocationFailure? failure;

  /// 지정하면 측정이 이 completer 를 기다린다 (로딩 시트 테스트)
  Completer<void>? fixCompleter;

  int requestCount = 0;
  int fixCount = 0;
  int openAppSettingsCount = 0;
  int openLocationSettingsCount = 0;
  Duration? lastTimeLimit;

  @override
  Future<bool> isServiceEnabled() async => serviceEnabled;

  @override
  Future<LocationPermissionState> checkPermission() async => permission;

  @override
  Future<LocationPermissionState> requestPermission() async {
    requestCount++;
    if (permission == LocationPermissionState.denied) {
      permission = permissionAfterRequest;
    }
    return permission;
  }

  @override
  Future<LongitudeFix> currentLongitude({required Duration timeLimit}) async {
    fixCount++;
    lastTimeLimit = timeLimit;
    final c = fixCompleter;
    if (c != null) await c.future;
    final f = failure;
    if (f != null) throw LocationFailureException(f);
    return LongitudeFix(longitude);
  }

  @override
  Future<bool> openAppSettings() async {
    openAppSettingsCount++;
    return true;
  }

  @override
  Future<bool> openLocationSettings() async {
    openLocationSettingsCount++;
    return true;
  }
}
