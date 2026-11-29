import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../core/ship/ship_snapshot.dart';

/// 시간 탭 UI 상태
@immutable
class HomeUiState {
  const HomeUiState({
    required this.snapshot,
    required this.busy,
    required this.catLine,
    required this.bumpTick,
  });

  final ShipSnapshot? snapshot;
  final bool busy;

  /// 고양이 말풍선
  final String catLine;

  /// 버튼을 누를 때마다 늘어 고양이 애니메이션을 다시 튼다
  final int bumpTick;

  /// 말풍선에 실제로 보일 문구
  String get bubble => busy ? '맞추는 중이다냥…' : catLine;

  bool get atMin =>
      snapshot != null && snapshot!.offsetMinutes <= ShipSnapshot.minOffset;
  bool get atMax =>
      snapshot != null && snapshot!.offsetMinutes >= ShipSnapshot.maxOffset;
}

/// 시간 탭 ViewModel
class HomeViewModel extends AutoDisposeNotifier<HomeUiState> {
  static const initialCatLine = '안녕하냥, 선장님 🐾';
  static const catLines = [
    '선박 시간 맞춰뒀다냥!',
    '좋은 항해 되라냥 ⛵',
    '시간대만 바꿨다냥',
    'UTC는 그대로다냥 👌',
    '또 눌러도 괜찮다냥',
  ];

  // 화면 전용 값은 Notifier 인스턴스에 둔다 (공유 상태가 바뀌어 build 가 다시 돌아도 유지)
  String _catLine = initialCatLine;
  int _bumpTick = 0;
  late ShipControllerNotifier _ship;

  @override
  HomeUiState build() {
    _ship = ref.watch(shipStateProvider.notifier);
    final ship = ref.watch(shipStateProvider);
    return HomeUiState(
      snapshot: ship.snapshot,
      busy: ship.busy,
      catLine: _catLine,
      bumpTick: _bumpTick,
    );
  }

  /// [deltaMinutes]: ±60 / ±30
  Future<void> adjust(int deltaMinutes) {
    _bumpTick++;
    _catLine = (catLines.toList()..shuffle()).first;
    state = HomeUiState(
      snapshot: state.snapshot,
      busy: state.busy,
      catLine: _catLine,
      bumpTick: _bumpTick,
    );
    return _ship.adjust(deltaMinutes);
  }

  Future<void> setOffset(int offsetMinutes) => _ship.setOffset(offsetMinutes);
  Future<void> setDday(String title, String date) => _ship.setDday(title, date);
  Future<void> clearDday() => _ship.setDday('', null);
  Future<void> setSync(bool enabled) => _ship.setSync(enabled);
  Future<void> reapply() => _ship.reapply();
  Future<void> adoptSystemOffset() => _ship.adoptSystemOffset();
  Future<void> refresh() => _ship.refresh();
}

final homeViewModelProvider =
    NotifierProvider.autoDispose<HomeViewModel, HomeUiState>(HomeViewModel.new);
