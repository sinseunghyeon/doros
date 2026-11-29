import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../core/ship/ship_snapshot.dart';

/// 기록 탭 UI 상태
@immutable
class LogUiState {
  const LogUiState({required this.log, required this.snapshot});

  /// 화면에 보이는 최대 줄 수
  static const maxShown = 200;

  final String log;
  final ShipSnapshot? snapshot;

  List<String> get lines =>
      log.split('\n').where((l) => l.trim().isNotEmpty).toList();

  List<String> get shown {
    final l = lines;
    return l.length > maxShown ? l.sublist(l.length - maxShown) : l;
  }

  bool get sentryEnabled => snapshot?.sentryEnabled == true;

  /// 복사할 때 앞에 붙이는 기기 정보 한 줄
  String get copyHeader {
    final s = snapshot;
    return s == null
        ? ''
        : '[${s.device} / Android ${s.release} SDK ${s.sdk} / ship ${s.label} / sys ${s.systemZone}]\n';
  }
}

/// 기록 탭 ViewModel
class LogViewModel extends AutoDisposeNotifier<LogUiState> {
  late ShipControllerNotifier _ship;

  @override
  LogUiState build() {
    _ship = ref.watch(shipStateProvider.notifier);
    final ship = ref.watch(shipStateProvider);
    return LogUiState(log: ship.log, snapshot: ship.snapshot);
  }

  Future<void> clear() => _ship.clearLog();

  Future<void> copy() async {
    final ship = _ship;
    final s = state;
    await Clipboard.setData(ClipboardData(text: s.copyHeader + s.log));
    ship.emitToast('로그를 복사했습니다');
  }
}

final logViewModelProvider =
    NotifierProvider.autoDispose<LogViewModel, LogUiState>(LogViewModel.new);
