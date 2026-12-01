import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../app/theme/doros_theme.dart';
import '../../../core/ui/doros_sheet.dart';
import '../../../core/ui/doros_widgets.dart';

/// 사람 탭 — 1.5단계는 빈 화면만 (목업 `people-empty`).
/// 그룹 연결은 3단계(Firebase)에서 붙인다. 가짜 백엔드·가짜 멤버를 만들지 않는다:
/// 버튼은 목업 모양 그대로 두고, 누르면 '다음 업데이트에서 열려요' 안내 시트만 띄운다.
class PeopleScreen extends ConsumerWidget {
  const PeopleScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final limit = ref.watch(entitlementsProvider).groupMemberLimit;
    final c = context.doros;
    void soon() => showGroupComingSoon(context);
    return Scaffold(
      backgroundColor: c.bg,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        LargeTitle('사람',
            trailing: DorosIconButton(DorosIcons.personadd,
                key: const ValueKey('people-add'),
                tooltip: '사람 추가',
                color: c.text,
                onPressed: soon)),
        Expanded(
          child: Center(
            child: SingleChildScrollView(
              child: EmptyState(
                key: const ValueKey('people-empty'),
                title: '아직 함께 보는 사람이 없어요',
                body: '초대 코드를 만들거나 받으면\n서로의 시간과 상태를 볼 수 있어요.'
                    '${limit != null ? '\n그룹은 무료로 $limit명까지예요.' : ''}',
              ),
            ),
          ),
        ),
        DorosFooter(bottom: 8, children: [
          DorosButton('초대 코드 만들기',
              key: const ValueKey('people-invite'),
              large: true,
              onPressed: soon),
          DorosButton('코드 입력하기',
              key: const ValueKey('people-enter-code'),
              large: true,
              kind: DorosButtonKind.text,
              onPressed: soon),
        ]),
      ]),
    );
  }
}

/// 그룹(3단계) 전 안내 시트
Future<void> showGroupComingSoon(BuildContext context) => DorosSheet.show<void>(
      context,
      builder: (ctx) => DorosSheet(
        key: const ValueKey('group-coming-soon'),
        icon: DorosIcons.people,
        title: '그룹은 다음 업데이트에서 열려요',
        body: '지금은 지인 테스트 버전이라 초대 코드를 아직 만들 수 없어요.',
        primaryLabel: '확인',
        onPrimary: () => Navigator.pop(ctx),
      ),
    );
