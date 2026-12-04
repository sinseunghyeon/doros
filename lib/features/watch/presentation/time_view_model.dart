import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/ship/ship_snapshot.dart';
import '../../../core/time/dday.dart' as dday;
import '../../../core/time/dst_free_cities.dart';
import '../../schedule/domain/dday_entry.dart';
import '../../schedule/domain/watch_schedule.dart';

/// 다가오는 일정 한 줄
@immutable
class UpcomingDday {
  const UpcomingDday(this.entry, this.days,
      {this.primary = false, String? label})
      : _label = label;
  final DdayEntry entry;

  /// 시작일까지 남은 날 (머무는 중이면 0 이하)
  final int days;
  final String? _label;

  /// 오늘 상태: "D-3" · "D-Day" · "2일째" · "D+1"
  String get label => _label ?? dday.ddayLabel(days);
  final bool primary;
}

/// 시간 탭 UI 상태 (불변)
@immutable
class TimeUiState {
  const TimeUiState({
    required this.snapshot,
    required this.busy,
    required this.hasControl,
    required this.platform,
    this.primary,
    this.upcoming = const [],
    this.watches = const [],
  });

  final ShipSnapshot? snapshot;
  final bool busy;

  /// crew: 기기 시간대를 앱이 바꾼다 (`capabilities.deviceTzControl`)
  final bool hasControl;

  /// android | ios
  final String platform;

  /// 위젯에 보이는 대표 일정
  final UpcomingDday? primary;

  /// 오늘 이후 일정 최대 2개 (가장 가까운 것 + 위젯 대표)
  final List<UpcomingDday> upcoming;
  final List<WatchSchedule> watches;

  bool get atMin =>
      snapshot != null && snapshot!.offsetMinutes <= ShipSnapshot.minOffset;
  bool get atMax =>
      snapshot != null && snapshot!.offsetMinutes >= ShipSnapshot.maxOffset;

  /// store·iOS 안내용 DST 없는 대표 도시 (없으면 null)
  DstFreeCity? get recommendedCity {
    final s = snapshot;
    return s == null ? null : dstFreeCityFor(s.offsetMinutes);
  }

  bool get isIos => platform == 'ios';
}

/// 시간 탭 ViewModel (스펙 `time-light`, `ios-home-*`, `android-store-home-mismatch`)
class TimeViewModel extends AutoDisposeNotifier<TimeUiState> {
  late ShipControllerNotifier _ship;

  @override
  TimeUiState build() {
    _ship = ref.watch(shipStateProvider.notifier);
    final ship = ref.watch(shipStateProvider);
    final caps = ref.watch(capabilitiesProvider);
    final repo = ref.watch(settingsRepositoryProvider);
    final nowMs = ref.watch(nowMsProvider)();
    final sub = repo.changes.listen((_) => ref.invalidateSelf());
    ref.onDispose(sub.cancel);

    final offset = repo.shipOffset();
    final list = repo.ddays();
    final pid = repo.primaryDdayId();
    UpcomingDday? primary;
    final future = <UpcomingDday>[];
    for (final e in sortByDate(list)) {
      final d = e.daysLeft(shipOffsetMinutes: offset, nowMs: nowMs);
      if (d == null) continue;
      final u = UpcomingDday(e, d,
          primary: e.id == pid,
          label: e.statusLabel(shipOffsetMinutes: offset, nowMs: nowMs));
      if (u.primary) primary = u;
      // 끝나지 않은 일정 (머무는 중인 기간 일정 포함)
      if (!e.isOver(shipOffsetMinutes: offset, nowMs: nowMs)) future.add(u);
    }
    // 목업 `time-light`: 가장 가까운 일정 + 위젯 대표 일정 (대표가 첫째면 다음 일정)
    final upcoming = <UpcomingDday>[
      if (future.isNotEmpty) future.first,
      if (future.length > 1)
        primary != null && future.contains(primary) && primary != future.first
            ? primary
            : future[1],
    ];
    return TimeUiState(
      snapshot: ship.snapshot,
      busy: ship.busy,
      hasControl: caps.deviceTzControl,
      platform: caps.platform,
      primary: primary,
      upcoming: List.unmodifiable(upcoming),
      watches: repo.watchSchedules(),
    );
  }

  /// [deltaMinutes]: ±60 / ±30
  Future<void> adjust(int deltaMinutes) => _ship.adjust(deltaMinutes);
  Future<void> setOffset(int offsetMinutes) => _ship.setOffset(offsetMinutes);
  Future<void> setSync(bool enabled) => _ship.setSync(enabled);
  Future<void> reapply() => _ship.reapply();
  Future<void> adoptSystemOffset() => _ship.adoptSystemOffset();
  Future<void> refresh() => _ship.refresh();
  Future<void> openDateSettings() =>
      ref.read(devicePlatformProvider).openDateSettings();
}

final timeViewModelProvider =
    NotifierProvider.autoDispose<TimeViewModel, TimeUiState>(TimeViewModel.new);
