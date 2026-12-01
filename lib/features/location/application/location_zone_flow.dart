import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/time/nautical_zone.dart';
import '../../../core/time/zones.dart';
import '../../../platform/location_source.dart';

/// 위치 추천 시트의 단계 (스펙 Round 3 「위치 기반 시간대 추천」, 목업 sheet-1…5)
enum LocationStage {
  /// sheet-1: 무엇을 하는지 먼저 설명 → 시스템 권한 창
  intro,

  /// 목업 없음: 휴대전화의 위치 서비스(GPS) 자체가 꺼짐
  serviceOff,

  /// sheet-2: GPS 신호 찾는 중 (경과 시간)
  searching,

  /// sheet-3: 시간 안에 못 찾음
  failed,

  /// sheet-4: 추천 (자동 적용 안 함)
  recommend,

  /// sheet-5: 권한 거부
  denied,
}

/// 위치로 해상 시간대를 추천하는 한 번의 흐름. 화면과 떨어진 상태 기계라 단위 테스트한다.
///
/// 개인정보 원칙 (decisions.md): 버튼을 눌렀을 때 한 번만 측정한다. 경도는 이 객체 안(메모리)에만
/// 있고 [dispose] 와 함께 사라진다. 저장·전송·로그(진단 로그·Crashlytics)하지 않는다.
/// 그래서 이 클래스는 로그 저장소를 아예 받지 않는다.
class LocationZoneFlow extends ChangeNotifier {
  LocationZoneFlow({
    required LocationSource source,
    required this.currentOffset,
    required Future<void> Function(int offsetMinutes) apply,
    this.timeLimit = kLocationFixTimeLimit,
  })  : _source = source,
        _apply = apply;

  final LocationSource _source;
  final Future<void> Function(int offsetMinutes) _apply;

  /// 지금 선박 시간 (분)
  final int currentOffset;
  final Duration timeLimit;

  LocationStage _stage = LocationStage.intro;
  LocationStage get stage => _stage;

  /// 측정 세대. 취소·다시 시도하면 올려서 늦게 온 결과를 버린다.
  int _gen = 0;
  Timer? _ticker;
  int _elapsedSec = 0;

  /// sheet-2 의 경과 시간 (초)
  int get elapsedSeconds => _elapsedSec;

  double? _longitude; // 메모리에만. 밖으로 내보내지 않는다 (아래 표시용 문자열만)
  int? _recommended;
  bool _applying = false;
  bool _disposed = false;

  /// 추천 오프셋 (분). [LocationStage.recommend] 에서만 값이 있다.
  int? get recommendedOffset => _recommended;
  bool get applying => _applying;

  /// 추천이 지금 선박 시간과 같음
  bool get sameAsCurrent => _recommended == currentOffset;

  /// "m:ss 경과"
  String get elapsedText {
    final m = _elapsedSec ~/ 60;
    final s = (_elapsedSec % 60).toString().padLeft(2, '0');
    return '$m:$s 경과';
  }

  /// sheet-4 본문: "동경 131°02′ · 지금 선박 시간 UTC+8보다 1시간 빨라요."
  String get recommendBody {
    final lon = _longitude;
    final rec = _recommended;
    if (lon == null || rec == null) return '';
    final where = formatLongitudeKo(lon);
    final diff = rec - currentOffset;
    if (diff == 0) return '$where · 지금 선박 시간과 같아요.';
    final a = diff.abs();
    final t = a % 60 == 0
        ? '${a ~/ 60}시간'
        : (a < 60 ? '${a % 60}분' : '${a ~/ 60}시간 ${a % 60}분');
    final dir = diff > 0 ? '빨라요' : '느려요';
    return '$where · 지금 선박 시간 ${offsetLabel(currentOffset)}보다 $t $dir.';
  }

  /// 시트를 열기 전에 첫 단계를 정한다 (권한이 이미 있으면 sheet-1 을 건너뛴다).
  Future<void> start() async {
    final p = await _source.checkPermission();
    switch (p) {
      case LocationPermissionState.deniedForever:
        _set(LocationStage.denied);
      case LocationPermissionState.denied:
        _set(LocationStage.intro);
      case LocationPermissionState.granted:
        if (!await _source.isServiceEnabled()) {
          _set(LocationStage.serviceOff);
        } else {
          // 시트를 바로 띄우도록 측정은 기다리지 않는다 (sheet-2 부터 보인다)
          _idle = _search();
        }
    }
  }

  Future<void> _idle = Future.value();

  /// 진행 중인 측정이 끝날 때까지 (테스트용)
  @visibleForTesting
  Future<void> get idle => _idle;

  /// sheet-1 「계속」: 위치 서비스 확인 → 시스템 권한 창 → 측정
  Future<void> continueFromIntro() async {
    if (!await _source.isServiceEnabled()) {
      _set(LocationStage.serviceOff);
      return;
    }
    final p = await _source.requestPermission();
    if (p == LocationPermissionState.granted) {
      await _searchIfServiceOn();
    } else {
      _set(LocationStage.denied);
    }
  }

  /// sheet-5 「설정 열기」 / 위치 서비스 꺼짐 「위치 설정 열기」
  Future<void> openSettings() async {
    if (_stage == LocationStage.serviceOff) {
      await _source.openLocationSettings();
    } else {
      await _source.openAppSettings();
    }
  }

  /// 설정에서 돌아왔을 때 (앱 resumed): 켜졌으면 바로 측정을 이어 간다
  Future<void> recheck() async {
    if (_stage != LocationStage.denied && _stage != LocationStage.serviceOff) {
      return;
    }
    final p = await _source.checkPermission();
    if (p != LocationPermissionState.granted) {
      // 서비스가 켜졌지만 권한은 아직 → 설명부터
      if (_stage == LocationStage.serviceOff &&
          p == LocationPermissionState.denied &&
          await _source.isServiceEnabled()) {
        _set(LocationStage.intro);
      }
      return;
    }
    await _searchIfServiceOn();
  }

  /// sheet-3 「다시 시도」
  Future<void> retry() => _searchIfServiceOn();

  /// sheet-2 「취소」 / 시트가 닫힘: 진행 중인 측정 결과는 버린다
  void cancel() {
    _gen++;
    _stopTicker();
  }

  /// sheet-4 「UTC+9 적용」: 선박 시간을 바꾼다. 끝나면 적용한 오프셋.
  Future<int?> applyRecommendation() async {
    final rec = _recommended;
    if (rec == null || _applying) return null;
    _applying = true;
    _notify();
    try {
      await _apply(rec);
      return rec;
    } finally {
      _applying = false;
      _notify();
    }
  }

  Future<void> _searchIfServiceOn() async {
    if (!await _source.isServiceEnabled()) {
      _set(LocationStage.serviceOff);
      return;
    }
    await _search();
  }

  Future<void> _search() async {
    final gen = ++_gen;
    _longitude = null;
    _recommended = null;
    _elapsedSec = 0;
    _set(LocationStage.searching);
    _stopTicker();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      _elapsedSec++;
      _notify();
    });
    try {
      final fix = await _source.currentLongitude(timeLimit: timeLimit);
      if (gen != _gen || _disposed) return;
      _stopTicker();
      _longitude = fix.longitude;
      _recommended = nauticalZoneOffsetMinutes(fix.longitude);
      _set(LocationStage.recommend);
    } on LocationFailureException catch (e) {
      if (gen != _gen || _disposed) return;
      _stopTicker();
      _set(switch (e.kind) {
        LocationFailure.serviceOff => LocationStage.serviceOff,
        LocationFailure.permission => LocationStage.denied,
        LocationFailure.timeout ||
        LocationFailure.unavailable =>
          LocationStage.failed,
      });
    }
  }

  void _stopTicker() {
    _ticker?.cancel();
    _ticker = null;
  }

  void _set(LocationStage s) {
    _stage = s;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _gen++;
    _stopTicker();
    _longitude = null;
    _recommended = null;
    super.dispose();
  }
}
