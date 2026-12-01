import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../app/theme/doros_theme.dart';
import '../../../core/ui/doros_widgets.dart';
import '../../../ui.dart';
import '../../people/presentation/people_screen.dart';

/// 가족·친구의 시간 탭 (목업 `family-home-no-navigator`). 항해사의 선박 시간은 3단계(그룹)부터 보인다.
class FamilyTimeScreen extends ConsumerWidget {
  const FamilyTimeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.doros;
    return Scaffold(
      backgroundColor: c.bg,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // .top: 52, 12 12 0 24 — 날짜(이 기기 시간) + 더 보기
        Container(
          height: 52,
          padding: const EdgeInsets.fromLTRB(24, 12, 12, 0),
          child: Row(children: [
            Expanded(
              child: ClockTicker(builder: (_) {
                final now = DateTime.fromMillisecondsSinceEpoch(
                    ref.read(nowMsProvider)());
                return Text(koreanDateOf(now),
                    style: DorosType.label.copyWith(color: c.text2));
              }),
            ),
            DorosIconButton(DorosIcons.more,
                tooltip: '더 보기', onPressed: () => showGroupComingSoon(context)),
          ]),
        ),
        const Expanded(
          child: Center(
            child: SingleChildScrollView(
              child: EmptyState(
                key: ValueKey('family-time-empty'),
                mascotSize: 120,
                title: '볼 항해사가 없어요',
                body:
                    '그룹에 항해사가 없으면 선박 시간을\n보여 줄 수 없어요. 초대하면 그 사람의\n시간이 여기에 나와요.',
              ),
            ),
          ),
        ),
        DorosFooter(bottom: 8, children: [
          DorosButton('항해사 초대하기',
              key: const ValueKey('family-invite'),
              large: true,
              onPressed: () => showGroupComingSoon(context)),
        ]),
      ]),
    );
  }
}
