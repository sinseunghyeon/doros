import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../app/theme/doros_theme.dart';
import '../../../core/ui/doros_widgets.dart';
import 'log_view_model.dart';

/// 진단 기록 한 묶음 (머리줄 `─── MM-dd HH:mm:ss ───` + 그 아래 줄들)
@immutable
class LogEntry {
  const LogEntry({this.month, this.day, this.time, required this.lines});
  final int? month;
  final int? day;

  /// "15:54" (머리줄이 없으면 null)
  final String? time;
  final List<String> lines;

  String get message => lines.isEmpty ? '' : lines.first;
  String? get detail => lines.length > 1 ? lines.skip(1).join(' · ') : null;

  /// 실패·오류 줄이 있으면 err 색
  bool get isError => lines.any((l) => _errorWords.any(l.contains));
  static const _errorWords = [
    '실패',
    '오류',
    '못했',
    '✗',
    'ERR',
    'error',
    'Error',
    'fail'
  ];
}

final _header =
    RegExp(r'^─+\s*(\d{2})-(\d{2})\s+(\d{2}):(\d{2})(?::\d{2})?\s*─+$');

/// 줄 목록 → 묶음 (오래된 것 → 최신 순서 그대로)
List<LogEntry> parseDiagnosticLog(List<String> lines) {
  final out = <LogEntry>[];
  int? mo, d;
  String? t;
  var cur = <String>[];
  var open = false;
  void flush() {
    if (open && cur.isNotEmpty) {
      out.add(
          LogEntry(month: mo, day: d, time: t, lines: List.unmodifiable(cur)));
    }
    cur = [];
  }

  for (final raw in lines) {
    final l = raw.trimRight();
    if (l.trim().isEmpty) continue;
    final m = _header.firstMatch(l.trim());
    if (m != null) {
      flush();
      mo = int.parse(m.group(1)!);
      d = int.parse(m.group(2)!);
      t = '${m.group(3)}:${m.group(4)}';
      open = true;
      continue;
    }
    if (!open) {
      open = true;
      mo = null;
      d = null;
      t = null;
    }
    cur.add(l.trim());
  }
  flush();
  return out;
}

/// 설정 › 진단 기록 (목업 `log`). 날짜별 묶음(최신이 위) · 시각 40 · 본문 15/22 · 보조 12/17 · 오류는 err.
/// 아래 고정: '문제가 생기면 기록을 복사해서 보내 주세요' + 복사. 탭바는 그대로 보인다(설정 탭 안의 화면).
class DiagnosticLogScreen extends ConsumerWidget {
  const DiagnosticLogScreen({super.key});

  static Route<void> route() => MaterialPageRoute(
      builder: (_) => const DiagnosticLogScreen(),
      settings: const RouteSettings(name: '/settings/log'));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ui = ref.watch(logViewModelProvider);
    final vm = ref.read(logViewModelProvider.notifier);
    final c = context.doros;
    final entries = parseDiagnosticLog(ui.shown).reversed.toList();
    final now = DateTime.fromMillisecondsSinceEpoch(ref.read(nowMsProvider)());
    final yesterday = now.subtract(const Duration(days: 1));
    String dayLabel(LogEntry e) {
      if (e.month == null) return '이전 기록';
      if (e.month == now.month && e.day == now.day) return '오늘';
      if (e.month == yesterday.month && e.day == yesterday.day) return '어제';
      return '${e.month}월 ${e.day}일';
    }

    final children = <Widget>[];
    String? last;
    for (final e in entries) {
      final label = dayLabel(e);
      if (label != last) {
        children.add(Padding(
          padding: EdgeInsets.fromLTRB(24, last == null ? 16 : 20, 24, 6),
          // .lh: 13/600 text-2, line-height normal
          child: Text(label,
              style: DorosType.label.copyWith(
                  height: 16 / 13,
                  color: c.text2,
                  fontWeight: FontWeight.w600)),
        ));
        last = label;
      }
      children.add(_LogRow(entry: e));
    }
    return Scaffold(
      backgroundColor: c.bg,
      appBar: DorosAppBar(
        title: '진단 기록',
        leading: DorosAppBarLeading.backFilled,
        height: 64,
        actions: [
          DorosIconButton(DorosIcons.mDelete,
              key: const ValueKey('log-clear'),
              tooltip: '기록 지우기',
              onPressed: entries.isEmpty ? null : vm.clear),
        ],
      ),
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(
          child: entries.isEmpty
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
                  child: Text('아직 기록이 없습니다.',
                      style: DorosType.body.copyWith(color: c.text3)),
                )
              : SelectionArea(
                  child: ListView(
                      key: const ValueKey('log-list'), children: children),
                ),
        ),
        // .lfoot: 위 헤어라인 · 16 24 · 간격 12
        Container(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
          decoration:
              BoxDecoration(border: Border(top: BorderSide(color: c.line))),
          child: Row(children: [
            Expanded(
              child: Text('문제가 생기면 기록을 복사해서 보내 주세요',
                  style: DorosType.caption.copyWith(color: c.text2)),
            ),
            const SizedBox(width: 12),
            DorosButton('복사',
                key: const ValueKey('log-copy'),
                kind: DorosButtonKind.tonal,
                icon: DorosIcons.mCopy,
                onPressed: vm.copy),
          ]),
        ),
      ]),
    );
  }
}

/// .le: 간격 16 · 10 24 · 시각 40 (14 text-3) · 본문 t-body · 보조 12/17 text-3
class _LogRow extends StatelessWidget {
  const _LogRow({required this.entry});
  final LogEntry entry;

  @override
  Widget build(BuildContext context) {
    final c = context.doros;
    final err = entry.isError;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          width: 40,
          child: Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Text(entry.time ?? '',
                style: DorosType.body.copyWith(
                    fontSize: 14,
                    height: 20 / 14,
                    color: c.text3,
                    fontFeatures: DorosType.tnum)),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(entry.message,
                style: DorosType.body.copyWith(
                    color: err ? c.error : c.text,
                    fontFeatures: DorosType.tnum)),
            if (entry.detail != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(entry.detail!,
                    style: DorosType.caption.copyWith(
                        height: 17 / 12,
                        color: c.text3,
                        fontFeatures: DorosType.tnum)),
              ),
          ]),
        ),
      ]),
    );
  }
}
