import 'package:flutter/material.dart';

import '../../../app/theme/doros_theme.dart';
import '../../../core/ui/doros_widgets.dart';
import '../domain/watch_schedule.dart';
import 'day_bar.dart';

/// 당직 스케줄 편집 결과
@immutable
class WatchEditResult {
  const WatchEditResult(this.schedule, {this.delete = false});
  final WatchSchedule schedule;
  final bool delete;
}

/// 반복 당직 만들기·편집 (스펙 `schedule-duty`): 프리셋 · 선박 시간 24시간 막대 · 구간 목록 ·
/// '지금이면 이렇게 보여요' · 켜기. 스케줄 원본은 이 기기에만 둔다.
class WatchEditorScreen extends StatefulWidget {
  const WatchEditorScreen({
    super.key,
    this.initial,
    required this.shipOffsetMinutes,
    required this.nowMs,
  });

  final WatchSchedule? initial;
  final int shipOffsetMinutes;
  final int nowMs;

  static Route<WatchEditResult> route({
    WatchSchedule? initial,
    required int shipOffsetMinutes,
    required int nowMs,
  }) =>
      MaterialPageRoute(
        fullscreenDialog: true,
        settings: const RouteSettings(name: '/schedule/duty'),
        builder: (_) => WatchEditorScreen(
            initial: initial,
            shipOffsetMinutes: shipOffsetMinutes,
            nowMs: nowMs),
      );

  @override
  State<WatchEditorScreen> createState() => _WatchEditorScreenState();
}

class _WatchEditorScreenState extends State<WatchEditorScreen> {
  late WatchPreset _preset =
      widget.initial?.preset ?? WatchPreset.fourOnEightOff;
  late int _startHour = _initialStartHour();
  late final List<WatchBlock> _custom =
      widget.initial?.preset == WatchPreset.custom
          ? List.of(widget.initial!.blocks)
          : [const WatchBlock(startMinute: 8 * 60, durationMinutes: 240)];
  late bool _enabled = widget.initial?.enabled ?? true;
  late final _name = TextEditingController(text: widget.initial?.name ?? '');

  int _initialStartHour() {
    final i = widget.initial;
    if (i == null || i.blocks.isEmpty) return 0;
    return i.blocks.first.startMinute ~/ 60;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  WatchSchedule get _draft {
    final id = widget.initial?.id ?? 'draft';
    final name = _name.text.trim();
    final WatchSchedule base = switch (_preset) {
      WatchPreset.fourOnEightOff =>
        WatchSchedule.fourOnEightOff(id: id, startHour: _startHour),
      WatchPreset.sixOnSixOff =>
        WatchSchedule.sixOnSixOff(id: id, startHour: _startHour),
      WatchPreset.dayWork => WatchSchedule.dayWork(id: id),
      WatchPreset.custom =>
        WatchSchedule(id: id, name: '직접 만든 당직', blocks: sortBlocks(_custom)),
    };
    return base.copyWith(
        name: name.isEmpty ? base.name : name, enabled: _enabled);
  }

  Future<void> _editBlock(int index) async {
    final b = _custom[index];
    final start = await showTimePicker(
      context: context,
      helpText: '시작 (선박 시간)',
      initialTime:
          TimeOfDay(hour: b.startMinute ~/ 60, minute: b.startMinute % 60),
    );
    if (start == null || !mounted) return;
    final endInit = (b.startMinute + b.durationMinutes) % kMinutesPerDay;
    final end = await showTimePicker(
      context: context,
      helpText: '끝 (선박 시간)',
      initialTime: TimeOfDay(hour: endInit ~/ 60, minute: endInit % 60),
    );
    if (end == null || !mounted) return;
    final s = start.hour * 60 + start.minute;
    var d = (end.hour * 60 + end.minute) - s;
    if (d <= 0) d += kMinutesPerDay;
    setState(
        () => _custom[index] = WatchBlock(startMinute: s, durationMinutes: d));
  }

  void _save() {
    final err = validateWatchBlocks(_draft.blocks);
    if (err != null) return;
    Navigator.pop(context, WatchEditResult(_draft));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.doros;
    final draft = _draft;
    final err = validateWatchBlocks(draft.blocks);
    final on = draft.copyWith(enabled: true);
    final st = watchStateAt([on],
        nowMs: widget.nowMs, shipOffsetMinutes: widget.shipOffsetMinutes);
    final preview =
        derivedStatusText(st, shipOffsetMinutes: widget.shipOffsetMinutes);
    String? after;
    final endMs = st.onWatch ? st.currentEndMs : st.nextStartMs;
    if (endMs != null) {
      final later = derivedStatusText(
          watchStateAt([on],
              nowMs: endMs + 1000, shipOffsetMinutes: widget.shipOffsetMinutes),
          shipOffsetMinutes: widget.shipOffsetMinutes);
      if (later != null) after = '끝나면 ‘$later’${_ro(later)} 바뀌어요.';
    }
    final shipMinute =
        ((widget.nowMs ~/ 60000 + widget.shipOffsetMinutes) % kMinutesPerDay +
                kMinutesPerDay) %
            kMinutesPerDay;
    final segs = DayBar.segments([on]);
    return Scaffold(
      backgroundColor: c.bg,
      appBar: DorosAppBar(
        title: '당직 스케줄',
        leading: DorosAppBarLeading.close,
        actions: [
          DorosButton('저장',
              key: const ValueKey('watch-save'),
              kind: DorosButtonKind.text,
              onPressed: err == null ? _save : null),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 48),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
            child: DorosTextField(
              controller: _name,
              fieldKey: const ValueKey('watch-name'),
              label: '이름',
              hint: draft.name,
              maxLength: WatchSchedule.nameMaxLength,
              onChanged: (_) => setState(() {}),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (final p in WatchPreset.values)
                DorosChip(p.label,
                    key: ValueKey('preset-${p.storageKey}'),
                    selected: _preset == p,
                    onTap: () => setState(() {
                          _preset = p;
                          _startHour = 0;
                        })),
            ]),
          ),
          if (_preset == WatchPreset.fourOnEightOff ||
              _preset == WatchPreset.sixOnSixOff) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 22, 24, 8),
              child: Text(
                  _preset == WatchPreset.fourOnEightOff ? '내 당직' : '첫 당직 시작',
                  style: DorosType.label.copyWith(color: c.text2)),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Wrap(spacing: 8, runSpacing: 8, children: [
                if (_preset == WatchPreset.fourOnEightOff)
                  for (final h in const [0, 4, 8])
                    DorosChip(
                        '${hhmm(h * 60)}–${hhmm(h * 60 + 240)} · '
                        '${hhmm((h + 12) * 60)}–${hhmm((h + 12) * 60 + 240)}',
                        key: ValueKey('four-$h'),
                        selected: _startHour == h,
                        onTap: () => setState(() => _startHour = h))
                else
                  for (var h = 0; h < 6; h++)
                    DorosChip(hhmm(h * 60),
                        selected: _startHour == h,
                        onTap: () => setState(() => _startHour = h)),
              ]),
            ),
          ],
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 22, 24, 0),
            child: Text('선박 시간 하루',
                style: DorosType.label.copyWith(color: c.text2)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
            child: DayBar(
                schedules: [on],
                nowMs: widget.nowMs,
                shipOffsetMinutes: widget.shipOffsetMinutes),
          ),
          // 구간 목록 (.hairlist 16 24 0 · .li-row 14 0, 점 + "08:00–12:00 · 당직" + 지금)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Hairline(),
                  for (final (a, b, watch) in segs)
                    _SegRow(
                      text: '${hhmm(a)}–${hhmm(b)} · ${watch ? '당직' : '휴식'}',
                      watch: watch,
                      now: shipMinute >= a && shipMinute < b,
                      onTap: _preset == WatchPreset.custom && watch
                          ? () {
                              final i = _custom.indexWhere(
                                  (x) => x.startMinute == a % kMinutesPerDay);
                              if (i >= 0) _editBlock(i);
                            }
                          : null,
                      onRemove: _preset == WatchPreset.custom &&
                              watch &&
                              _custom.length > 1
                          ? () => setState(() => _custom.removeWhere(
                              (x) => x.startMinute == a % kMinutesPerDay))
                          : null,
                    ),
                  if (_preset == WatchPreset.custom)
                    InkWell(
                      key: const ValueKey('watch-block-add'),
                      onTap: () => setState(() {
                        final last = sortBlocks(_custom).last;
                        _custom.add(WatchBlock(
                            startMinute:
                                (last.startMinute + last.durationMinutes + 60) %
                                    kMinutesPerDay,
                            durationMinutes: 120));
                      }),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        decoration: BoxDecoration(
                            border: Border(bottom: BorderSide(color: c.line))),
                        child: Row(children: [
                          DorosIcon(DorosIcons.add, size: 20, color: c.accent),
                          const SizedBox(width: 12),
                          Text('구간 추가',
                              style: DorosType.bodyM.copyWith(color: c.accent)),
                        ]),
                      ),
                    ),
                ]),
          ),
          if (err != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
              child: Text(err, style: DorosType.label.copyWith(color: c.error)),
            ),
          // 지금이면 이렇게 보여요 (20 24 0 · 20/600 + 점 10)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
            child: Column(
                key: const ValueKey('watch-preview'),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('지금이면 이렇게 보여요',
                      style: DorosType.label.copyWith(color: c.text2)),
                  const SizedBox(height: 8),
                  Row(children: [
                    PersonDot(watch: st.onWatch, size: 10),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(preview ?? '당직 없음',
                          style: DorosType.title.copyWith(
                              color: c.text, fontFeatures: DorosType.tnum)),
                    ),
                  ]),
                  if (after != null)
                    Padding(
                      padding: const EdgeInsets.only(left: 20, top: 4),
                      child: Text(after,
                          style: DorosType.caption.copyWith(
                              color: c.text3, fontFeatures: DorosType.tnum)),
                    ),
                ]),
          ),
          const SizedBox(height: 20),
          const Hairline(inset: true),
          const SizedBox(height: 8),
          DorosSwitchRow(
            key: const ValueKey('watch-enabled'),
            title: '스케줄 켜기',
            subtitle: '끄면 일정 탭과 위젯 상태에 쓰지 않아요. 원본은 이 기기에만 있어요.',
            value: _enabled,
            onChanged: (v) => setState(() => _enabled = v),
          ),
          if (widget.initial != null)
            DorosRow(
              key: const ValueKey('watch-delete'),
              title: '스케줄 삭제',
              color: c.error,
              leading: DorosIcon(DorosIcons.mDelete, color: c.error),
              onTap: () => Navigator.pop(
                  context, WatchEditResult(widget.initial!, delete: true)),
            ),
        ],
      ),
    );
  }
}

String _ro(String w) {
  final last = w.trim().isEmpty ? 0 : w.trim().codeUnitAt(w.trim().length - 1);
  final hangul = last >= 0xAC00 && last <= 0xD7A3;
  final batchim = hangul && (last - 0xAC00) % 28 != 0;
  final rieul = hangul && (last - 0xAC00) % 28 == 8;
  return batchim && !rieul ? '으로' : '로';
}

class _SegRow extends StatelessWidget {
  const _SegRow(
      {required this.text,
      required this.watch,
      required this.now,
      this.onTap,
      this.onRemove});
  final String text;
  final bool watch;
  final bool now;
  final VoidCallback? onTap;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final c = context.doros;
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 50),
        padding: EdgeInsets.symmetric(vertical: onRemove == null ? 14 : 2),
        decoration:
            BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
        child: Row(children: [
          PersonDot(watch: watch),
          const SizedBox(width: 16),
          Expanded(
            child: Text(text,
                style: DorosType.bodyM
                    .copyWith(color: c.text, fontFeatures: DorosType.tnum)),
          ),
          if (now)
            Text('지금', style: DorosType.caption.copyWith(color: c.accent)),
          if (onRemove != null)
            DorosIconButton(DorosIcons.close,
                tooltip: '구간 빼기', size: 20, onPressed: onRemove),
        ]),
      ),
    );
  }
}
