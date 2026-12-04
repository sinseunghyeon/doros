import 'package:flutter/material.dart';

import '../../../app/theme/doros_theme.dart';
import '../../../core/ui/doros_widgets.dart';
import '../../../ui.dart';
import '../../watch/domain/ship_settings.dart'
    show kDdayCountryMaxLength, kDdayTitleMaxLength;
import '../domain/dday_entry.dart';

/// 일정 추가·편집 결과
@immutable
class DdayEditResult {
  const DdayEditResult({
    required this.kind,
    required this.title,
    required this.country,
    required this.date,
    required this.endDate,
    required this.showOnWidget,
    this.delete = false,
  });

  final DdayKind kind;
  final String title;

  /// 나라 (기타는 항상 '')
  final String country;

  /// 시작일 "yyyy-MM-dd"
  final String date;

  /// 마지막 날 "yyyy-MM-dd" (기간이 아니면 '')
  final String endDate;
  final bool showOnWidget;
  final bool delete;
}

/// 일정 추가 / 편집 (스펙 `dday-add`, `dday-edit`: 전체 화면). 종류 세그먼트 · 포트(또는 이름) · 나라 ·
/// 기간(입출항) 또는 날짜 · 미리보기 "D-3 부산 입출항 · 12/5 – 12/9 (5일간) · 선박 시간 기준" ·
/// 홈 화면 위젯에 표시 · (편집) 삭제. 위젯에는 포트만 나가고 나라는 앱 안과 공유할 때만 쓴다.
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
  late final _country =
      TextEditingController(text: widget.initial?.country ?? '');
  late DateTime _date = _initialDate();
  late DateTime _end = _initialEnd();
  late bool _widget = widget.isPrimary;

  DateTime _initialDate() {
    final d = DateTime.tryParse(widget.initial?.date ?? '');
    if (d != null) return d;
    final ship = DateTime.fromMillisecondsSinceEpoch(widget.nowMs, isUtc: true)
        .add(Duration(minutes: widget.shipOffsetMinutes));
    return DateTime(ship.year, ship.month, ship.day);
  }

  DateTime _initialEnd() {
    final e = DateTime.tryParse(widget.initial?.end ?? '');
    return e != null && !e.isBefore(_date) ? e : _date;
  }

  static String _iso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  String get _dateText => _iso(_date);

  /// 기간으로 받는 종류(입출항)만 마지막 날을 쓴다. 하루짜리면 ''.
  String get _endText =>
      _kind.hasPeriod && _end.isAfter(_date) ? _iso(_end) : '';

  DdayEntry get _draft => DdayEntry(
      id: widget.initial?.id ?? 'draft',
      kind: _kind,
      title: _title.text,
      country: _country.text,
      date: _dateText,
      endDate: _endText);

  @override
  void dispose() {
    _title.dispose();
    _country.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100, 12, 31),
    );
    if (d != null && mounted) {
      setState(() {
        _date = d;
        _end = d;
      });
    }
  }

  /// 입출항: 며칠부터 며칠까지 (하루만이면 같은 날을 두 번 누른다)
  Future<void> _pickRange() async {
    final r = await showDateRangePicker(
      context: context,
      initialDateRange: DateTimeRange(start: _date, end: _end),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100, 12, 31),
      helpText: '입출항 기간',
    );
    if (r != null && mounted) {
      setState(() {
        _date = r.start;
        _end = r.end;
      });
    }
  }

  /// 편집 화면 날짜 칸 글자: "2026년 12월 5일 토요일" 또는 "2026년 12월 5일 – 12월 9일"
  String get _dateFieldText {
    if (!_kind.hasPeriod || !_end.isAfter(_date)) {
      return koreanDateOf(_date, withYear: true);
    }
    final endYear = _end.year == _date.year ? '' : '${_end.year}년 ';
    return '${_date.year}년 ${_date.month}월 ${_date.day}일 – '
        '$endYear${_end.month}월 ${_end.day}일';
  }

  void _save() => Navigator.pop(
        context,
        DdayEditResult(
            kind: _kind,
            title: _title.text.trim(),
            country: _kind.hasPlace ? _country.text.trim() : '',
            date: _dateText,
            endDate: _endText,
            showOnWidget: _widget),
      );

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('일정을 지울까요?'),
        content: Text('${_draft.displayTitle} (${_draft.periodText})'),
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
              country: _country.text,
              date: _dateText,
              endDate: _endText,
              showOnWidget: false,
              delete: true));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.doros;
    final draft = _draft;
    final status = draft.statusLabel(
        shipOffsetMinutes: widget.shipOffsetMinutes, nowMs: widget.nowMs);
    final spanDays = _end.difference(_date).inDays + 1;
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
              onSelect: (k) => setState(() {
                _kind = k;
                if (!k.hasPeriod) _end = _date;
              }),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: DorosTextField(
              fieldKey: const ValueKey('dday-title'),
              controller: _title,
              label: _kind.hasPlace ? '포트 (선택)' : '이름',
              hint: _kind.hasPlace ? '예: 부산' : '예: 생일, 휴가',
              maxLength: kDdayTitleMaxLength,
              onChanged: (_) => setState(() {}),
            ),
          ),
          // 나라는 앱 안과 공유할 때만 쓴다 (위젯에는 포트만 나간다)
          if (_kind.hasPlace)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
              child: DorosTextField(
                fieldKey: const ValueKey('dday-country'),
                controller: _country,
                label: '나라 (선택)',
                hint: '예: 대한민국',
                maxLength: kDdayCountryMaxLength,
                onChanged: (_) => setState(() {}),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: DorosFieldBox(
              key: const ValueKey('dday-date'),
              label: _kind.hasPeriod ? '기간' : '날짜',
              onTap: _kind.hasPeriod ? _pickRange : _pickDate,
              trailing: DorosIcon(DorosIcons.mEvent, size: 22, color: c.text2),
              child: Text(_dateFieldText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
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
                if (status != null) ...[
                  Text(status,
                      style: DorosType.headline.copyWith(
                          color: c.text, fontFeatures: DorosType.tnum)),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Text(
                      [
                        draft.displayTitle,
                        if (draft.isPeriod) '${draft.periodText} ($spanDays일간)',
                        '선박 시간 기준',
                      ].join(' · '),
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
