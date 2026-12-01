import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../app/theme/doros_theme.dart';
import '../../../core/ship/ship_snapshot.dart';
import '../../../core/time/dday.dart' as dday;
import '../../../core/time/zones.dart';
import '../../../core/ui/doros_widgets.dart';
import '../../../ui.dart';
import '../../device_tz/presentation/manual_guide_screen.dart';
import '../../location/presentation/location_applied_sheet.dart';
import '../../onboarding/domain/user_role.dart';
import 'hour_ruler.dart';
import 'time_view_model.dart';
import 'zone_picker_sheet.dart';

/// 시간 탭 (항해사). 목업 `time-light`(crew) · `android-store-home-mismatch` · `ios-home-mismatch`.
/// 날짜 + 달/더보기 → 96 시각 → UTC 선택 → 상태 줄 → 눈금자 → ± → 다가오는 일정 → (crew) 기기 시간대 스위치.
class TimeScreen extends ConsumerWidget {
  const TimeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ui = ref.watch(timeViewModelProvider);
    final vm = ref.read(timeViewModelProvider.notifier);
    final s = ui.snapshot;
    if (s == null) return const Center(child: CircularProgressIndicator());
    final c = context.doros;
    DateTime nowUtc() =>
        DateTime.fromMillisecondsSinceEpoch(ref.read(nowMsProvider)(),
            isUtc: true);
    return RefreshIndicator(
      onRefresh: vm.refresh,
      child: CustomScrollView(slivers: [
        SliverList.list(children: [
          // .top: 52, 12 12 0 24
          Container(
            height: 52,
            padding: const EdgeInsets.fromLTRB(24, 12, 12, 0),
            child: Row(children: [
              Expanded(
                child: ClockTicker(
                  builder: (_) => Text(
                    _dateLine(nowUtc(), s.offsetMinutes),
                    style: DorosType.label.copyWith(color: c.text2),
                  ),
                ),
              ),
              DorosIconButton(DorosIcons.moon,
                  key: const ValueKey('theme-toggle'),
                  tooltip: Theme.of(context).brightness == Brightness.dark
                      ? '낮 화면'
                      : '밤 당직 화면',
                  onPressed: () => ref
                      .read(themeModeProvider.notifier)
                      .toggle(Theme.of(context).brightness)),
              _MoreMenu(ui: ui, s: s),
            ]),
          ),
          // .clock: 20 24 0 (iOS 12)
          Padding(
            padding: EdgeInsets.fromLTRB(24, ui.isIos ? 12 : 20, 24, 0),
            child: ClockTicker(builder: (_) {
              final t = nowUtc().add(Duration(minutes: s.offsetMinutes));
              return FittedBox(
                alignment: Alignment.centerLeft,
                fit: BoxFit.scaleDown,
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(fmtTime(t, sec: false),
                          key: const ValueKey('ship-clock'),
                          style: DorosType.display.copyWith(color: c.text)),
                      Padding(
                        padding: const EdgeInsets.only(top: 12, left: 6),
                        child: Text(t.second.toString().padLeft(2, '0'),
                            style: DorosType.seconds.copyWith(color: c.text3)),
                      ),
                    ]),
              );
            }),
          ),
          _ZoneRow(ui: ui, s: s),
          // .statusw: 16 24 28
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
            child: _StatusBlock(ui: ui, s: s, nowUtc: nowUtc),
          ),
          ClockTicker(
            builder: (_) => HourRuler(
              nowUtc: nowUtc(),
              shipOffsetMinutes: s.offsetMinutes,
              deviceOffsetMinutes: s.systemOffsetMinutes,
              deviceWarn: !(ui.hasControl && !s.sync),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 0),
            child: _AdjustRow(ui: ui, onAdjust: vm.adjust),
          ),
          // .stephint: 8 32 0, 12 text-3
          Padding(
            padding: const EdgeInsets.fromLTRB(32, 8, 32, 0),
            child: Row(children: [
              Text('← 늦추기', style: DorosType.caption.copyWith(color: c.text3)),
              const Spacer(),
              Text('당기기 →', style: DorosType.caption.copyWith(color: c.text3)),
            ]),
          ),
          _UpcomingSection(ui: ui),
        ]),
        SliverFillRemaining(
          hasScrollBody: false,
          child: Column(children: [
            const Spacer(),
            if (ui.hasControl) _CrewSyncToggle(ui: ui, s: s),
          ]),
        ),
      ]),
    );
  }
}

String _dateLine(DateTime utc, int offset) {
  const wd = ['월', '화', '수', '목', '금', '토', '일'];
  final t = utc.add(Duration(minutes: offset));
  return '${t.month}월 ${t.day}일 ${wd[t.weekday - 1]}요일';
}

/// 상태 줄 (스펙 §4 「Status line」, R1 상태 목업) + store·iOS 불일치 CTA
class _StatusBlock extends ConsumerWidget {
  const _StatusBlock({required this.ui, required this.s, required this.nowUtc});
  final TimeUiState ui;
  final ShipSnapshot s;
  final DateTime Function() nowUtc;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final label = s.label;
    final device = offsetLabel(s.systemOffsetMinutes);
    String deviceNow() =>
        fmtTime(nowUtc().add(Duration(minutes: s.systemOffsetMinutes)),
            sec: false);
    if (ui.busy) {
      return StatusLine(
          text: ui.hasControl && s.sync
              ? '기기 시간대를 ${withRo(label)} 바꾸는 중'
              : '선박 시간을 ${withRo(label)} 바꾸는 중',
          tone: StatusTone.neutral,
          busy: true);
    }
    if (!ui.hasControl) {
      if (s.systemMatches) {
        return const StatusLine(text: '기기 시계도 선박 시간과 같아요', tone: StatusTone.ok);
      }
      final city = ui.recommendedCity;
      final pickable = city != null && city.pickableInSettings;
      return ClockTicker(
        builder: (_) =>
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          StatusLine(
              text: '기기 시계는 $device · ${withIeyo(deviceNow())}',
              tone: StatusTone.warn,
              detail:
                  pickable ? null : '${withEun(label)} 기기 시간대가 없어 앱과 위젯에만 보여요'),
          if (pickable)
            Padding(
              padding: const EdgeInsets.only(top: 12, left: 16),
              child: DorosButton('기기 시간대 맞추는 방법',
                  key: const ValueKey('tz-mismatch-cta'),
                  kind: DorosButtonKind.tonal,
                  trailingIcon: DorosIcons.chev,
                  onPressed: () => showDeviceTzSheet(context, ref)),
            ),
        ]),
      );
    }
    if (!s.sync) {
      return StatusLine(
          text: '앱과 위젯에만 선박 시간을 보여주는 중',
          tone: StatusTone.neutral,
          detail: '기기 시계는 $device 그대로예요');
    }
    if (!s.systemSupported) {
      return StatusLine(
          text: '${withEun(label)} 기기 시간대가 없어 앱과 위젯에만 보여요',
          tone: StatusTone.warn);
    }
    if (s.status == ShipApplyStatus.waiting && !s.systemMatches) {
      return ClockTicker(
        builder: (_) => StatusLine(
            text: '연결되면 자동으로 적용할게요',
            tone: StatusTone.warn,
            detail: '지금 기기 시계는 $device · ${withIeyo(deviceNow())}'),
      );
    }
    if (s.status == ShipApplyStatus.fail) {
      return StatusLine(
          text: '기기 시간대를 바꾸지 못했어요',
          tone: StatusTone.error,
          detail: s.statusText.isEmpty ? null : s.statusText);
    }
    if (s.systemMatches) {
      return const StatusLine(text: '기기 시계도 선박 시간과 같아요', tone: StatusTone.ok);
    }
    return ClockTicker(
      builder: (_) => StatusLine(
          text: '기기 시계는 $device · ${withIeyo(deviceNow())}',
          tone: StatusTone.warn),
    );
  }
}

/// 더 보기 메뉴: 새로고침 · (crew) 지금 다시 적용 · (store·iOS) 날짜·시간 설정 열기 · 기기 시간대로 맞추기
class _MoreMenu extends ConsumerWidget {
  const _MoreMenu({required this.ui, required this.s});
  final TimeUiState ui;
  final ShipSnapshot s;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.doros;
    final vm = ref.read(timeViewModelProvider.notifier);
    return PopupMenuButton<String>(
      key: const ValueKey('time-more'),
      tooltip: '더 보기',
      padding: EdgeInsets.zero,
      color: c.surface,
      surfaceTintColor: Colors.transparent,
      onSelected: (v) {
        switch (v) {
          case 'refresh':
            vm.refresh();
          case 'reapply':
            vm.reapply();
          case 'adopt':
            vm.adoptSystemOffset();
          case 'settings':
            vm.openDateSettings();
        }
      },
      itemBuilder: (_) => [
        _item('refresh', '새로고침', !ui.busy),
        if (ui.hasControl) _item('reapply', '지금 다시 적용', !ui.busy && s.sync),
        if (!ui.hasControl) _item('settings', '날짜·시간 설정 열기', true),
        _item('adopt', '기기 시간대로 맞추기', !ui.busy),
      ],
      child: SizedBox(
        width: 48,
        height: 48,
        child: Center(child: DorosIcon(DorosIcons.more, color: c.text2)),
      ),
    );
  }

  PopupMenuItem<String> _item(String v, String label, bool enabled) =>
      PopupMenuItem(
          value: v,
          enabled: enabled,
          child: Text(label, style: DorosType.body));
}

/// "UTC+9 ⌄" (17/600 accent, 아이콘 22) + "선박 시간 · 서울과 같음" (15 text-2, 왼쪽 6)
class _ZoneRow extends ConsumerWidget {
  const _ZoneRow({required this.ui, required this.s});
  final TimeUiState ui;
  final ShipSnapshot s;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.doros;
    final city = ui.recommendedCity;
    final desc = city != null && city.pickableInSettings
        ? '선박 시간 · ${withGwa(city.nameKo)} 같음'
        : '선박 시간';
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 10, 24, 0),
      child: Row(children: [
        Semantics(
          button: true,
          label: '선박 시간대 ${s.label} 바꾸기',
          child: GestureDetector(
            key: const ValueKey('zone-selector'),
            behavior: HitTestBehavior.opaque,
            onTap: ui.busy
                ? null
                : () async {
                    final pick =
                        await showZonePicker(context, current: s.offsetMinutes);
                    if (pick == null) return;
                    if (pick.appliedByLocation) {
                      // 위치 추천 시트가 이미 바꿨다 → 결과 확인 시트 (4b / applied)
                      if (context.mounted) {
                        await showLocationAppliedSheet(context, ref);
                      }
                    } else if (pick.offsetMinutes != s.offsetMinutes) {
                      await ref
                          .read(timeViewModelProvider.notifier)
                          .setOffset(pick.offsetMinutes);
                    }
                  },
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(s.label, style: DorosType.zone.copyWith(color: c.accent)),
              const SizedBox(width: 2),
              DorosIcon(DorosIcons.expand, size: 22, color: c.accent),
            ]),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(desc,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: DorosType.body.copyWith(color: c.text2)),
        ),
      ]),
    );
  }
}

/// −1시간 −30분 +30분 +1시간 (.steps: 44, 1px line-strong, 모서리 20, 15/600)
class _AdjustRow extends StatelessWidget {
  const _AdjustRow({required this.ui, required this.onAdjust});
  final TimeUiState ui;
  final Future<void> Function(int) onAdjust;

  @override
  Widget build(BuildContext context) {
    final c = context.doros;
    const deltas = [-60, -30, 30, 60];
    String label(int d) => switch (d) {
          -60 => '−1시간',
          -30 => '−30분',
          30 => '+30분',
          _ => '+1시간',
        };
    return Container(
      height: 44,
      decoration: BoxDecoration(
        border: Border.all(color: c.lineStrong),
        borderRadius: BorderRadius.circular(20),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(children: [
        for (var i = 0; i < deltas.length; i++) ...[
          if (i > 0) Container(width: 1, color: c.lineStrong),
          Expanded(
            child: Builder(builder: (_) {
              final d = deltas[i];
              final enabled =
                  !ui.busy && !(d < 0 && ui.atMin) && !(d > 0 && ui.atMax);
              return Semantics(
                button: true,
                enabled: enabled,
                child: InkWell(
                  key: ValueKey('adjust$d'),
                  onTap: enabled ? () => onAdjust(d) : null,
                  child: Center(
                    child: Text(label(d),
                        style: DorosType.buttonL.copyWith(
                            color: enabled ? c.text : c.text3,
                            fontFeatures: DorosType.tnum)),
                  ),
                ),
              );
            }),
          ),
        ],
      ]),
    );
  }
}

/// 다가오는 일정 (항해사만): .sec-h 36 24 12 + 레일 타임라인 (.tli)
class _UpcomingSection extends ConsumerWidget {
  const _UpcomingSection({required this.ui});
  final TimeUiState ui;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.doros;
    final role = ref.watch(roleProvider);
    if (role != UserRole.navigator) return const SizedBox.shrink();
    final items = ui.upcoming;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TitleSHeader(
        '다가오는 일정',
        padding: const EdgeInsets.fromLTRB(24, 36, 24, 12),
        trailing: LabelLink('모두 보기',
            key: const ValueKey('upcoming-all'),
            onTap: () =>
                ref.read(currentTabProvider.notifier).select(AppTab.schedule)),
      ),
      if (items.isEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 0),
          child: Text('아직 일정이 없어요. 일정 탭에서 입항일·하선일을 넣어 보세요.',
              style: DorosType.caption.copyWith(color: c.text3)),
        ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(children: [
          for (var i = 0; i < items.length; i++)
            _TimelineItem(
              lead: dday.ddayLabel(items[i].days),
              title: items[i].entry.displayTitle,
              sub: koreanDate(items[i].entry.date, withYear: false),
              last: i == items.length - 1,
            ),
        ]),
      ),
    ]);
  }
}

/// .tli: 레일 10 (점 9, 2px text-2) · 간격 14 · D값 52 (15/600) · 아래 14
class _TimelineItem extends StatelessWidget {
  const _TimelineItem(
      {required this.lead,
      required this.title,
      required this.sub,
      required this.last});
  final String lead;
  final String title;
  final String sub;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final c = context.doros;
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          width: 10,
          child: Column(children: [
            const SizedBox(height: 6),
            Container(
              width: 9,
              height: 9,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: c.bg,
                border: Border.all(color: c.text2, width: 2),
              ),
            ),
            if (!last) ...[
              const SizedBox(height: 3),
              Expanded(child: Container(width: 1, color: c.lineStrong)),
            ],
          ]),
        ),
        const SizedBox(width: 14),
        Padding(
          padding: EdgeInsets.only(bottom: last ? 0 : 14),
          child: SizedBox(
            width: 52,
            child: Text(lead,
                style: DorosType.buttonL
                    .copyWith(color: c.text, fontFeatures: DorosType.tnum)),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(bottom: last ? 0 : 14),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: DorosType.bodyM.copyWith(color: c.text)),
              Text(sub,
                  style: DorosType.caption
                      .copyWith(color: c.text3, fontFeatures: DorosType.tnum)),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// crew: 아래 고정 '기기 시간대도 함께 바꾸기' (.toggle: 헤어라인 + 행 64)
class _CrewSyncToggle extends ConsumerWidget {
  const _CrewSyncToggle({required this.ui, required this.s});
  final TimeUiState ui;
  final ShipSnapshot s;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vm = ref.read(timeViewModelProvider.notifier);
    return Column(children: [
      const SizedBox(height: 16),
      const Hairline(inset: true),
      DorosSwitchRow(
        key: const ValueKey('sync-toggle'),
        title: '기기 시간대도 함께 바꾸기',
        subtitle: '끄면 앱과 위젯에만 선박 시간을 보여줘요',
        minHeight: 64,
        value: s.sync,
        onChanged: ui.busy ? null : vm.setSync,
      ),
    ]);
  }
}
