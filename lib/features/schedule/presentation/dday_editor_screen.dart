import 'package:flutter/material.dart';

import '../../../app/theme/doros_theme.dart';
import '../../../core/time/dday.dart' as dday;
import '../../../core/ui/doros_widgets.dart';
import '../../../ui.dart';
import '../../watch/domain/ship_settings.dart' show kDdayTitleMaxLength;
import '../domain/dday_entry.dart';

/// 일정 추가·편집 결과
@immutable
class DdayEditResult {
  const DdayEditResult({
    required this.kind,
    required this.title,
    required this.date,
    required this.showOnWidget,
    this.delete = false,
  });

  final DdayKind kind;
  final String title;
  final String date;
  final bool showOnWidget;
  final bool delete;
}

/// 일정 추가 / 편집 (스펙 `dday-add`, `dday-edit`: 전체 화면). 종류 세그먼트 · 항구 또는 이름 · 날짜 ·
/// 미리보기 "D-3 부산 입항 · 선박 시간 기준" · 홈 화면 위젯에 표시 · (편집) 삭제.
class DdayEditorScreen extends StatefulWidget {
  const DdayEditorScreen({
    super.key,
    this.initial,
    required this.isPrimary,
    required this.shipOffsetMinutes,
    required this.nowMs,
  });

  /// null 이면 추가
  final DdayEntry? initial;
  final bool isPrimary;
  final int shipOffsetMinutes;
  final int nowMs;

  static Route<DdayEditResult> route({
    DdayEntry? initial,
    required bool isPrimary,
    required int shipOffsetMinutes,
    required int nowMs,
  }) =>
      MaterialPageRoute(
        fullscreenDialog: true,
        settings: RouteSettings(
            name: initial == null ? '/schedule/add' : '/schedule/edit'),
        builder: (_) => DdayEditorScreen(
          initial: initial,
          isPrimary: isPrimary,
          shipOffsetMinutes: shipOffsetMinutes,
          nowMs: nowMs,
        ),
      );

  @override
  State<DdayEditorScreen> createState() => _DdayEditorScreenState();
}

class _DdayEditorScreenState extends State<DdayEditorScreen> {
  late DdayKind _kind = widget.initial?.kind ?? DdayKind.arrival;
  late final _title = TextEditingController(text: widget.initial?.title ?? '');
  late DateTime _date = _initialDate();
  late bool _widget = widget.isPrimary;

  DateTime _initialDate() {
    final d = DateTime.tryParse(widget.initial?.date ?? '');
    if (d != null) return d;
    final ship = DateTime.fromMillisecondsSinceEpoch(widget.nowMs, isUtc: true)
        .add(Duration(minutes: widget.shipOffsetMinutes));
    return DateTime(ship.year, ship.month, ship.day);
  }

  String get _dateText =>
      '${_date.year.toString().padLeft(4, '0')}-${_date.month.toString().padLeft(2, '0')}-${_date.day.toString().padLeft(2, '0')}';

  DdayEntry get _draft => DdayEntry(
      id: widget.initial?.id ?? 'draft',
      kind: _kind,
      title: _title.text,
      date: _dateText);

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100, 12, 31),
    );
    if (d != null && mounted) setState(() => _date = d);
  }

  void _save() => Navigator.pop(
        context,
        DdayEditResult(
            kind: _kind,
            title: _title.text.trim(),
            date: _dateText,
            showOnWidget: _widget),
      );

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('일정을 지울까요?'),
        content: Text('${_draft.displayTitle} (${_draft.date})'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('취소')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('지우기')),
        ],
      ),
    );
    if (ok == true && mounted) {
      Navigator.pop(
          context,
          DdayEditResult(
              kind: _kind,
              title: _title.text,
              date: _dateText,
              showOnWidget: false,
              delete: true));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.doros;
    final days =
        dday.daysLeft(_dateText, widget.shipOffsetMinutes, nowMs: widget.nowMs);
    final editing = widget.initial != null;
    return Scaffold(
      backgroundColor: c.bg,
      appBar: DorosAppBar.fullscreen(
        title: editing ? '일정 편집' : '일정 추가',
        actions: [
          DorosButton('저장',
              key: const ValueKey('dday-save'),
              kind: DorosButtonKind.text,
              onPressed: _save),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 48),
        children: [
          // .seg: 12 24 28 · 40 · 모서리 20
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 28),
            child: DorosSegmented<DdayKind>(
              values: DdayKind.values,
              selected: _kind,
              label: (k) => k.label,
              keyOf: (k) => ValueKey('dday-kind-${k.storageKey}'),
              onSelect: (k) => setState(() => _kind = k),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: DorosTextField(
              fieldKey: const ValueKey('dday-title'),
              controller: _title,
              label: _kind == DdayKind.other ? '이름' : '항구 또는 이름 (선택)',
              hint: _kind == DdayKind.other ? '예: 생일, 휴가' : '예: 부산',
              maxLength: kDdayTitleMaxLength,
              onChanged: (_) => setState(() {}),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: DorosFieldBox(
              key: const ValueKey('dday-date'),
              label: '날짜',
              onTap: _pickDate,
              trailing: DorosIcon(DorosIcons.mEvent, size: 22, color: c.text2),
              child: Text(koreanDateOf(_date, withYear: true),
                  style: DorosType.body.copyWith(
                      fontSize: 16,
                      color: c.text,
                      fontFeatures: DorosType.tnum)),
            ),
          ),
          // .prev: 4 24 0, 기준선 맞춤 간격 12
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 4, 24, 0),
            child: Row(
              key: const ValueKey('dday-preview'),
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                if (days != null) ...[
                  Text(dday.ddayLabel(days),
                      style: DorosType.headline.copyWith(
                          color: c.text, fontFeatures: DorosType.tnum)),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Text('${_draft.displayTitle} · 선박 시간 기준',
                      style: DorosType.body.copyWith(color: c.text2)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 28),
          DorosSwitchRow(
            key: const ValueKey('dday-widget'),
            title: '홈 화면 위젯에 표시',
            subtitle: widget.isPrimary && _widget
                ? '지금 이 일정이 위젯에 나와 있어요'
                : '위젯에 보이는 일정은 하나예요. 켜면 이 일정으로 바뀌어요.',
            value: _widget,
            onChanged: (v) => setState(() => _widget = v),
          ),
          if (editing) ...[
            const SizedBox(height: 8),
            DorosRow(
              key: const ValueKey('dday-delete'),
              title: '일정 삭제',
              subtitle: '그룹에 공유된 일정도 함께 지워져요',
              color: c.error,
              leading: DorosIcon(DorosIcons.mDelete, color: c.error),
              onTap: _delete,
            ),
          ],
        ],
      ),
    );
  }
}
