import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/ship/ship_snapshot.dart';
import '../../../platform/device_platform.dart';

/// 설정 탭 UI 상태
@immutable
class SettingsUiState {
  const SettingsUiState({
    required this.snapshot,
    required this.control,
    required this.hasControl,
    required this.busy,
    this.wifiConnected,
  });

  final ShipSnapshot? snapshot;

  /// 연결 상태. 제어가 없는 빌드(store·iOS)는 [ControlStatus.unsupported]
  final ControlStatus control;

  /// crew 처럼 기기 시간대 제어가 있는 빌드
  final bool hasControl;
  final bool busy;

  /// 화면용 Wi-Fi 연결 여부 (`connectivity_plus` 스트림). 아직 모르면 null → crew 상태 값을 쓴다
  final bool? wifiConnected;

  /// 상태 줄에 쓸 Wi-Fi 여부
  bool get wifiShown => wifiConnected ?? control.wifiConnected;

  /// 연결·페어링 버튼을 누를 수 있음
  bool get canUseControl => hasControl && !busy && control.supported;
}

/// ADB 연결 시도 결과 — 화면이 다음 단계(페어링)를 고른다
enum ConnectOutcome { connected, needsPairing, failed }

/// 설정 탭 ViewModel
class SettingsViewModel extends AutoDisposeNotifier<SettingsUiState> {
  // 동작 메서드는 await 뒤에도 ref 를 쓰지 않도록 build 에서 의존성을 잡아 둔다
  late ShipControllerNotifier _ship;
  late DevicePlatform _platform;

  @override
  SettingsUiState build() {
    _ship = ref.watch(shipStateProvider.notifier);
    _platform = ref.watch(devicePlatformProvider);
    final ship = ref.watch(shipStateProvider);
    final hasControl = _platform.control != null;
    final wifi = ref.watch(wifiConnectedProvider).valueOrNull;
    return SettingsUiState(
      snapshot: ship.snapshot,
      control: ship.control ??
          (hasControl
              ? const ControlStatus(phase: ControlPhase.idle)
              : ControlStatus.unsupported),
      hasControl: hasControl,
      busy: ship.busy,
      wifiConnected: wifi,
    );
  }

  DeviceTzControl? get _control => _platform.control;

  void _toast(String msg, {bool error = false}) =>
      _ship.emitToast(msg, error: error);

  /// 연결만 busy 로 감싼다. 페어링은 busy 해제 후 화면이 따로 이어간다
  /// (runRaw 안에서 또 runRaw 를 부르면 busy 가드에 막힌다).
  Future<ConnectOutcome> connect() async {
    final control = _control;
    if (control == null) return ConnectOutcome.failed;
    ControlStatus? s;
    await _ship.runRaw(() async {
      s = await control.connect();
    });
    final r = s;
    if (r == null) return ConnectOutcome.failed;
    if (r.connected) {
      _toast('무선 디버깅에 연결됨');
      return ConnectOutcome.connected;
    }
    if (r.needsPairing) {
      _toast('페어링이 필요합니다', error: true);
      return ConnectOutcome.needsPairing;
    }
    _toast(r.message ?? '연결 실패 — 무선 디버깅을 켜세요', error: true);
    return ConnectOutcome.failed;
  }

  /// 알림 페어링 시작. 직접 입력 창을 열어야 하면 true.
  Future<bool> startNotificationPairing() async {
    final control = _control;
    if (control == null) return false;
    final PairingStart r;
    try {
      r = await control.startNotificationPairing();
    } catch (e) {
      _toast('알림 페어링 시작 실패: $e', error: true);
      return false;
    }
    if (r.started) {
      _toast('"페어링 코드로 기기 페어링"을 누른 뒤, 알림을 내려 코드를 입력하세요');
      return false;
    }
    if (r.reason == 'notification_denied') {
      _toast('알림 권한이 없어 직접 입력 창을 엽니다', error: true);
      return true;
    }
    _toast('알림 페어링 시작 실패: ${r.reason}', error: true);
    return false;
  }

  Future<int?> discoverPairingPort() async {
    final control = _control;
    if (control == null) return null;
    try {
      final p = await control.discoverPairingPort();
      return p != null && p > 0 ? p : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> pairManual({required int port, required String code}) async {
    final control = _control;
    if (control == null) return;
    if (port <= 0 || code.length < 6) {
      _toast('포트와 6자리 코드를 확인하세요', error: true);
      return;
    }
    await _ship.runRaw(() async {
      final s = await control.pairManual(port: port, code: code);
      if (s.connected) {
        _toast('페어링·연결 완료');
      } else {
        _toast(s.message ?? '페어링 실패', error: true);
      }
    });
  }

  /// 연결 해제. [revokeSecureSettings] 면 끊기 전에 WRITE_SECURE_SETTINGS 를 회수한다 (`pm revoke`)
  Future<void> disconnect({bool revokeSecureSettings = false}) async {
    final control = _control;
    if (control == null) return;
    await _ship.runRaw(
        () => control.disconnect(revokeSecureSettings: revokeSecureSettings));
    if (revokeSecureSettings) {
      _toast('연결을 끊고 보안 설정 권한을 돌려줬어요');
    }
  }

  /// 켤 때는 화면이 먼저 경고 다이얼로그로 확인한다 ([needsNoWifiWarning])
  static bool needsNoWifiWarning(bool enabled) => enabled;

  Future<void> setNoWifiMode(bool enabled) async {
    final control = _control;
    if (control == null) return;
    await _ship.runRaw(() => control.setOptions(noWifiMode: enabled));
  }

  Future<void> setAutoReconnect(bool enabled) async {
    final control = _control;
    if (control == null) return;
    await _ship.runRaw(() => control.setOptions(autoReconnect: enabled));
  }

  Future<void> setUseRoot(bool enabled) => _ship.setUseRoot(enabled);
  Future<void> setWidgetOpacity(int percent) => _ship.setWidgetOpacity(percent);

  Future<void> openWirelessDebugging() async =>
      _control?.openWirelessDebugging();

  Future<void> openDateSettings() => _platform.openDateSettings();
}

final settingsViewModelProvider =
    NotifierProvider.autoDispose<SettingsViewModel, SettingsUiState>(
        SettingsViewModel.new);
