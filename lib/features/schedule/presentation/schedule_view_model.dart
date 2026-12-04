import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/entitlements/entitlements.dart';
import '../domain/dday_entry.dart';
import '../domain/watch_schedule.dart';

/// 일정 탭 UI 상태 (불변)
@immutable
class ScheduleUiState {
  const ScheduleUiState({
    required this.ddays,
    required this.primaryId,
    required this.watches,
    required this.shipOffsetMinutes,
    required this.entitlements,
    required this.busy,
  });

  /// 날짜순
  final List<DdayEntry> ddays;
  final String? primaryId;
  final List<WatchSchedule> watches;
  final int shipOffsetMinutes;
  final Entitlements entitlements;
  final bool busy;

  bool get isEmpty => ddays.isEmpty && watches.isEmpty;
  bool get canAddDday => entitlements.canAddDday(ddays.length);
  bool get canAddWatch => entitlements.canAddWatchSchedule(watches.length);

  DdayEntry? get primary {
    for (final e in ddays) {
      if (e.id == primaryId) return e;
    }
    return null;
  }

  /// 선박 시간 기준 남은 날 수
  int? daysLeft(DdayEntry e, int nowMs) =>
      e.daysLeft(shipOffsetMinutes: shipOffsetMinutes, nowMs: nowMs);

  /// 선박 시간 기준 마지막 날까지 남은 날 수 (기간 일정)
  int? endDaysLeft(DdayEntry e, int nowMs) =>
      e.endDaysLeft(shipOffsetMinutes: shipOffsetMinutes, nowMs: nowMs);
}

/// 동작 결과 — 화면이 잠금 시트·오류 문구를 고른다
enum ScheduleOutcome { saved, locked, invalid }

/// 일정 탭 ViewModel. 원본은 [SettingsRepository] (ddays·watchSchedules), 쓰기는
/// [ShipControllerNotifier] → `ShipTimeService` (대표 일정 → 위젯 스냅샷).
class ScheduleViewModel extends AutoDisposeNotifier<ScheduleUiState> {
  late ShipControllerNotifier _ship;
  late int Function() _now;

  @override
  ScheduleUiState build() {
    _ship = ref.watch(shipStateProvider.notifier);
    _now = ref.watch(nowMsProvider);
    final busy = ref.watch(shipStateProvider.select((s) => s.busy));
    final repo = ref.watch(settingsRepositoryProvider);
    final ent = ref.watch(entitlementsProvider);
    final sub = repo.changes.listen((_) => _reload());
    ref.onDispose(sub.cancel);
    return _read(busy: busy, ent: ent);
  }

  ScheduleUiState _read({required bool busy, required Entitlements ent}) {
    final repo = ref.read(settingsRepositoryProvider);
    return ScheduleUiState(
      ddays: List.unmodifiable(sortByDate(repo.ddays())),
      primaryId: repo.primaryDdayId(),
      watches: repo.watchSchedules(),
      shipOffsetMinutes: repo.shipOffset(),
      entitlements: ent,
      busy: busy,
    );
  }

  void _reload() {
    state = _read(busy: state.busy, ent: state.entitlements);
  }

  int nowMs() => _now();

  // ── 디데이 ──

  /// 새 일정. 첫 일정이거나 [showOnWidget] 이면 대표(위젯) 일정이 된다.
  Future<ScheduleOutcome> addDday(
      {required DdayKind kind,
      required String title,
      String country = '',
      required String date,
      String endDate = '',
      bool showOnWidget = false}) async {
    if (!state.canAddDday) return ScheduleOutcome.locked;
    final e = DdayEntry(
            id: newDdayId(_now(), state.ddays),
            kind: kind,
            title: title,
            country: country,
            date: date,
            endDate: endDate)
        .normalized();
    if (!e.isValid) return ScheduleOutcome.invalid;
    final pin = showOnWidget || state.ddays.isEmpty ? e.id : state.primaryId;
    await _ship.saveDdays([...state.ddays, e], primaryId: pin);
    _reload();
    return ScheduleOutcome.saved;
  }

  Future<ScheduleOutcome> updateDday(DdayEntry updated,
      {bool? showOnWidget}) async {
    final e = updated.normalized();
    if (!e.isValid) return ScheduleOutcome.invalid;
    var pin = state.primaryId;
    if (showOnWidget == true) pin = e.id;
    if (showOnWidget == false && pin == e.id) pin = null;
    await _ship.saveDdays([for (final d in state.ddays) d.id == e.id ? e : d],
        primaryId: pin);
    _reload();
    return ScheduleOutcome.saved;
  }

  /// 대표 일정을 지우면 가장 가까운 다가오는 일정이 대표가 된다
  Future<void> deleteDday(String id) async {
    final pin = state.primaryId == id ? null : state.primaryId;
    await _ship.saveDdays([
      for (final d in state.ddays)
        if (d.id != id) d
    ], primaryId: pin);
    _reload();
  }

  Future<void> setPrimary(String id) async {
    await _ship.saveDdays(state.ddays, primaryId: id);
    _reload();
  }

  // ── 반복 당직 ──

  Future<ScheduleOutcome> addWatch(WatchSchedule draft) async {
    if (!state.canAddWatch) return ScheduleOutcome.locked;
    if (validateWatchBlocks(draft.blocks) != null) {
      return ScheduleOutcome.invalid;
    }
    final s = draft.copyWith(id: newWatchId(_now(), state.watches));
    await _ship.saveWatchSchedules([...state.watches, s]);
    _reload();
    return ScheduleOutcome.saved;
  }

  Future<ScheduleOutcome> updateWatch(WatchSchedule s) async {
    if (validateWatchBlocks(s.blocks) != null) return ScheduleOutcome.invalid;
    // 잠겨도 이미 있는 스케줄은 고치고 끌 수 있다
    await _ship.saveWatchSchedules(
        [for (final w in state.watches) w.id == s.id ? s : w]);
    _reload();
    return ScheduleOutcome.saved;
  }

  Future<void> toggleWatch(String id, bool enabled) async {
    await _ship.saveWatchSchedules([
      for (final w in state.watches)
        w.id == id ? w.copyWith(enabled: enabled) : w
    ]);
    _reload();
  }

  Future<void> deleteWatch(String id) async {
    await _ship.saveWatchSchedules([
      for (final w in state.watches)
        if (w.id != id) w
    ]);
    _reload();
  }

  /// 지금 당직 상태 (선박 시간)
  WatchState watchNow() => watchStateAt(state.watches,
      nowMs: _now(), shipOffsetMinutes: state.shipOffsetMinutes);
}

final scheduleViewModelProvider =
    NotifierProvider.autoDispose<ScheduleViewModel, ScheduleUiState>(
        ScheduleViewModel.new);

/// 다른 화면(시간·사람 탭)용: 지금 스케줄에서 파생한 내 상태 문장 (없으면 null)
String? derivedWatchStatus(ScheduleUiState s, int nowMs) => derivedStatusText(
    watchStateAt(s.watches,
        nowMs: nowMs, shipOffsetMinutes: s.shipOffsetMinutes),
    shipOffsetMinutes: s.shipOffsetMinutes);
