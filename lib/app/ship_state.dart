import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/ship/ship_snapshot.dart';
import '../core/time/zones.dart';
import '../features/watch/application/ship_time_service.dart';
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
/// 5초 상태 폴링은 M5 에서 스트림으로 교체한다.
class ShipControllerNotifier extends Notifier<ShipUiState> {
  static const pollInterval = Duration(seconds: 5);

  Timer? _poll;
  bool _disposed = false;
  DeviceTz? _tz;
  DeviceInfo? _info;
  _ApplyMemo _last = const _ApplyMemo();

  @override
  ShipUiState build() {
    _disposed = false;
    _poll?.cancel();
    _poll = Timer.periodic(pollInterval, (_) => refresh(quiet: true));
    ref.onDispose(() {
      _disposed = true;
      _poll?.cancel();
    });
    scheduleMicrotask(refresh);
    return const ShipUiState();
  }

  DevicePlatform get _platform => ref.read(devicePlatformProvider);
  DeviceTzControl? get _control => _platform.control;
  ShipTimeService get _service => ref.read(shipTimeServiceProvider);
  ShipBridge get _bridge => ref.read(shipBridgeProvider);

  void _set(ShipUiState s) {
    if (!_disposed) state = s;
  }

  void emitToast(String msg, {bool error = false}) {
    if (!_disposed) ref.read(toastProvider.notifier).show(msg, error: error);
  }

  /// 설정·기기 상태로 화면용 스냅샷을 만든다 (계산은 모두 Dart)
  ShipSnapshot _compose({ControlStatus? control, ShipActionResult? result}) {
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
      sentryEnabled: info?.sentryEnabled ?? false,
      sdk: info?.sdk ?? 0,
      release: info?.release ?? '',
      device: info?.device ?? '',
      lastOk: result?.ok,
      lastMessage: result?.message,
    );
  }

  /// 기기 시간대·연결 상태·로그를 다시 읽는다.
  /// 조용하지 않은 갱신(첫 조회·앱 복귀·새로고침)은 설정을 prefs 에서 다시 읽고
  /// (위젯 콜백이 다른 isolate 에서 바꿨을 수 있음) 위젯 스냅샷도 다시 쓴다.
  Future<void> refresh({bool quiet = false}) async {
    if (state.busy && quiet) return;
    final control = _control;
    try {
      if (!quiet) await ref.read(settingsRepositoryProvider).reload();
      _tz = await _platform.currentDeviceTz();
      if (_info == null || !quiet) _info = await _bridge.deviceInfo();
      final c = await control?.currentStatus();
      final l = await _bridge.log();
      if (!quiet) await _service.pushWidget();
      if (_disposed) return;
      _set(state.copyWith(
          snapshot: _compose(control: c ?? state.control), control: c, log: l));
    } catch (e) {
      if (!quiet) emitToast('상태 조회 실패: $e', error: true);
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
      final l = await _bridge.log();
      _tz = await _platform.currentDeviceTz();
      if (_disposed) return;
      _set(state.copyWith(
          snapshot: _compose(control: c ?? state.control, result: r),
          control: c,
          log: l));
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

  Future<void> clearLog() async {
    await _bridge.clearLog();
    await refresh(quiet: true);
  }

  /// 현재 설정 (테스트·디버그용)
  ShipSettings get settings => ref.read(settingsRepositoryProvider).current();
}
