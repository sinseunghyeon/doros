import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/ship/ship_snapshot.dart';
import '../core/time/zones.dart';
import '../data/diagnostic_log_repository.dart';
import '../features/watch/application/ship_time_service.dart';
import '../features/schedule/domain/dday_entry.dart';
import '../features/schedule/domain/watch_schedule.dart';
import '../features/watch/domain/ship_settings.dart';
import '../platform/device_platform.dart';
import '../platform/ship_bridge.dart';
import 'providers.dart';

/// 스낵바 메시지. 같은 문구라도 매번 새 객체라 다시 표시된다.
@immutable
class ToastMsg {
  const ToastMsg(this.msg, {this.error = false});
  final String msg;
  final bool error;
}

class ToastNotifier extends Notifier<ToastMsg?> {
  @override
  ToastMsg? build() => null;

  void show(String msg, {bool error = false}) =>
      state = ToastMsg(msg, error: error);
}

/// 앱 전역 선박 시간 UI 상태 (불변)
@immutable
class ShipUiState {
  const ShipUiState({
    this.snapshot,
    this.control,
    this.busy = false,
    this.log = '',
  });

  /// 첫 조회 전에는 null
  final ShipSnapshot? snapshot;

  /// crew 만 non-null
  final ControlStatus? control;
  final bool busy;
  final String log;

  ShipUiState copyWith({
    ShipSnapshot? snapshot,
    ControlStatus? control,
    bool? busy,
    String? log,
  }) =>
      ShipUiState(
        snapshot: snapshot ?? this.snapshot,
        control: control ?? this.control,
        busy: busy ?? this.busy,
        log: log ?? this.log,
      );
}

/// 직전 적용 결과 (메모리). 앱을 다시 켜면 crew 연결 상태의 pendingZoneId 로 대기를 복원한다
@immutable
class _ApplyMemo {
  const _ApplyMemo({this.status = ShipApplyStatus.none, this.text = ''});
  final ShipApplyStatus status;
  final String text;
}

/// 선박 시간 상태의 단일 소유자 (기존 ChangeNotifier ShipController 대체).
/// 화면별 ViewModel 이 이 Notifier 를 watch 하고 동작을 위임한다.
///
/// M4: 오프셋·디데이·불투명도·동기화의 원본은 Dart [SettingsRepository] 이고,
/// 계산과 적용 순서는 [ShipTimeService] 가 맡는다 (Kotlin 은 apply(zoneId) 만).
///
/// M5: 주기 폴링이 없다. 대신
/// - 기기 시간대: [DevicePlatform.deviceTzChanges] 이벤트 + 앱 복귀 때 [refresh] 1회
/// - crew 연결·적용 대기·적용 결과: [DeviceTzControl.status] 이벤트 (바뀔 때만)
/// - 설정: [SettingsRepository.changes] (같은 isolate 쓰기) + 복귀 때 reload (위젯 콜백이 바꾼 값)
/// - 진단 로그: [DiagnosticLogRepository.changes] + 복귀·crew 이벤트·동작 뒤 `drainNativeLog`
class ShipControllerNotifier extends Notifier<ShipUiState> {
  bool _disposed = false;
  DeviceTz? _tz;
  DeviceInfo? _info;
  _ApplyMemo _last = const _ApplyMemo();
  Future<void>? _draining;
  final List<StreamSubscription<Object?>> _subs = [];

  @override
  ShipUiState build() {
    _disposed = false;
    _cancelSubs();
    _listen();
    ref.onDispose(() {
      _disposed = true;
      _cancelSubs();
    });
    scheduleMicrotask(refresh);
    return ShipUiState(log: _logText(_logRepo.lines()));
  }

  DevicePlatform get _platform => ref.read(devicePlatformProvider);
  DeviceTzControl? get _control => _platform.control;
  ShipTimeService get _service => ref.read(shipTimeServiceProvider);
  ShipBridge get _bridge => ref.read(shipBridgeProvider);
  DiagnosticLogRepository get _logRepo =>
      ref.read(diagnosticLogRepositoryProvider);

  static String _logText(List<String> lines) => lines.join('\n');

  void _cancelSubs() {
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
  }

  void _listen() {
    final platform = ref.read(devicePlatformProvider);
    final settings = ref.read(settingsRepositoryProvider);
    final log = ref.read(diagnosticLogRepositoryProvider);
    _subs
      ..add(platform.deviceTzChanges.listen(_onDeviceTz,
          onError: (Object e) => debugPrint('시간대 이벤트 오류: $e')))
      ..add(settings.changes.listen((_) => _recompose()))
      ..add(log.changes.listen((lines) {
        if (!_disposed) state = state.copyWith(log: _logText(lines));
      }));
    final control = platform.control;
    if (control != null) {
      _subs.add(control.status.listen(_onControl,
          onError: (Object e) => debugPrint('crew 상태 이벤트 오류: $e')));
    }
  }

  void _set(ShipUiState s) {
    if (!_disposed) state = s;
  }

  void emitToast(String msg, {bool error = false}) {
    if (!_disposed) ref.read(toastProvider.notifier).show(msg, error: error);
  }

  /// 기기 시간대 이벤트 (TIMEZONE_CHANGED 등)
  void _onDeviceTz(DeviceTz tz) {
    if (_disposed) return;
    _tz = tz;
    _recompose();
  }

  /// crew 상태 이벤트. 적용 대기 중이던 zone 이 백그라운드(Wi-Fi 복귀 등)에서 적용되면 결과로 바꾼다.
  void _onControl(ControlStatus c) {
    if (_disposed) return;
    if (_last.status == ShipApplyStatus.waiting && c.pendingZoneId == null) {
      final ok = c.lastApplyOk;
      if (ok != null) {
        _last = _ApplyMemo(
          status: ok ? ShipApplyStatus.ok : ShipApplyStatus.fail,
          text: c.lastApplyMessage ?? (ok ? '적용됨' : '적용 실패'),
        );
      }
    }
    _set(state.copyWith(control: c));
    _recompose();
    unawaited(_drainNative());
  }

  /// 이벤트로 바뀐 값만 다시 조립한다 (직전 동작 결과는 유지)
  void _recompose() {
    if (_disposed || state.snapshot == null) return;
    _set(state.copyWith(
        snapshot: _compose(control: state.control, keepLast: true)));
  }

  /// 네이티브 진단 버퍼를 Dart 로그로 옮긴다 (동시에 여러 번 불려도 한 번만)
  Future<void> _drainNative() => _draining ??= () async {
        try {
          final lines = await _platform.drainNativeLog();
          if (lines.isNotEmpty) await _logRepo.appendNative(lines);
        } catch (e) {
          debugPrint('네이티브 로그 가져오기 실패: $e');
        } finally {
          _draining = null;
        }
      }();

  /// 설정·기기 상태로 화면용 스냅샷을 만든다 (계산은 모두 Dart)
  ShipSnapshot _compose(
      {ControlStatus? control,
      ShipActionResult? result,
      bool keepLast = false}) {
    final s = ref.read(settingsRepositoryProvider).current();
    final o = s.shipOffsetMinutes;
    final zone = systemZoneId(o);
    final dd = ddayOf(s, nowMs: ref.read(nowMsProvider)());
    final pendingZone = control?.pendingZoneId;
    var status = _last.status;
    var text = _last.text;
    if (status == ShipApplyStatus.none &&
        control?.phase == ControlPhase.waiting &&
        pendingZone != null) {
      status = ShipApplyStatus.waiting;
      text = '적용 대기 — 연결되면 자동으로 적용합니다';
    }
    final tz = _tz;
    final info = _info;
    final prev = keepLast ? state.snapshot : null;
    return ShipSnapshot(
      offsetMinutes: o,
      label: offsetLabel(o),
      zoneId: zone,
      systemSupported: zone != null,
      ddayTitle: s.hasDday ? s.ddayTitle : '',
      ddayDate: s.hasDday ? s.ddayDate : null,
      ddayDays: dd?.days,
      ddayLabel: dd?.label,
      widgetOpacity: s.widgetOpacity,
      sync: s.syncDeviceTz,
      useRoot: s.useRoot,
      rootVerified: info?.rootVerified,
      status: status,
      statusText: text,
      systemZone: tz?.zoneId ?? '',
      systemOffsetMinutes: tz?.offsetMinutes ?? 0,
      autoTimeZone: tz?.autoTimeZone ?? -1,
      pendingApply: pendingZone != null || status == ShipApplyStatus.waiting,
      sdk: info?.sdk ?? 0,
      release: info?.release ?? '',
      device: info?.device ?? '',
      lastOk: result?.ok ?? prev?.lastOk,
      lastMessage: result?.message ?? prev?.lastMessage,
    );
  }

  /// 첫 조회·앱 복귀(AppLifecycleState.resumed)·새로고침 때 한 번 다시 읽는다 (주기 폴링 없음).
  /// 설정·진단 로그를 prefs 에서 다시 읽고(위젯 콜백이 다른 isolate 에서 바꿨을 수 있음),
  /// 기기 시간대·crew 상태를 1회 확인하고, 네이티브 진단 줄을 가져오고, 위젯 스냅샷도 다시 쓴다.
  Future<void> refresh() async {
    final control = _control;
    try {
      await ref.read(settingsRepositoryProvider).reload();
      await _logRepo.reload();
      // iOS 위젯 ± 버튼은 위젯 확장에서 바로 그려 두고 변화량만 남긴다 → 여기서 설정에 반영
      final pending = await _service.widgets.takePendingAdjust();
      if (pending != 0) await _service.adjust(pending);
      _tz = await _platform.currentDeviceTz();
      _info = await _bridge.deviceInfo();
      final c = await control?.currentStatus();
      await _drainNative();
      await _service.pushWidget();
      if (_disposed) return;
      _set(state.copyWith(
          snapshot: _compose(control: c ?? state.control),
          control: c,
          log: _logText(_logRepo.lines())));
    } catch (e) {
      emitToast('상태 조회 실패: $e', error: true);
    }
  }

  /// 동작을 busy 처리와 함께 실행하고, 결과 문구가 있으면 토스트로 보인다.
  /// [resetStatus] 면 직전 적용 상태를 지운다 (동기화 토글·기기 오프셋 가져오기 — 기존 동작).
  Future<void> run(Future<ShipActionResult> Function() op,
      {bool resetStatus = false}) async {
    if (state.busy) return;
    _set(state.copyWith(busy: true));
    try {
      final r = await op();
      if (r.apply != null || r.message != null) {
        _last = _ApplyMemo(status: r.status, text: r.statusText);
      } else if (resetStatus) {
        _last = const _ApplyMemo();
      }
      final control = _control;
      final c = await control?.currentStatus();
      _tz = await _platform.currentDeviceTz();
      // crew 적용 과정은 네이티브 버퍼에 남는다 → Dart 로그로
      await _drainNative();
      if (_disposed) return;
      _set(state.copyWith(
          snapshot: _compose(control: c ?? state.control, result: r),
          control: c,
          log: _logText(_logRepo.lines())));
      final msg = r.message;
      if (msg != null) emitToast(msg, error: !r.ok);
    } catch (e) {
      emitToast('오류: $e', error: true);
    } finally {
      _set(state.copyWith(busy: false));
    }
  }

  /// 스냅샷을 돌려주지 않는 동작(연결 등)을 busy 처리와 함께 실행.
  /// 끝나면 상태를 다시 읽어온다.
  Future<void> runRaw(Future<void> Function() op) async {
    if (state.busy) return;
    _set(state.copyWith(busy: true));
    try {
      await op();
    } catch (e) {
      emitToast('오류: $e', error: true);
    } finally {
      _set(state.copyWith(busy: false));
      await refresh();
    }
  }

  /// [deltaMinutes]: ±60 / ±30
  Future<void> adjust(int deltaMinutes) =>
      run(() => _service.adjust(deltaMinutes));

  /// [offsetMinutes]: 분 단위 UTC 오프셋 (범위·30분 단위로 자른다)
  Future<void> setOffset(int offsetMinutes) =>
      run(() => _service.setOffset(offsetMinutes));

  /// [date] 는 "yyyy-MM-dd". null·빈 값이면 디데이 삭제
  Future<void> setDday(String title, String? date) =>
      run(() => _service.setDday(title, date ?? ''));

  Future<void> setWidgetOpacity(int percent) =>
      run(() => _service.setWidgetOpacity(percent));

  /// 일정 여러 개 저장 (대표 일정 → 위젯). [ArgumentError] 는 토스트로 보인다
  Future<void> saveDdays(List<DdayEntry> entries, {String? primaryId}) =>
      run(() => _service.saveDdays(entries, primaryId: primaryId));

  /// 반복 당직 저장
  Future<void> saveWatchSchedules(List<WatchSchedule> schedules) =>
      run(() => _service.saveWatchSchedules(schedules));

  Future<void> setSync(bool enabled) =>
      run(() => _service.setSync(enabled), resetStatus: true);

  Future<void> setUseRoot(bool enabled) => run(() async {
        final settings = ref.read(settingsRepositoryProvider);
        await settings.setUseRoot(enabled);
        _info = await _bridge.setUseRoot(enabled);
        return ShipActionResult.quiet;
      });

  Future<void> reapply() => run(() => _service.reapply());

  Future<void> adoptSystemOffset() => run(() async {
        final tz = await _platform.currentDeviceTz();
        return _service.adoptOffset(tz.offsetMinutes);
      }, resetStatus: true);

  /// 진단 로그 지우기 (Dart 로그 + 아직 꺼내지 않은 네이티브 버퍼)
  Future<void> clearLog() async {
    try {
      await _platform.drainNativeLog();
    } catch (_) {}
    await _logRepo.clear();
    _set(state.copyWith(log: ''));
  }

  /// 현재 설정 (테스트·디버그용)
  ShipSettings get settings => ref.read(settingsRepositoryProvider).current();
}
