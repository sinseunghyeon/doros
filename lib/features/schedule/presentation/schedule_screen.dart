import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/doros_theme.dart';
import '../../../core/entitlements/entitlements.dart';
import '../../../core/time/dday.dart' as dday;
import '../../../core/ui/doros_sheet.dart';
import '../../../core/ui/doros_widgets.dart';
import '../../../ui.dart';
import '../domain/dday_entry.dart';
import '../domain/watch_schedule.dart';
import 'day_bar.dart';
import 'dday_editor_screen.dart';
import 'dday_format.dart';
import 'schedule_view_model.dart';
import 'watch_editor_screen.dart';

/// 일정 탭 (스펙 Round 6 `dday`, `dday-empty`, `schedule-duty`, `dday-locked-future`).
/// 위: 반복 당직(하루 막대 + 지금), 아래: 디데이 여러 개 타임라인, FAB '일정 추가'.
class ScheduleScreen extends ConsumerWidget {
  const ScheduleScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ui = ref.watch(scheduleViewModelProvider);
    final c = context.doros;
    if (ui.isEmpty) {
      // 목업 `dday-empty`
      return Scaffold(
        backgroundColor: c.bg,
        body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const LargeTitle('일정'),
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                child: EmptyState(
                  key: const ValueKey('schedule-empty'),
                  title: '아직 일정이 없어요',
                  body: '입출항·하선일과 당직 스케줄을 넣어 두면\n남은 날과 상태가 위젯에도 보여요.',
                  actions: [
                    DorosButton('일정 추가',
                        key: const ValueKey('dday-add'),
                        large: true,
                        onPressed: () => addDdayFlow(context, ref)),
                    const SizedBox(height: 8),
                    DorosButton('당직 스케줄 만들기',
                        key: const ValueKey('watch-add'),
                        large: true,
                        kind: DorosButtonKind.text,
                        icon: ui.canAddWatch ? null : DorosIcons.lock,
                        onPressed: () => addWatchFlow(context, ref)),
                  ],
                ),
              ),
            ),
          ),
        ]),
      );
    }
    return Scaffold(
      backgroundColor: c.bg,
      floatingActionButton: _Fab(locked: !ui.canAddDday),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 112),
        children: [
          const LargeTitle('일정'),
          _WatchSection(ui: ui),
          _DdayTimeline(ui: ui),
        ],
      ),
    );
  }
}

/// .fab: 56 · 0 20 0 16 · 모서리 16 · accent-soft/accent · 아이콘 22 · 15/600 · 그림자.
/// 잠김: surface-dim / text-3 · 자물쇠 20 · 그림자 없음. 탭바 위 24.
class _Fab extends ConsumerWidget {
  const _Fab({required this.locked});
  final bool locked;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.doros;
    final fg = locked ? c.text3 : c.accent;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Semantics(
        button: true,
        label: '일정 추가',
        child: GestureDetector(
          key: const ValueKey('dday-add-fab'),
          onTap: () => addDdayFlow(context, ref),
          child: Container(
            height: 56,
            padding: const EdgeInsets.fromLTRB(16, 0, 20, 0),
            decoration: BoxDecoration(
              color: locked ? c.surfaceDim : c.accentSoft,
              borderRadius: BorderRadius.circular(16),
              boxShadow: locked
                  ? null
                  : const [
                      BoxShadow(
                          color: Color(0x1F000000),
                          blurRadius: 3,
                          offset: Offset(0, 1)),
                      BoxShadow(
                          color: Color(0x0F000000),
                          blurRadius: 8,
                          offset: Offset(0, 4)),
                    ],
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              DorosIcon(locked ? DorosIcons.lock : DorosIcons.add,
                  size: locked ? 20 : 22, color: fg),
              const SizedBox(width: 10),
              Text('일정 추가', style: DorosType.buttonL.copyWith(color: fg)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// 유료 예정 기능 잠금 시트 (가격·인원은 적지 않는다)
Future<void> showLockedSheet(BuildContext context, PaidFeature f) =>
    DorosSheet.show<void>(
      context,
      builder: (ctx) => DorosSheet(
        icon: DorosIcons.lock,
        title: switch (f) {
          PaidFeature.multipleDdays => '일정은 $kFreeDdayLimit개까지 무료예요',
          PaidFeature.watchSchedules => '반복 당직은 유료 기능이 될 예정이에요',
          PaidFeature.groupExpansion => '그룹은 $kFreeGroupMemberLimit명까지 무료예요',
        },
        body: '나중에 유료 기능으로 열릴 예정이에요. 이미 만든 일정과 스케줄은 그대로 쓸 수 있어요.',
        primaryLabel: '확인',
        onPrimary: () => Navigator.pop(ctx),
      ),
    );

Future<void> addDdayFlow(BuildContext context, WidgetRef ref) async {
  final ui = ref.read(scheduleViewModelProvider);
  final vm = ref.read(scheduleViewModelProvider.notifier);
  if (!ui.canAddDday) {
    return showLockedSheet(context, PaidFeature.multipleDdays);
  }
  final r = await Navigator.of(context).push(DdayEditorScreen.route(
      isPrimary: ui.ddays.isEmpty,
      shipOffsetMinutes: ui.shipOffsetMinutes,
      nowMs: vm.nowMs()));
  if (r == null) return;
  final out = await vm.addDday(
      kind: r.kind,
      title: r.title,
      country: r.country,
      date: r.date,
      endDate: r.endDate,
      showOnWidget: r.showOnWidget);
  if (out == ScheduleOutcome.locked && context.mounted) {
    await showLockedSheet(context, PaidFeature.multipleDdays);
  }
}

Future<void> editDdayFlow(
    BuildContext context, WidgetRef ref, DdayEntry e) async {
  final ui = ref.read(scheduleViewModelProvider);
  final vm = ref.read(scheduleViewModelProvider.notifier);
  final r = await Navigator.of(context).push(DdayEditorScreen.route(
      initial: e,
      isPrimary: ui.primaryId == e.id,
      shipOffsetMinutes: ui.shipOffsetMinutes,
      nowMs: vm.nowMs()));
  if (r == null) return;
  if (r.delete) {
    await vm.deleteDday(e.id);
  } else {
    await vm.updateDday(
        e.copyWith(
            kind: r.kind,
            title: r.title,
            country: r.country,
            date: r.date,
            endDate: r.endDate),
        showOnWidget: r.showOnWidget);
  }
}

Future<void> addWatchFlow(BuildContext context, WidgetRef ref) async {
  final ui = ref.read(scheduleViewModelProvider);
  final vm = ref.read(scheduleViewModelProvider.notifier);
  if (!ui.canAddWatch) {
    return showLockedSheet(context, PaidFeature.watchSchedules);
  }
  final r = await Navigator.of(context).push(WatchEditorScreen.route(
      shipOffsetMinutes: ui.shipOffsetMinutes, nowMs: vm.nowMs()));
  if (r == null) return;
  await vm.addWatch(r.schedule);
}

Future<void> editWatchFlow(
    BuildContext context, WidgetRef ref, WatchSchedule w) async {
  final ui = ref.read(scheduleViewModelProvider);
  final vm = ref.read(scheduleViewModelProvider.notifier);
  final r = await Navigator.of(context).push(WatchEditorScreen.route(
      initial: w, shipOffsetMinutes: ui.shipOffsetMinutes, nowMs: vm.nowMs()));
  if (r == null) return;
  if (r.delete) {
    await vm.deleteWatch(w.id);
  } else {
    await vm.updateWatch(r.schedule.copyWith(id: w.id));
  }
}

class _WatchSection extends ConsumerWidget {
  const _WatchSection({required this.ui});
  final ScheduleUiState ui;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.doros;
    final vm = ref.read(scheduleViewModelProvider.notifier);
    final hasWatch = ui.watches.isNotEmpty;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TitleSHeader('당직 스케줄',
          trailing: hasWatch
              ? LabelLink('편집',
                  key: const ValueKey('watch-edit'),
                  onTap: () => editWatchFlow(context, ref, ui.watches.first))
              : null),
      if (!hasWatch)
        ui.canAddWatch
            ? DorosRow(
                key: const ValueKey('watch-add'),
                title: '당직 스케줄 만들기',
                subtitle: '4시간 교대·주간 당직을 고르거나 직접 나눠요',
                color: c.accent,
                leading: DorosIcon(DorosIcons.add, color: c.accent),
                onTap: () => addWatchFlow(context, ref),
              )
            : DorosRow(
                key: const ValueKey('watch-add'),
                title: '당직 스케줄 만들기',
                subtitle: '유료로 열 예정 · 자리만 표시한 화면이에요',
                color: c.text3,
                leading: DorosIcon(DorosIcons.lock, color: c.text3),
                onTap: () => addWatchFlow(context, ref),
              ),
      if (hasWatch)
        ClockTicker(builder: (_) {
          final now = vm.nowMs();
          return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final w in ui.watches)
                  InkWell(
                    key: ValueKey('watch-${w.id}'),
                    onTap: () => editWatchFlow(context, ref, w),
                    child: Padding(
                      // .dutyrow: 10 24 18
                      padding: const EdgeInsets.fromLTRB(24, 10, 24, 18),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(w.name.isEmpty ? w.preset.label : w.name,
                                style: DorosType.bodyM.copyWith(color: c.text)),
                            Text(
                                w.enabled
                                    ? (() {
                                        final t = derivedStatusText(
                                            watchStateAt([w],
                                                nowMs: now,
                                                shipOffsetMinutes:
                                                    ui.shipOffsetMinutes),
                                            shipOffsetMinutes:
                                                ui.shipOffsetMinutes);
                                        return t == null ? '오늘 당직 없음' : '지금 $t';
                                      })()
                                    : '꺼져 있어요 · 누르면 켤 수 있어요',
                                key: ValueKey('watch-status-${w.id}'),
                                style: DorosType.caption.copyWith(
                                    color: c.text3,
                                    fontFeatures: DorosType.tnum)),
                          ]),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
                  child: DayBar(
                      schedules: ui.watches,
                      nowMs: now,
                      shipOffsetMinutes: ui.shipOffsetMinutes),
                ),
              ]);
        }),
    ]);
  }
}

/// 항해 일정 타임라인 (build `.tlx`/`.ev`): 레일 1px line-strong, 점 9 (2px text-2), D값 78 (26/30),
/// 오늘 줄(채운 accent 점 · '오늘' accent), 지난 일정은 모두 text-3.
class _DdayTimeline extends ConsumerWidget {
  const _DdayTimeline({required this.ui});
  final ScheduleUiState ui;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.doros;
    final vm = ref.read(scheduleViewModelProvider.notifier);
    final now = vm.nowMs();
    final items = <Widget>[];
    // 줄 세우는 기준 날: 끝났으면 마지막 날 기준(음수), 머무는 중이면 0(오늘), 아니면 시작일까지
    final days = [
      for (final e in ui.ddays)
        () {
          final s = ui.daysLeft(e, now) ?? 0;
          final end = ui.endDaysLeft(e, now) ?? s;
          return end < 0 ? end : (s <= 0 ? 0 : s);
        }()
    ];
    final pastIdx = [
      for (var i = 0; i < days.length; i++)
        if (days[i] < 0) i
    ];
    final hasToday = days.contains(0);
    var todayAdded = false;
    void addToday() {
      if (todayAdded || hasToday || pastIdx.isEmpty) return;
      todayAdded = true;
      final shipToday = DateTime.fromMillisecondsSinceEpoch(now, isUtc: true)
          .add(Duration(minutes: ui.shipOffsetMinutes));
      final sinceLast = -days[pastIdx.last] + 1;
      items.add(_Ev(
        key: const ValueKey('dday-today'),
        dlabel: '오늘',
        title: koreanDateOf(shipToday),
        caption: '항해 $sinceLast일째',
        now: true,
      ));
    }

    for (var i = 0; i < ui.ddays.length; i++) {
      final e = ui.ddays[i];
      final d = days[i];
      if (d >= 0) addToday();
      final primary = e.id == ui.primaryId;
      items.add(_Ev(
        key: ValueKey('dday-${e.id}'),
        dlabel: e.statusLabel(
                shipOffsetMinutes: ui.shipOffsetMinutes, nowMs: now) ??
            dday.ddayLabel(d),
        title: e.displayTitle,
        caption: ddayCaption(e, extra: [if (primary) '위젯에 표시 중']),
        past: d < 0,
        now: d == 0,
        onTap: () => editDdayFlow(context, ref, e),
        onLongPress: primary ? null : () => vm.setPrimary(e.id),
      ));
    }
    addToday();
    final locked = !ui.canAddDday;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TitleSHeader('항해 일정',
          padding: EdgeInsets.fromLTRB(24, ui.watches.isEmpty ? 20 : 28, 24, 8),
          trailing: Text(locked ? '무료는 $kFreeDdayLimit개' : '선박 시간 기준',
              style: DorosType.caption.copyWith(color: c.text3))),
      if (ui.ddays.isEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 4, 24, 0),
          child: Text('아직 입출항·하선일이 없어요. 아래 ‘일정 추가’로 넣어요.',
              style: DorosType.body.copyWith(color: c.text2)),
        )
      else
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Stack(children: [
            Positioned(
              left: 4,
              top: 10,
              bottom: 30,
              child: Container(width: 1, color: c.lineStrong),
            ),
            Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: items),
          ]),
        ),
      if (locked)
        DorosRow(
          key: const ValueKey('dday-more-locked'),
          title: '일정 더 추가하기',
          subtitle: '여러 개는 유료로 열 예정이에요. 가격은 아직 없어요.',
          color: c.text3,
          leading: DorosIcon(DorosIcons.lock, color: c.text3),
          onTap: () => addDdayFlow(context, ref),
        ),
    ]);
  }
}

class _Ev extends StatelessWidget {
  const _Ev({
    super.key,
    required this.dlabel,
    required this.title,
    required this.caption,
    this.past = false,
    this.now = false,
    this.onTap,
    this.onLongPress,
  });
  final String dlabel;
  final String title;
  final String caption;
  final bool past;
  final bool now;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final c = context.doros;
    final big = past ? c.text3 : (now ? c.accent : c.text);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      onLongPress: onLongPress,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 32),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Container(
              width: 9,
              height: 9,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: now ? c.accent : c.bg,
                border: Border.all(
                    color: now ? c.accent : (past ? c.lineStrong : c.text2),
                    width: 2),
              ),
            ),
          ),
          const SizedBox(width: 18),
          SizedBox(
            width: 78,
            child: Text(dlabel,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.visible,
                style: DorosType.timelineD.copyWith(color: big)),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: DorosType.bodyM
                            .copyWith(color: past ? c.text3 : c.text)),
                    Text(caption,
                        style: DorosType.caption.copyWith(
                            color: c.text3, fontFeatures: DorosType.tnum)),
                  ]),
            ),
          ),
        ]),
      ),
    );
  }
}
