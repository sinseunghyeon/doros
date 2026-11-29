import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'log_view_model.dart';

/// 기록 탭: 진단 로그
class LogPage extends ConsumerWidget {
  const LogPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ui = ref.watch(logViewModelProvider);
    final vm = ref.read(logViewModelProvider.notifier);
    final lines = ui.lines;
    final shown = ui.shown;
    final sentry = ui.sentryEnabled;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        Row(children: [
          Text('진단 로그', style: Theme.of(context).textTheme.titleMedium),
          const Spacer(),
          Text(lines.isEmpty ? '기록 없음' : '${lines.length}줄',
              style: const TextStyle(color: Colors.white60)),
        ]),
        const SizedBox(height: 4),
        Text(
          sentry
              ? '실패 기록은 개발자에게 전달됩니다. 필요하면 복사해서 보내주세요.'
              : '문제가 생기면 복사해서 보내주세요',
          style: const TextStyle(color: Colors.white54, fontSize: 12),
        ),
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
              color: Colors.black26, borderRadius: BorderRadius.circular(10)),
          child: SelectableText(
            shown.isEmpty ? '아직 기록이 없습니다.' : shown.join('\n'),
            style: const TextStyle(
                fontFamily: 'monospace', fontSize: 11.5, height: 1.5),
          ),
        ),
        const SizedBox(height: 10),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          TextButton.icon(
            onPressed: vm.clear,
            icon: const Icon(Icons.delete_outline, size: 18),
            label: const Text('지우기'),
          ),
          FilledButton.tonalIcon(
            onPressed: vm.copy,
            icon: const Icon(Icons.copy, size: 18),
            label: const Text('복사'),
          ),
        ]),
      ],
    );
  }
}
