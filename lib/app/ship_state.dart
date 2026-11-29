import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/ship/ship_snapshot.dart';
import '../platform/device_platform.dart';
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

/// 선박 시간 상태의 단일 소유자 (기존 ChangeNotifier ShipController 대체).
/// 화면별 ViewModel 이 이 Notifier 를 watch 하고 동작을 위임한다.
///
/// M3 은 동작 동일이 목표라 5초 상태 폴링을 유지한다 (M5 에서 스트림으로 교체).
class ShipControllerNotifier extends Notifier<ShipUiState> {
  static const pollInterval = Duration(seconds: 5);

  Timer? _poll;
  bool _disposed = false;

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

  DeviceTzControl? get _control => ref.read(devicePlatformProvider).control;

  void _set(ShipUiState s) {
    if (!_disposed) state = s;
  }

  void emitToast(String msg, {bool error = false}) {
    if (!_disposed) ref.read(toastProvider.notifier).show(msg, error: error);
  }

  Future<void> refresh({bool quiet = false}) async {
    if (state.busy && quiet) return;
    final bridge = ref.read(shipBridgeProvider);
    final control = _control;
    try {
      final s = await bridge.snapshot();
      final c = await control?.currentStatus();
      final l = await bridge.log();
      _set(state.copyWith(snapshot: s, control: c, log: l));
    } catch (e) {
      if (!quiet) emitToast('상태 조회 실패: $e', error: true);
    }
  }

  /// 스냅샷을 돌려주는 동작(오프셋 변경 등)을 busy 처리와 함께 실행
  Future<void> run(Future<ShipSnapshot> Function() op) async {
    if (state.busy) return;
    _set(state.copyWith(busy: true));
    try {
      final s = await op();
      final l = await ref.read(shipBridgeProvider).log();
      _set(state.copyWith(snapshot: s, log: l));
      final msg = s.lastMessage;
      if (msg != null) emitToast(msg, error: s.lastOk == false);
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

  Future<void> adjust(int deltaMinutes) =>
      run(() => ref.read(shipBridgeProvider).adjust(deltaMinutes));
  Future<void> setOffset(int offsetMinutes) =>
      run(() => ref.read(shipBridgeProvider).setOffset(offsetMinutes));
  Future<void> setDday(String title, String? date) =>
      run(() => ref.read(shipBridgeProvider).setDday(title, date));
  Future<void> setWidgetOpacity(int percent) =>
      run(() => ref.read(shipBridgeProvider).setWidgetOpacity(percent));
  Future<void> setSync(bool enabled) =>
      run(() => ref.read(shipBridgeProvider).setSync(enabled));
  Future<void> setUseRoot(bool enabled) =>
      run(() => ref.read(shipBridgeProvider).setUseRoot(enabled));
  Future<void> reapply() => run(() => ref.read(shipBridgeProvider).reapply());
  Future<void> adoptSystemOffset() =>
      run(() => ref.read(shipBridgeProvider).adoptSystemOffset());

  Future<void> clearLog() async {
    await ref.read(shipBridgeProvider).clearLog();
    await refresh();
  }
}
